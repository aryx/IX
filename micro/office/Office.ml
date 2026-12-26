(*s: micro/office/Office.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The office suite's launcher: a pane of the right column with a phrase
 * for each of its applications, each launched by a middle click. The
 * Launcher's Office.view opens it. It is apart, as Oberon's Draw.Tool is
 * beside System.Tool, so that the Launcher keeps a line for the suite
 * and stays short.
 *)

(*s: constants and functions [[Office]] *)
let launcher : string =
  "Word.view \"letter\"\nSheet.view \"micro/system/budget.sheet\"\n"
  ^ "Chart.view \"micro/system/budget.sheet\" \"b1:b5\" \"a1:a5\"\n"
  ^ "Slides.view \"micro/docs/pages/Talk.md\"\nPaint.view\n"

(* [view env] opens the suite's launcher. *)
let view (_ : Cap.t) : unit =
  ignore (Panes.open_text "Office" (Texts.create launcher) Panes.Right)
(*e: constants and functions [[Office]] *)
(*e: micro/office/Office.ml *)
