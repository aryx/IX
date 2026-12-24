(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The source files: those on the console's input, which Boot writes
 * to the disk, and the names of the files that the programs on u-IX
 * read from there (Boot, Self). On the input, each file is a line with
 * its name, a line with its number of lines, then its lines; an empty
 * line ends them (micro/tests/boot.sh and self.sh write them).
 *)

(*****************************************************************************)
(* Names *)
(*****************************************************************************)

(* The index of the last c in s before i, -1 if none. *)
let rec last (s : string) (c : char) (i : int) : int =
  if i < 0 || s.[i] = c then i else last s c (i - 1)

(* lib/List.ml is the module List, and hello.ml the module Hello, as
 * OCaml names them. *)
let module_name (file : string) : string =
  let start = last file '/' (String.length file - 1) + 1 in
  let stop = last file '.' (String.length file - 1) in
  let c = file.[start] in
  let upper = if c >= 'a' && c <= 'z' then Char.chr (Char.code c - 32) else c in
  String.make 1 upper ^ String.sub file (start + 1) (stop - start - 1)

(*****************************************************************************)
(* Files and lines *)
(*****************************************************************************)

(* [read_lines b n]: n lines of the input added to b. *)
let rec read_lines (b : Buffer.t) (n : int) : unit =
  if n > 0 then begin
    Buffer.add_string b (read_line ());
    Buffer.add_char b '\n';
    read_lines b (n - 1)
  end

(* The next file, its name and its text; None at the end, an empty
 * line or the input's. *)
let next () : (string * string) option =
  let name = try read_line () with End_of_file -> "" in
  if name = "" then None
  else
    let b = Buffer.create 4096 in
    read_lines b (int_of_string (read_line ()));
    Some (name, Buffer.contents b)

(* The lines of a text, the empty ones dropped: the files init and
 * build list files so. *)
let rec lines (s : string) : string list =
  if s = "" then []
  else
    let n = String.length s in
    let i = if String.contains s '\n' then String.index s '\n' else n in
    let rest = if i = n then "" else String.sub s (i + 1) (n - i - 1) in
    if i = 0 then lines rest else String.sub s 0 i :: lines rest
