(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* Each shape of Graphics, a figure of the book (tests/screen.sh): the
 * same star is drawn whole, then clipped by a smaller rectangle, then
 * under a box that is inverted. *)

let caps : Cap.t = Cap.boot ()
let font : Font.t = Font.load caps.read "micro/fonts/plan9.hex"

let b : Graphics.bitmap =
  Graphics.create (Screen.width caps.screen) (Screen.height caps.screen)

(* The place of the i-th drawing. *)
let cell (i : int) : Graphics.rect =
  let left = 16 + (i * 96) in
  { left; top = 16; right = left + 80; bottom = 96 }

(* The five corners of a star in r, each joined to the second next. *)
let star (r : Graphics.rect) : Graphics.shape =
  let x = r.left and y = r.top in
  Polygon [ (x + 40, y); (x + 64, y + 76); (x + 2, y + 29); (x + 78, y + 29);
            (x + 16, y + 76) ]

let draw (r : Graphics.rect) (c : int) (s : Graphics.shape) : unit =
  Graphics.draw b r (Color c) s

let label (i : int) (s : string) : unit =
  let r = cell i in
  let x = (r.left + r.right - Graphics.text_width s) / 2 in
  draw (Graphics.whole b) Graphics.black (Text (font, (x, r.bottom + 8), s))

let () =
  let all = Graphics.whole b in
  draw all Graphics.white (Box all);
  draw all Graphics.dark_blue (Box (cell 0));
  label 0 "Box";
  draw all Graphics.dark_blue (Frame (cell 1));
  label 1 "Frame";
  let r = cell 2 in
  let line (y : int) : unit =
    draw all Graphics.dark_red
      (Graphics.Line ((r.left, r.bottom - 1), (r.right - 1, y)))
  in
  line r.top;
  line (r.top + 60);
  label 2 "Line";
  draw all Graphics.dark_green (star (cell 3));
  label 3 "Polygon";
  let r = cell 4 in
  let inner : Graphics.rect =
    { left = r.left + 10; top = r.top + 20; right = r.right - 24;
      bottom = r.bottom - 14 }
  in
  draw inner Graphics.dark_green (star r);
  draw all Graphics.grey (Frame inner);
  label 4 "clipped";
  let r = cell 5 in
  draw all Graphics.dark_green (star r);
  Graphics.draw b all Invert (Box { r with left = r.left + 40 });
  label 5 "Invert";
  Screen.show caps.screen b.pixels
