(*s: micro/examples/Echo.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The fourth example: a pane that answers what is typed in it. It draws
 * nothing: its body is a text, as a page's or a file's, and Return gives
 * its last line to a function, whose result is put after it. The Shell
 * and the text adventure (Cave) are made this way.
 *
 *     Echo.view
 *)

(*s: constant [[Echo.prompt]] *)
let prompt : string = "> "
(*e: constant [[Echo.prompt]] *)

(*s: function [[Echo.answer]] *)
(* The line comes with the prompt before it, and the answer ends with
 * the next one. *)
let answer (line : string) : string =
  let n = String.length line and from = String.length prompt in
  "\nBackwards: "
  ^ String.init (max 0 (n - from)) (fun (i : int) -> line.[n - 1 - i])
  ^ "\n" ^ prompt
(*e: function [[Echo.answer]] *)

(*s: function [[Echo.view]] *)
let view (_ : Cap.t) : unit =
  ignore (Panes.open_shell "Echo" (Texts.create prompt) answer)
(*e: function [[Echo.view]] *)
(*e: micro/examples/Echo.ml *)
