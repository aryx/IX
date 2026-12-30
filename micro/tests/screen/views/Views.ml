(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* One text shown by two views, a figure of the book (tests/screen.sh):
 * each has its width, so its lines, and its caret or its selection. *)

let caps : Cap.t = Cap.boot ()
let font : Font.t = Font.load caps.read "micro/fonts/plan9.hex"

let b : Graphics.bitmap =
  Graphics.create (Screen.width caps.screen) (Screen.height caps.screen)

let text : Texts.t =
  Texts.create
    ("(* The words of s, without the spaces. *)\n"
     ^ "let words (s : string) : string list =\n"
     ^ "  List.filter (fun w -> w <> \"\")\n"
     ^ "    (String.split_on_char ' ' s)\n")

let view (left : int) (right : int) : TextView.t =
  let v = TextView.create text TextView.Paper in
  v.rect <- { left; top = 16; right; bottom = 160 };
  v.syntax <- Some Syntax.styles;
  v

let show (v : TextView.t) : unit =
  let r = v.rect in
  TextView.draw b font v;
  Graphics.draw b (Graphics.whole b) (Color Graphics.black)
    (Frame { left = r.left - 1; top = r.top - 1; right = r.right + 1;
             bottom = r.bottom + 1 })

let () =
  let all = Graphics.whole b in
  Graphics.draw b all (Color Graphics.white) (Box all);
  let wide = view 16 368 and narrow = view 400 576 in
  wide.caret <- 51;
  narrow.sel <- (46, 80);
  show wide;
  show narrow;
  Screen.show caps.screen b.pixels
