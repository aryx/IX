(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Sources.mli
 *)

(* The index of the last c in s before i, -1 if none. *)
let rec last (s : string) (c : char) (i : int) : int =
  if i < 0 || s.[i] = c then i else last s c (i - 1)

let module_name (file : string) : string =
  let start = last file '/' (String.length file - 1) + 1 in
  let stop = last file '.' (String.length file - 1) in
  String.sub file start (stop - start)

let is_interface (file : string) : bool =
  let n = String.length file in
  n > 4 && String.sub file (n - 4) 4 = ".mli"

let rec read_lines (b : Buffer.t) (n : int) : unit =
  if n > 0 then begin
    Buffer.add_string b (read_line ());
    Buffer.add_char b '\n';
    read_lines b (n - 1)
  end

(* The next file, None at the empty line that ends the input. *)
let next () : (string * string) option =
  let name = try read_line () with End_of_file -> "" in
  if name = "" then None
  else begin
    let b = Buffer.create 4096 in
    read_lines b (int_of_string (read_line ()));
    Some (name, Buffer.contents b)
  end
