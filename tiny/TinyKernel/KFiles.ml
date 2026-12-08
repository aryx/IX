(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See KFiles.mli *)

(*****************************************************************************)
(* The files: a tree of ML values *)
(*****************************************************************************)

type node = [%mli]
and data = [%mli]

let data s =
  let b = Bytes.make (String.length s) ' ' in
  Bytes.blit_string s 0 b 0 (String.length s);
  { dbytes = b; dsize = String.length s; dtime = 0 }
let text d = Bytes.sub_string d.dbytes 0 d.dsize

type pipe = [%mli]

type file = [%mli]
and opened = [%mli]
and drawing = [%mli]

and box = [%mli]

and link = [%mli]

and call = [%mli]

and voice = [%mli]

and trace = [%mli]

(* The image's files (and /dev), and the tree a path starts from. They
 * are the same when there is no disk. With a disk, the boot makes the
 * top a union, Plan 9's way: the disk's root first, then /boot (the
 * image's files alone) and /dump, then the image's files again, so
 * that /bin is the disk's /bin and /boot/bin together *)
let root = Dir (ref [])
let top = ref root

(* a path's names from the root: the current directory's first unless
 * it starts with /, "." dropped, ".." the name before it removed (by
 * the text, as Plan 9's cleanname: no ".." in a directory) *)
let names cwd path =
  let start =
    if String.length path > 0 && path.[0] = '/' then [] else List.rev cwd in
  List.rev (List.fold_left (fun acc n ->
    if n = "" || n = "." then acc
    else if n = ".." then (match acc with [] -> [] | _ :: r -> r)
    else n :: acc)
    start (String.split_on_char '/' path))

let is_dir (caps : < Kcap.fs; .. >) node =
  match node with
  | Dir _ | Union _ -> true
  | Disk (fs, r, i) -> KFS.fs_is_dir caps fs r i
  | _ -> false

(* In a union, the name is looked up in each directory. The first one
 * found is the answer, unless it is a directory found in several: then
 * the answer is their union (/bin, in the disk and in the image) *)
let rec walk (caps : < Kcap.fs; .. >) node ns =
  match ns, node with
  | [], _ -> Some node
  | n :: rest, Dir d ->
      (match List.assoc_opt n !d with
       | Some c -> walk caps c rest
       | None -> None)
  | n :: rest, Disk (fs, r, i) when KFS.fs_is_dir caps fs r i ->
      (match KFS.fs_lookup caps fs r i n with
       | None -> None
       | Some j -> walk caps (Disk (fs, r, j)) rest)
  | n :: rest, Union l ->
      (match List.fold_left (fun acc m ->
         match walk caps m [ n ] with Some c -> acc @ [ c ] | None -> acc)
         [] l with
       | [] -> None
       | [ c ] -> walk caps c rest
       | c :: more ->
           if is_dir caps c then
             walk caps (Union (List.filter (is_dir caps) (c :: more))) rest
           else walk caps c rest)
  | _ -> None

(* a directory's names and what they are (in a union, a name once: the
 * first) *)
let rec children (caps : < Kcap.fs; .. >) node =
  match node with
  | Dir d -> !d
  | Disk (fs, r, i) ->
      List.map (fun (name, j) -> name, Disk (fs, r, j))
        (KFS.fs_entries caps fs r i)
  | Union l ->
      List.fold_left (fun acc m ->
        acc @ List.filter (fun (name, _) ->
          not (List.exists (fun (k, _) -> k = name) acc))
          (children caps m)) [] l
  | _ -> []

(* where a directory's new names go: a union's first *)
let rec home node = match node with Union (m :: _) -> home m | _ -> node

(* the directory a path's last name is in (where it would be made: a
 * Dir, or a directory on the disk), and that name *)
let dir_of (caps : < Kcap.fs; .. >) ns =
  match List.rev ns with
  | [] -> None
  | last :: r ->
      (match walk caps !top (List.rev r) with
       | Some n when is_dir caps n -> Some (home n, last)
       | _ -> None)

(* a directory read as a file: an entry of 80 bytes per name, t6's (its
 * name, its type, a first block, its size), which ls reads, but for
 * the name's 64 bytes, the disk's, and the date of the last write after
 * the size. The first block, which this kernel has no use for,
 * says the file's links instead: how many names it has. *)
let word n = String.init 4 (fun k -> Char.chr ((n lsr (8 * k)) land 255))

(* a node's names: the entries in the whole tree that hold the same
 * value (==), the file itself and not a copy of it *)
let links node =
  let rec count d =
    List.fold_left (fun acc (_, n) ->
      acc + (if n == node then 1 else 0)
      + (match n with Dir e -> count e | _ -> 0)) 0 !d in
  match root with Dir d -> count d | _ -> 0

(* an entry: a name, a type, the links, a size, a date; a disk's file
 * says its own (its type is 1 or 2 as here); the image's files have the
 * date 0, 2000-01-01, a directory in memory too *)
let entry (caps : < Kcap.fs; .. >) name n =
  let t, size, l = match n with
    | Dir _ -> 1, 0, links n
    | Data d -> 2, d.dsize, links n
    | Rom (_, k) -> 2, k, links n
    | Disk (fs, r, i) ->
        let k, size, l = KFS.fs_kind caps fs r i in
        (match k with Fs_dir -> 1 | Fs_file -> 2), size, l
    | Union _ -> 1, 0, 1
    | _ -> 3, 0, links n in
  let date =
    match n with
    | Data d -> d.dtime
    | Disk (fs, r, i) -> KFS.fs_date caps fs r i
    | _ -> 0 in
  name ^ String.make (64 - String.length name) '\000'
  ^ word t ^ word l ^ word size ^ word date

(* an image's file's bytes, at at in the kernel's memory: n of them as
 * a string, or k of them copied to the memory at a *)
let rom_string (caps : < Kcap.fs; .. >) at n =
  KRaw.row_string caps KRaw.image_area at n
let rom_copy (caps : < Kcap.fs; .. >) area a at k =
  KRaw.row_copy caps area a KRaw.image_area at k

(* /dev/ps's lines, which KProcs, which has the processes, gives *)
let ps_hook = ref (fun () -> "")

let contents (caps : < Kcap.fs; .. >) node =
  match node with
  | Data d -> text d
  | Rom (at, n) -> rom_string caps at n
  | Tty | Screen | Pointer | Speaker -> ""
  | Ps -> !ps_hook ()
  | Disk (fs, r, i) when not (KFS.fs_is_dir caps fs r i) ->
      KFS.fs_contents caps fs r i
  (* (made once: old, acc ^ entry, the listing copied again at each name,
   * quadratic: ls -l of /bin, 55 names each listing it twice, took 7
   * minutes when the entries went from 40 bytes to 80) *)
  | _ ->
      String.concat ""
        (List.map (fun (name, n) -> entry caps name n) (children caps node))

(* [place d name node]: node under name in d; a name with a slash,
 * examples/hello.c, in its directory, which is made the first time *)
let rec place d name node =
  match Common.String_.cut '/' name with
  | None -> d := !d @ [ name, node ]
  | Some (dir, rest) ->
      (match List.assoc_opt dir !d with
       | Some (Dir sub) -> place sub rest node
       | _ ->
           let sub = ref [] in
           d := !d @ [ dir, Dir sub ];
           place sub rest node)

(* the files the image carries after the kernel (the Buildfile's): a
 * path, a line; its size, a line; its bytes; an empty path at the end.
 * A line "link" and another file's path, in place of the size, makes a
 * hard link, as link() does: the same node under a second name, with
 * no bytes (bin/utils, under the name of each of its utilities:
 * bin/cat, bin/ls...) *)
let rec load (caps : < Kcap.fs; .. >) a =
  let rec line a acc =
    let c = KRaw.peekb caps KRaw.image_area a in
    if c = 10 then acc, a + 1
    else line (a + 1) (acc ^ String.make 1 (Char.chr c)) in
  let name, a = line a "" in
  if name <> "" then begin
    let size, a = line a "" in
    match root with
    | Dir d when String.length size > 5 && String.sub size 0 5 = "link " ->
        let target = String.sub size 5 (String.length size - 5) in
        (match walk caps root (names [] target) with
         | Some node -> place d name node
         | None -> ());
        load caps a
    | Dir d ->
        let n = Option.get (int_of_string_opt size) in
        place d name (Rom (a, n));
        load caps (a + n)
    | _ -> ()
  end
