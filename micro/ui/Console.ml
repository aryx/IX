(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Console.mli
 *)

let rec loop () : unit =
  print_string "# ";
  let line = try Some (read_line ()) with End_of_file -> None in
  match line with
  | None -> print_string "\n"
  | Some "" -> loop ()
  | Some phrase ->
      print_string (Command.run phrase ^ "\n");
      loop ()

let () = loop ()
