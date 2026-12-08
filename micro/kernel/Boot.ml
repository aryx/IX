(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The boot: the image is the kernel and micro-ml. On an empty disk it
 * makes a file system; the files that come on the console's input
 * (Sources: the host's way in, the only one before the screen) are
 * written to it, replacing those of the same name. Then it loads the
 * modules that the disk's file init lists, one per line, each X.ml
 * followed by its X.mli when there is one, each run as it is loaded:
 * the library's first, then the programs. With the screen (stage 6),
 * the last one loaded will be the toplevel.
 *)

let rec install (d : Cap.disk) : unit =
  match Sources.next () with
  | None -> ()
  | Some (file, text) ->
      Files.write d file text;
      install d

(* The lines of s, the empty ones dropped. *)
let rec lines (s : string) : string list =
  if s = "" then []
  else
    let n = String.length s in
    let i = if String.contains s '\n' then String.index s '\n' else n in
    let rest = if i = n then "" else String.sub s (i + 1) (n - i - 1) in
    if i = 0 then lines rest else String.sub s 0 i :: lines rest

let load_file (l : Load.t) (d : Cap.disk) (file : string) : unit =
  Load.load l file (Files.read d file);
  let mli = file ^ "i" in
  if Files.exists d mli then Load.load l mli (Files.read d mli)

let () =
  let d = Cap.boot () in
  try
    if not (Files.formatted d) then Files.format d;
    install d;
    List.iter (load_file (Load.create ()) d) (lines (Files.read d "init"))
  with
  | Lexer.Error (f, l, m) ->
      print_string (f ^ ":" ^ string_of_int l ^ ": " ^ m ^ "\n");
      exit 1
  | Compile.Error (f, m) ->
      print_string (f ^ ": " ^ m ^ "\n");
      exit 1
  | Not_found ->
      print_string "boot: a file of init, or init, not on the disk\n";
      exit 1
