(*s: micro/compiler/Sources.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The source files: those on the console's input, which Boot writes
 * to the disk, and the names of the files that the programs on u-IX
 * read from there (Boot, MicroMLUix). On the input, each file is a line with
 * its name, a line with its number of lines, then its lines; an empty
 * line ends them (micro/tests/boot.sh and self.sh write them).
 *)

(*****************************************************************************)
(* Names *)
(*****************************************************************************)

(*s: function [[Sources.last]] *)
(* The index of the last c in s before i, -1 if none. *)
let rec last (s : string) (c : char) (i : int) : int =
  if i < 0 || s.[i] = c then i else last s c (i - 1)
(*e: function [[Sources.last]] *)

(*s: function [[Sources.module_name]] *)
(* lib/List.ml is the module List, and hello.ml the module Hello, as
 * OCaml names them. *)
let module_name (file : string) : string =
  let start = last file '/' (String.length file - 1) + 1 in
  let stop = last file '.' (String.length file - 1) in
  let c = file.[start] in
  let upper = if c >= 'a' && c <= 'z' then Char.chr (Char.code c - 32) else c in
  String.make 1 upper ^ String.sub file (start + 1) (stop - start - 1)
(*e: function [[Sources.module_name]] *)

(*****************************************************************************)
(* Files and lines *)
(*****************************************************************************)

(*s: function [[Sources.read_lines]] *)
(* [read_lines b n]: n lines of the input added to b. *)
let rec read_lines (b : Buffer.t) (n : int) : unit =
  if n > 0 then begin
    Buffer.add_string b (read_line ());
    Buffer.add_char b '\n';
    read_lines b (n - 1)
  end
(*e: function [[Sources.read_lines]] *)

(*s: function [[Sources.next]] *)
(* The next file, its name and its text; None at the end, an empty
 * line or the input's. *)
let next () : (string * string) option =
  let name = try read_line () with End_of_file -> "" in
  if name = "" then None
  else
    let b = Buffer.create 4096 in
    read_lines b (int_of_string (read_line ()));
    Some (name, Buffer.contents b)
(*e: function [[Sources.next]] *)

(*s: function [[Sources.lines]] *)
(* The lines of a text, the empty ones dropped: the files init and
 * build list files so. *)
let lines (s : string) : string list =
  List.filter (fun l -> l <> "") (String.split_on_char '\n' s)
(*e: function [[Sources.lines]] *)
(*e: micro/compiler/Sources.ml *)
