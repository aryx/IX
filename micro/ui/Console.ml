(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Console.mli
 *)

let caps : Cap.t = Cap.boot ()

let rec loop () : unit =
  print_string Shell.prompt;
  let line = try Some (read_line ()) with End_of_file -> None in
  match line with
  | None -> print_string "\n"
  | Some l ->
      let a = Shell.run caps l in
      if a <> "" then print_string (a ^ "\n");
      loop ()

let () = loop ()
