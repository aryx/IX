(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyMkfs.mli *)

let usage =
  "usage: tiny-mkfs [-m megabytes] disk.img name=file|directory/...\n\
  \       tiny-mkfs -l disk.img"

(* What -h prints: what tiny-mkfs does, and examples *)
let help = usage ^ {|
tiny-mkfs makes a disk of tiny-kernel's file system (TinyKernel/files/KFS.ml) on
the host, with the kernel's own code. Each file named goes on the disk under
its name; a name with / makes the directories on its way, and a name that
ends with / is an empty directory. Files that are one on the host (hard
links, ln) are one on the disk, under each name. tiny-machine -d gives the
disk to the machine, where the kernel shows it at /, with the image's files.
  tiny-mkfs disk.img src/hello.c=hello.c tmp/
                                  8 MB: /src/hello.c, and /tmp, empty
  tiny-mkfs -m 64 disk.img ...    64 MB, the most (64 K blocks of 1 KB)
  tiny-mkfs -l disk.img           reads each file back: its path and size
|}

(* where a file's bytes are put in the machine's memory for the file
 * system to write them, a piece at a time: in the image's area, which
 * the kernel's file system writes from too (its own buffers, the fs
 * area, are at 10 MB) *)
let scratch = 0x100000
let piece = 0x10000

(* Mounts the disk's bytes, the file system's transfers done on them, as
 * the kernel mounts a disk (making the file system when it is blank).
 * The dates are 0, so that the same files make the same disk. *)
let mount (kcaps : < Kcap.fs; .. >) (disk : Bytes.t) : KFS.fs =
  KFS.fs_clock := (fun () -> 0);
  KFS.fs_mount kcaps (fun b a io ->
      match io with
      | KFS.Disk_read -> Bytes.blit disk (b * 1024) KRaw.mem a 1024
      | Disk_write -> Bytes.blit KRaw.mem a disk (b * 1024) 1024)
    0 (Bytes.length disk / 1024)

(* returns the directory at the end of names from d, making each one
 * that is missing *)
let rec directory kcaps fs (d : KFS.inode) (names : string list) =
  match names with
  | [] -> d
  | n :: rest ->
      let sub =
        match KFS.fs_lookup kcaps fs 0 d n with
        | Some i when KFS.fs_is_dir kcaps fs 0 i -> i
        | Some _ -> failwith (n ^ ": a file, not a directory")
        | None -> KFS.fs_create kcaps fs d n KFS.Fs_dir in
      directory kcaps fs sub rest

(* what a name is given: a directory, a file's bytes, or a file already
 * on the disk (a hard link) *)
type contents = Directory | Bytes of string | Link of KFS.inode

(* Makes a name on the disk and returns its inode. A file is committed
 * once written, one commit per file: the blocks written since the last
 * commit are a list that the file system searches. *)
let add kcaps fs (path : string) (contents : contents) : KFS.inode =
  let names = List.filter (fun n -> n <> "") (String.split_on_char '/' path) in
  match contents, List.rev names with
  | Directory, _ ->
      let d = directory kcaps fs 1 names in
      KFS.fs_commit kcaps fs;
      d
  | _, [] -> failwith (path ^ ": no name")
  | (Bytes _ | Link _), name :: rdirs ->
      let d = directory kcaps fs 1 (List.rev rdirs) in
      if KFS.fs_lookup kcaps fs 0 d name <> None then
        failwith (path ^ ": named twice");
      let n =
        match contents with
        | Link n -> KFS.fs_link kcaps fs d name n; n
        | _ -> KFS.fs_create kcaps fs d name KFS.Fs_file in
      let rec write s off =
        if off < String.length s then begin
          let k = min piece (String.length s - off) in
          Bytes.blit_string s off KRaw.mem scratch k;
          KFS.fs_write_at kcaps fs n off KRaw.image_area scratch k;
          write s (off + k)
        end in
      (match contents with Bytes s -> write s 0 | _ -> ());
      KFS.fs_commit kcaps fs;
      n

(* lists each file's path and size, and each directory's path with a /,
 * walking the live tree from the root *)
let rec list kcaps fs (path : string) (d : KFS.inode) : string list =
  List.concat_map (fun (name, i) ->
      let p = path ^ "/" ^ name in
      match KFS.fs_kind kcaps fs 0 i with
      | KFS.Fs_dir, _, _ -> (p ^ "/\n") :: list kcaps fs p i
      | Fs_file, size, _ -> [ p ^ " " ^ string_of_int size ^ "\n" ])
    (KFS.fs_entries kcaps fs 0 d)

(* See TinyMkfs.mli *)
type spec = File of string * Fpath.t | Dir of string

(* name=file or directory/, as the command line gives them *)
let spec (s : string) : spec =
  match String.index_opt s '=' with
  | Some i ->
      File (String.sub s 0 i,
            Fpath.v (String.sub s (i + 1) (String.length s - i - 1)))
  | None when s <> "" && s.[String.length s - 1] = '/' -> Dir s
  | None -> failwith (s ^ ": not name=file nor directory/")

let make (caps : < Cap.open_in; .. >) (kcaps : < Kcap.fs; .. >) (mb : int)
    (specs : spec list) : Common.blob =
  let disk = Bytes.make (mb * 0x100000) '\000' in
  let fs = mount kcaps disk in
  (* the host's files with several names (hard links: install's ln),
   * keyed by device and inode, each with the disk's inode of its first
   * name *)
  let seen = Hashtbl.create 16 in
  specs |> List.iter (fun spec ->
    match spec with
    | File (name, file) ->
        let st = Unix.stat (Fpath.to_string file) in
        (match Hashtbl.find_opt seen (st.st_dev, st.st_ino) with
         | Some n -> ignore (add kcaps fs name (Link n))
         | None ->
             let n = add kcaps fs name (Bytes (TinyLibSystem.read_file caps file)) in
             if st.st_nlink > 1 then
               Hashtbl.add seen (st.st_dev, st.st_ino) n)
    | Dir name -> ignore (add kcaps fs name Directory));
  Bytes.to_string disk

let files (kcaps : < Kcap.fs; .. >) (disk : Common.blob) : string list =
  list kcaps (mount kcaps (Bytes.of_string disk)) "" 1

(*****************************************************************************)
(* Entry point *)
(*****************************************************************************)

let main (kcaps : < Kcap.fs; .. >)
    (caps : < Cap.open_in; Cap.open_out; Cap.stdout; Cap.stderr; .. >)
    (argv : string array) : Exit.t =
  let make_to mb img args =
    let disk = make caps kcaps mb (List.map spec args) in
    TinyLibSystem.write_file caps (Fpath.v img) disk;
    Exit.OK in
  let megabytes s =
    match int_of_string_opt s with
    | Some n when n >= 1 && n <= 64 -> Some n
    | _ -> None in
  try
    match List.tl (Array.to_list argv) with
    | ("-h" | "--help") :: _ -> TinyLibSystem.print caps help; Exit.OK
    | [ "-l"; img ] ->
        let disk = TinyLibSystem.read_file caps (Fpath.v img) in
        TinyLibSystem.print caps (String.concat "" (files kcaps disk));
        Exit.OK
    | "-m" :: m :: img :: args when megabytes m <> None ->
        make_to (Option.get (megabytes m)) img args
    | img :: args when img <> "" && img.[0] <> '-' -> make_to 8 img args
    | _ -> TinyLibSystem.eprint caps (usage ^ "   (-h: how)\n"); Exit.Code 2
  with
  | Sys_error e | Failure e -> Exit.Err e
  | Unix.Unix_error (e, _, f) -> Exit.Err (f ^ ": " ^ Unix.error_message e)
  | KFS.Disk_full -> Exit.Err "the disk is full: -m more megabytes"

(* the file system's memory is this program's, KRaw's array: its cap
 * from Kcap.main(), as the kernel's boot has it *)
let () = Kcap.main (fun kcaps -> TinyLibSystem.main "tiny-mkfs" (main kcaps))
