(*s: micro/kernel/Command.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The toplevel, as the modules the boot loads reach it. They do not see
 * the image's modules (Load), and the toplevel is the image's: its
 * compiler's tables are those of every module loaded. So the boot
 * leaves its toplevel, a function, in a word of the code area that the
 * collector keeps up to date (a root), and gives that word's address
 * to the machine, as the kernel's entry (Mem.entry()). Command reads it
 * there and calls it: a system call, made by an ordinary call.
 *)

(*****************************************************************************)
(* The kernel's entry *)
(*****************************************************************************)

(*s: functions [[Command]] said *)
(* [say s]: a line said to the user, on the console, and kept for the
 * Log, which the desktop writes when it can (Desktop.heard): a module
 * may say it from anywhere, even from inside a change of the Log's
 * text (Trace). The latest first. *)
let said : string list ref = ref []
let say (s : string) : unit =
  print_endline s;
  said := s :: !said
(*e: functions [[Command]] said *)

(*s: function [[Command.toplevel]] *)
(* The toplevel's seven functions: run, value, answer, names, load,
 * notes and trace, in that order (Toplevel.serve). *)
let toplevel ()
    : (string -> string) * (string -> string -> 'a) * (string -> string)
      * (string -> (string * string) list)
      * (string -> string -> string * string)
      * (string -> string -> (int * int * char * int) list * string)
      * (string -> int * int * (int -> 'a -> string)) =
  let a = Mem.entry () in
  if a = 0 then failwith "Command: no toplevel";
  Mem.obj (Mem.peek a)
(*e: function [[Command.toplevel]] *)

(*****************************************************************************)
(* The commands *)
(*****************************************************************************)

(*s: function [[Command.run]] *)
(* [run phrase]: the phrase, an expression of u-ML in which env is the
 * capabilities (Cap.t), compiled, run and printed as OCaml's toplevel
 * does: "- : int = 3"; or what went wrong. Failure when there is no
 * toplevel. *)
let run (phrase : string) : string =
  let f, _, _, _, _, _, _ = toplevel () in
  Trap.limited (fun () -> f phrase)
(*e: function [[Command.run]] *)

(*s: function [[Command.value]] *)
(* [value phrase ty]: the phrase's value, when its type is ty, as the
 * toplevel prints it ("UI.element"); an exception when not, or when
 * the phrase is wrong. As Mem.obj, the caller says the type it wants:
 * ty is checked, the result's type is the caller's word. *)
let value (phrase : string) (ty : string) : 'a =
  let _, f, _, _, _, _, _ = toplevel () in
  Trap.limited (fun () -> f phrase ty)
(*e: function [[Command.value]] *)

(*s: function [[Command.answer]] *)
(* [answer phrase]: run, the value as a shell prints it (Toplevel.answer). *)
let answer (phrase : string) : string =
  let _, _, f, _, _, _, _ = toplevel () in
  Trap.limited (fun () -> f phrase)
(*e: function [[Command.answer]] *)

(*s: function [[Command.names]] *)
(* [names prefix]: the values loaded whose name starts with prefix, with
 * their types (Toplevel.names). *)
let names (prefix : string) : (string * string) list =
  let _, _, _, f, _, _, _ = toplevel () in
  f prefix
(*e: function [[Command.names]] *)

(*s: function [[Command.typed]] *)
(* Names with their types, a line each: "head : int -> ...". *)
let typed (l : (string * string) list) : string list =
  List.map (fun ((n, t) : string * string) -> n ^ " : " ^ t) l
(*e: function [[Command.typed]] *)

(*s: function [[Command.load]] *)
(* [load file text]: the module of file, prog.ml's Prog, compiled from its
 * text and run, for the phrases that come after (Load.again); its
 * values with their types. Failure, saying the file and the line, when
 * it is wrong. *)
let load (file : string) (text : string) : string list =
  if not (String.ends_with ".ml" file) then
    failwith (file ^ ": its name does not end in .ml");
  let _, _, _, _, f, _, _ = toplevel () in
  let m, error = Trap.limited (fun () -> f file text) in
  if error <> "" then failwith error;
  typed (names (m ^ "."))
(*e: function [[Command.load]] *)

(*s: function [[Command.notes]] *)
(* [notes file text]: text's names, where each is bound, and its first
 * error (Toplevel.notes). *)
let notes (file : string) (text : string)
    : (int * int * char * int) list * string =
  let _, _, _, _, _, f, _ = toplevel () in
  Trap.limited (fun () -> f file text)
(*e: function [[Command.notes]] *)

(*s: function [[Command.trace]] *)
(* [trace name]: the function name's code, its arguments' number, and
 * their printer (Toplevel.trace), for the debugger (Trace). *)
let trace (name : string) : int * int * (int -> 'a -> string) =
  let _, _, _, _, _, _, f = toplevel () in
  f name
(*e: function [[Command.trace]] *)
(*e: micro/kernel/Command.ml *)
