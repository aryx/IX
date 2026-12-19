(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The shell on the console, for u-IX without a screen (make run): each
 * line typed is a command, or a phrase, run as Shell.run does and its
 * answer printed, until the input ends.
 *
 * Its initialization runs the loop: it is the last module the boot
 * loads, in place of System.
 *)

let caps : Cap.t = Cap.boot ()

let rec loop () : unit =
  print_string Shell.prompt;
  let line = try Some (read_line ()) with End_of_file -> None in
  match line with
  | None -> print_string "\n"
  | Some l ->
      let a = Shell.run caps.read l in
      if a <> "" then print_string (a ^ "\n");
      loop ()

let () = loop ()
