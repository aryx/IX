(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The boot, for now: the image is the kernel and micro-ml, and it
 * loads the modules that come on the console's input (Sources), the
 * library's first, one after the other, each run as it is loaded. With
 * the disk (stage 5) they will come from there, and with the screen
 * (stage 6) the last one loaded will be the toplevel.
 *)

let rec load_all (l : Load.t) : unit =
  match Sources.next () with
  | None -> ()
  | Some (file, text) ->
      Load.load l file text;
      load_all l

let () =
  try load_all (Load.create ()) with
  | Lexer.Error (f, l, m) ->
      print_string (f ^ ":" ^ string_of_int l ^ ": " ^ m ^ "\n");
      exit 1
  | Compile.Error (f, m) ->
      print_string (f ^ ": " ^ m ^ "\n");
      exit 1
