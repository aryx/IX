(*s: micro/kernel/Files.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The files: a flat directory of names, where a name may hold '/'
 * ("lib/List.ml"), which gives directories without their code, as
 * Plan 9's archives and Oberon's first file system did. A file is its
 * bytes in sectors one after the other, so it is read and written
 * whole, by sectors, and its place is found first fit.
 *
 *     sector 0       the magic "uIX1"
 *     sectors 1-16   the directory: 256 entries of 64 bytes,
 *                    a name (56 bytes, NUL padded), the first sector,
 *                    the length in bytes (little-endian words)
 *     sectors 17-    the files' bytes
 *
 * No B-tree, no sector table, no cache: the directory is read from the
 * disk at each call, so two modules using Files at once (the image's
 * and a loaded one) see the same files. A file rewritten bigger moves,
 * and the holes it leaves are filled by the next files that fit; a
 * disk full of holes would want them moved together, not done.
 *
 * dropped:
 * Against t-IX's file system (KFS, in tiny-kernel): the inodes and
 * their direct and indirect blocks, a file here being one run of
 * sectors; directories, links and dates; writing nothing in place, so a
 * machine stopped in the middle of a write can leave the directory and
 * the bytes apart, where KFS commits by one block; the collector of
 * free blocks, first fit finding them here; and the snapshots of
 * /dump, which Vcs keeps instead, as files.
 *)

(*****************************************************************************)
(* The layout *)
(*****************************************************************************)

(*s: exceptions [[Files]] *)
exception Disk_full
exception Bad_name of string
(*e: exceptions [[Files]] *)

(*s: constants [[Files]] layout *)
let size : int = Disk.sector_size
let magic : string = "uIX1"
let dir_sectors : int = 16
let entry : int = 64
let name_max : int = 56
let entries : int = dir_sectors * size / entry
(*e: constants [[Files]] layout *)

(*****************************************************************************)
(* The directory *)
(*****************************************************************************)

(*s: function [[Files.get_byte_]] *)
let get_byte_ (b : bytes) (i : int) : int = Char.code (Bytes.get b i)
(*e: function [[Files.get_byte_]] *)

(*s: function [[Files.get_word]] *)
(* A word at off, little-endian, as the machine's. *)
let get_word (b : bytes) (off : int) : int =
  get_byte_ b off
  lor (get_byte_ b (off + 1) lsl 8)
  lor (get_byte_ b (off + 2) lsl 16)
  lor (get_byte_ b (off + 3) lsl 24)
(*e: function [[Files.get_word]] *)

(*s: function [[Files.set_word]] *)
let set_word (b : bytes) (off : int) (w : int) : unit =
  for i = 0 to 3 do
    Bytes.set b (off + i) (Char.chr ((w lsr (8 * i)) land 255))
  done
(*e: function [[Files.set_word]] *)

(*s: function [[Files.get_sectors_]] *)
(* The sectors from s that b holds, read into b, or written from it. *)
let get_sectors_ (r : Cap.read) (s : int) (b : bytes) : unit =
  for i = 0 to (Bytes.length b / size) - 1 do
    Disk.read r (s + i) b (i * size)
  done
(*e: function [[Files.get_sectors_]] *)
(*s: function [[Files.put_sectors_]] *)
let put_sectors_ (d : Cap.disk) (s : int) (b : bytes) : unit =
  for i = 0 to (Bytes.length b / size) - 1 do
    Disk.write d (s + i) b (i * size)
  done
(*e: function [[Files.put_sectors_]] *)

(*s: function [[Files.directory]] *)
let directory (r : Cap.read) : bytes =
  let dir = Bytes.make (dir_sectors * size) '\000' in
  get_sectors_ r 1 dir;
  dir
(*e: function [[Files.directory]] *)

(*s: function [[Files.save]] *)
let save (d : Cap.disk) (dir : bytes) : unit = put_sectors_ d 1 dir
(*e: function [[Files.save]] *)

(*s: function [[Files.name_end_]] *)
(* [name_end_ dir e n]: the length of the entry e's name, from n. *)
let rec name_end_ (dir : bytes) (e : int) (n : int) : int =
  match () with
  | _ when n = name_max || Bytes.get dir ((e * entry) + n) = '\000' -> n
  | _ -> name_end_ dir e (n + 1)
(*e: function [[Files.name_end_]] *)

(*s: function [[Files.name]] *)
(* The name of the entry e, "" when the entry is free. *)
let name (dir : bytes) (e : int) : string =
  String.init (name_end_ dir e 0) (fun i -> Bytes.get dir ((e * entry) + i))
(*e: function [[Files.name]] *)

(*s: function [[Files.set_name]] *)
let set_name (dir : bytes) (e : int) (s : string) : unit =
  Bytes.fill dir (e * entry) name_max '\000';
  Bytes.blit_string s 0 dir (e * entry) (String.length s)
(*e: function [[Files.set_name]] *)

(*s: functions [[Files]] fields of an entry *)
let start (dir : bytes) (e : int) : int = get_word dir ((e * entry) + 56)
let length (dir : bytes) (e : int) : int = get_word dir ((e * entry) + 60)
(*e: functions [[Files]] fields of an entry *)

(*s: function [[Files.same_]] *)
(* [same_ dir e s i]: whether the entry e's name has s's bytes from i. *)
let rec same_ (dir : bytes) (e : int) (s : string) (i : int) : bool =
  i = String.length s
  || (Bytes.get dir ((e * entry) + i) = s.[i] && same_ dir e s (i + 1))
(*e: function [[Files.same_]] *)

(*s: function [[Files.named]] *)
(* Whether the entry e is named s, compared in place. *)
let named (dir : bytes) (e : int) (s : string) : bool =
  let n = String.length s in
  same_ dir e s 0 && (n = name_max || Bytes.get dir ((e * entry) + n) = '\000')
(*e: function [[Files.named]] *)

(*s: function [[Files.find_from_]] *)
(* [find_from_ dir s e]: the entry named s, from e on, or one free when s
 * is "". *)
let rec find_from_ (dir : bytes) (s : string) (e : int) : int option =
  match () with
  | _ when e = entries -> None
  | _ when named dir e s -> Some e
  | _ -> find_from_ dir s (e + 1)
(*e: function [[Files.find_from_]] *)

(*s: function [[Files.find]] *)
let find (dir : bytes) (s : string) : int option = find_from_ dir s 0
(*e: function [[Files.find]] *)

(*s: function [[Files.sectors_of]] *)
let sectors_of (n : int) : int = (n + size - 1) / size
(*e: function [[Files.sectors_of]] *)

(*s: function [[Files.taken_]] *)
(* The entries in use, from e. *)
let rec taken_ (dir : bytes) (e : int) : int list =
  match () with
  | _ when e = entries -> []
  | _ when named dir e "" -> taken_ dir (e + 1)
  | _ -> e :: taken_ dir (e + 1)
(*e: function [[Files.taken_]] *)

(*s: function [[Files.fit_]] *)
(* [fit_ r k at l]: the first of k free sectors from at, before the
 * files l (their first sector and their sectors, sorted), between two
 * of them, or after the last. *)
let rec fit_ (r : Cap.read) (k : int) (at : int) (l : (int * int) list)
    : int =
  match l with
  | [] when at + k <= Disk.sectors r -> at
  | [] -> raise Disk_full
  | (s, _) :: _ when at + k <= s -> at
  | (s, n) :: rest -> fit_ r k (max at (s + n)) rest
(*e: function [[Files.fit_]] *)

(*s: function [[Files.place]] *)
(* The first sector of k free ones: after the directory, in the first
 * hole between the files that fits. *)
let place (r : Cap.read) (dir : bytes) (k : int) : int =
  taken_ dir 0
  |> List.map (fun e -> (start dir e, sectors_of (length dir e)))
  |> List.sort compare
  |> fit_ r k (1 + dir_sectors)
(*e: function [[Files.place]] *)

(*****************************************************************************)
(* The disk *)
(*****************************************************************************)

(*s: function [[Files.formatted]] *)
(* Whether the disk has a file system; format() makes an empty one. *)
let formatted (r : Cap.read) : bool =
  let b = Bytes.make size '\000' in
  Disk.read r 0 b 0;
  String.sub (Bytes.to_string b) 0 4 = magic
(*e: function [[Files.formatted]] *)

(*s: function [[Files.format]] *)
let format (d : Cap.disk) : unit =
  let b = Bytes.make size '\000' in
  for i = 0 to 3 do Bytes.set b i magic.[i] done;
  Disk.write d 0 b 0;
  save d (Bytes.make (dir_sectors * size) '\000')
(*e: function [[Files.format]] *)

(*****************************************************************************)
(* The files *)
(*****************************************************************************)

(*s: function [[Files.read]] *)
(* [read r name]: the file's bytes; Not_found when there is none. *)
let read (r : Cap.read) (s : string) : string =
  let dir = directory r in
  match find dir s with
  | None -> raise Not_found
  | Some e ->
      let n = length dir e in
      let b = Bytes.make (sectors_of n * size) '\000' in
      get_sectors_ r (start dir e) b;
      String.sub (Bytes.to_string b) 0 n
(*e: function [[Files.read]] *)

(*s: function [[Files.write]] *)
(* [write d name text]: the file name made or replaced. Bad_name when
 * the name is empty or longer than 56 bytes; Disk_full when no room is
 * left, for its bytes or in the directory. *)
let write (d : Cap.disk) (s : string) (text : string) : unit =
  if s = "" || String.length s > name_max then raise (Bad_name s);
  let dir = directory (Cap.read d) in
  let e =
    match find dir s with
    | Some e -> e
    | None -> (
        match find dir "" with Some e -> e | None -> raise Disk_full)
  in
  (* its old sectors free, so that it may stay where it was *)
  set_name dir e "";
  let n = String.length text in
  let at = place (Cap.read d) dir (sectors_of n) in
  let b = Bytes.make (sectors_of n * size) '\000' in
  Bytes.blit_string text 0 b 0 n;
  set_name dir e s;
  set_word dir ((e * entry) + 56) at;
  set_word dir ((e * entry) + 60) n;
  Trap.critical (fun () -> put_sectors_ d at b; save d dir)
(*e: function [[Files.write]] *)

(*s: function [[Files.exists]] *)
let exists (r : Cap.read) (s : string) : bool = find (directory r) s <> None
(*e: function [[Files.exists]] *)

(*s: function [[Files.remove]] *)
let remove (d : Cap.disk) (s : string) : unit =
  let dir = directory (Cap.read d) in
  match find dir s with
  | None -> raise Not_found
  | Some e ->
      set_name dir e "";
      Trap.critical (fun () -> save d dir)
(*e: function [[Files.remove]] *)

(*s: function [[Files.list]] *)
(* The files' names, in the directory's order. *)
let list (r : Cap.read) : string list =
  let dir = directory r in
  List.map (name dir) (taken_ dir 0)
(*e: function [[Files.list]] *)
(*e: micro/kernel/Files.ml *)
