(*s: micro/system/Console.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The shell on the console, for u-IX without a screen (make run): each
 * line typed is a command, or a phrase, run as Shell.run does and its
 * answer printed, until the input ends.
 *
 * How it runs: make run builds the boot image (micro-ml, the loader,
 * the toplevel and Boot, compiled by the host's micro-ml), then
 * run.sh starts it on micro-machine:
 *
 *     cat _make/input - |
 *       micro-machine -m 64 -d _make/disk -net-out _make/boot.img
 *
 * _make/input holds the system's sources (the library, the drivers,
 * the graphics, the interface, the applications, this module last)
 * and init, the list of their names. Boot writes them to the disk,
 * then compiles and runs each module init lists, in order. This one
 * comes in place of Desktop, and its initialization runs the loop, so
 * the boot never returns: the loop reads the terminal's lines, which
 * come after the sources on the console (the - of cat).
 *)

(*s: constant [[Console.caps]] *)
let caps : Cap.t = Cap.boot ()
(*e: constant [[Console.caps]] *)

(*s: function [[Console.loop]] *)
let rec loop () : unit =
  print_string Shell.prompt;
  let line = try Some (read_line ()) with End_of_file -> None in
  match line with
  | None -> print_string "\n"
  | Some l ->
      let a = Shell.run caps.read l in
      if a <> "" then print_string (a ^ "\n");
      loop ()
(*e: function [[Console.loop]] *)

(*s: function [[Console.()]] *)
let () =
  Trap.start ();
  loop ()
(*e: function [[Console.()]] *)
(*e: micro/system/Console.ml *)
