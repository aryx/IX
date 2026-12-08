(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* KFS.ml on the host, by OCaml. The disk is a string of bytes,
 * the memory KRaw's. We make files and directories, write a file
 * big enough for the double indirect block, stop the machine before a
 * commit (a crash) and mount again, boot a few times for snapshots, and
 * fill the disk until the collector must give blocks back.
 * usage: Host.exe *)

open Common

(* the file system's memory is this test's, KRaw's array: its cap from
 * Kcap.main(), once, as the kernel's boot has it *)
let caps = Kcap.main (fun caps -> (caps :> < Kcap.fs >))

let disk = ref (Bytes.make (1024 * 1024) '\000')
let io d b a (io : KFS.disk_io) =
  match io with
  | KFS.Disk_read -> Bytes.blit !d (b * 1024) KRaw.mem a 1024
  | Disk_write -> Bytes.blit KRaw.mem a !d (b * 1024) 1024

(* the disk mounted, again at each boot of the test *)
let mounted : KFS.fs option ref = ref None
let mount n = mounted := Some (KFS.fs_mount caps (io disk) 0 n)
let fs () = Option.get !mounted

(* memory, where what is written comes from: the image's area, which
 * Kcap.fs reaches, the caps here having only it *)
let user = 0x100000

let write n off s =
  KRaw.row_bytes caps KRaw.image_area s 0 user (String.length s);
  KFS.fs_write_at caps (fs ()) n off KRaw.image_area user (String.length s)

let cat r n = KFS.fs_contents caps (fs ()) r n

(* the inode under a path from the root directory of tree r; 0 when
 * there is none *)
let path r p =
  List.fold_left
    (fun d name ->
      if d = 0 then 0
      else KFS.fs_lookup caps (fs ()) r d name ||| 0)
    1 (String.split_on_char '/' p)

let ls r d =
  String.concat " " (List.map (fun (name, n) ->
    let k, size, links = KFS.fs_kind caps (fs ()) r n in
    Printf.sprintf "%s%s(%d,%d)" name (if k = Fs_dir then "/" else "") size
      links)
    (KFS.fs_entries caps (fs ()) r d))

let say fmt = Printf.printf (fmt ^^ "\n")

let () =
  (* a blank disk, formatted at the mount *)
  mount 1024;
  say "blank disk: %d blocks free, snapshots %d" (KFS.fs_free caps (fs ()))
    (List.length (KFS.fs_snapshots caps (fs ())));
  let notes = KFS.fs_create caps (fs ()) 1 "notes" Fs_file in
  write notes 0 "hello";
  let d = KFS.fs_create caps (fs ()) 1 "d" Fs_dir in
  let f = KFS.fs_create caps (fs ()) d "f" Fs_file in
  write f 0 "in d";
  KFS.fs_commit caps (fs ());
  say "root: %s" (ls 0 1);
  say "d: %s" (ls 0 d);
  say "notes: %s; d/f: %s" (cat 0 notes) (cat 0 (path 0 "d/f"));
  (* a write in the middle, one past the end (a hole between) *)
  write notes 1 "ELL";
  write notes 8 "!";
  say "notes: %S" (cat 0 notes);
  (* a second name: the same file *)
  KFS.fs_link caps (fs ()) d "g" notes;
  write (path 0 "d/g") 0 "J";
  say "linked: notes %S, d/g %S, links %d" (cat 0 notes) (cat 0 (path 0 "d/g"))
    (let _, _, l = KFS.fs_kind caps (fs ()) 0 notes in l);
  KFS.fs_unlink caps (fs ()) 1 "notes";
  say "unlinked notes: root %s; d %s" (ls 0 1) (ls 0 d);
  KFS.fs_commit caps (fs ());

  (* a file of 300 KB: 11 direct blocks, 256 under the indirect one, the
   * rest under the double indirect one *)
  let big = KFS.fs_create caps (fs ()) 1 "big" Fs_file in
  let line i = Printf.sprintf "%07d\n" i in
  let text = String.concat "" (List.init 38400 line) in
  for k = 0 to 299 do write big (k * 1024) (String.sub text (k * 1024) 1024) done;
  KFS.fs_commit caps (fs ());
  let s = cat 0 big in
  say "big: %d bytes, the same: %b; at 11 KB %S, at 267 KB %S"
    (String.length s) (s = text) (String.sub s (11 * 1024) 8)
    (String.sub s (267 * 1024) 8);
  say "free: %d" (KFS.fs_free caps (fs ()));

  (* a crash: changes written, but no commit. The disk is mounted again
   * as it is: it has the last commit's tree *)
  write (path 0 "d/f") 0 "CHANGED";
  ignore (KFS.fs_create caps (fs ()) 1 "lost" Fs_file);
  mount 1024;
  say "after the crash: root %s; d/f %S" (ls 0 1) (cat 0 (path 0 "d/f"));

  (* boots: each one's tree a snapshot at the next; a boot that changed
   * nothing leaves none *)
  write (path 0 "d/f") 0 "boot 2";
  KFS.fs_commit caps (fs ());
  mount 1024;
  mount 1024;
  KFS.fs_unlink caps (fs ()) 1 "big";
  KFS.fs_commit caps (fs ());
  mount 1024;
  say "snapshots: %s"
    (String.concat " "
       (List.map (fun (r, boot) -> Printf.sprintf "%d:boot%d" r boot)
          (KFS.fs_snapshots caps (fs ()))));
  List.iter (fun (r, boot) ->
      say "boot %d: root %s; d/f %S" boot (ls r 1) (cat r (path r "d/f")))
    (KFS.fs_snapshots caps (fs ()));
  say "live: root %s" (ls 0 1);
  say "free: %d" (KFS.fs_free caps (fs ()));

  (* a small disk filled: the collector takes back what the live tree
   * replaced, then the disk is full; removed, the file's blocks come
   * back at the next collection *)
  disk := Bytes.make (64 * 1024) '\000';
  mount 64;
  let full = KFS.fs_create caps (fs ()) 1 "full" Fs_file in
  let rec fill k =
    match write full (k * 1024) (String.make 1024 'x') with
    | () -> fill (k + 1)
    | exception KFS.Disk_full -> k
  in
  let k = fill 0 in
  say "small disk: full after %d KB" k;
  KFS.fs_commit caps (fs ());
  for i = 1 to 20 do
    write full 0 (Printf.sprintf "rewrite %d" i);
    KFS.fs_commit caps (fs ())
  done;

  say "rewritten 20 times: %S" (String.sub (cat 0 full) 0 10);
  KFS.fs_unlink caps (fs ()) 1 "full";
  KFS.fs_commit caps (fs ());
  say "removed: %d free" (KFS.fs_free caps (fs ()));
  let again = KFS.fs_create caps (fs ()) 1 "again" Fs_file in
  write again 0 (String.make (20 * 1024) 'y');
  KFS.fs_commit caps (fs ());
  say "again: %d bytes" (String.length (cat 0 again))

(* two disks at once, each its own file system (the kernel's root and
 * its /src): a file on each, both committed by fs_sync, both mounted
 * again, each with its own file alone *)
let () =
  let d0 = ref (Bytes.make (256 * 1024) '\000')
  and d1 = ref (Bytes.make (256 * 1024) '\000') in
  let a = KFS.fs_mount caps (io d0) 0 256 in
  let b = KFS.fs_mount caps (io d1) 1 256 in
  let put fs name s =
    let n = KFS.fs_create caps fs 1 name Fs_file in
    KRaw.row_bytes caps KRaw.image_area s 0 user (String.length s);
    KFS.fs_write_at caps fs n 0 KRaw.image_area user (String.length s) in
  put a "first" "on the first disk";
  put b "second" "on the second disk";
  KFS.fs_sync caps;
  let a = KFS.fs_mount caps (io d0) 0 256 in
  let b = KFS.fs_mount caps (io d1) 1 256 in
  let names fs =
    String.concat " " (List.map fst (KFS.fs_entries caps fs 0 1)) in
  say "two disks: %s; %s" (names a) (names b)
