(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The office suite's tool: a viewer of the right track with a phrase
 * for each of its applications, each launched by a middle click, as
 * the Tool's Office.view opens it. A tool of its own, as Oberon's
 * Draw.Tool beside System.Tool, so that the Tool keeps a line for the
 * suite and stays short.
 *)

let tool : string =
  "Word.view \"letter\"\nSheet.view \"micro/system/budget.sheet\"\n"
  ^ "Chart.view \"micro/system/budget.sheet\" \"b1:b5\" \"a1:a5\"\n"
  ^ "Slides.view \"micro/docs/pages/Talk.md\"\nPaint.view\n"

(* [view env] opens the suite's tool. *)
let view (_ : Cap.t) : unit =
  ignore (Viewers.open_text "Office" (Texts.create tool) Viewers.Right)
