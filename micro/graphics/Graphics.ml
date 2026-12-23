(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * Drawing, as a pipeline after STEPS' Nile: a shape becomes spans,
 * pieces of rows of pixels; the spans are clipped to a rectangle; then
 * each is painted onto a bitmap. A rectangle, a text and a frame all go
 * through the same three stages, so a new shape is a new source of
 * spans and nothing else, and a new way to paint (Invert, which shows
 * the caret and the selection as Oberon does) serves every shape.
 *
 *     shape --spans--> (y, x0, x1) --clip--> (y, x0', x1') --paint--> bitmap
 *
 * A stage is a function given the next one: emit y x0 x1, x1 past the
 * span's end. No span is kept. opti: emit y does a row's work once and
 * returns a function for the row's spans, since u-ML's f a b is (f a) b:
 * a call makes a closure for each argument but the last. Nile's own
 * spans carry coverage, for edges smoothed; u-IX's fonts are bitmaps,
 * and its spans are whole pixels.
 *
 * A pixel is a byte, red, green and blue in 3, 3 and 2 bits, as the
 * machine's screen's (Screen).
 *
 * dropped:
 * Against t-IX's graphics (KGraphics in tiny-kernel, TinyLibDraw a
 * program's side): the images other than the one bitmap, named by
 * numbers, and the messages by which a program draws on them; draw's
 * source and mask, a paint being a colour or Invert, so nothing is drawn
 * from another image but the bitmap's own rows moved (move); a
 * character mixed by its mask's levels, a font being bits here; Plan
 * 9's table of colours; and the loops over a row in assembly.
 *)

type bitmap = { width : int; height : int; pixels : bytes }

(* A rectangle: from left to right and top to bottom, the last two
 * excluded. *)
type rect = { left : int; top : int; right : int; bottom : int }

type shape =
  | Box of rect
  | Frame of rect  (* its four sides, a pixel wide *)
  | Text of Font.t * int * int * string  (* its top left at x y *)

type paint = Color of int | Invert

let create (w : int) (h : int) : bitmap =
  { width = w; height = h; pixels = Bytes.make (w * h) '\000' }

let whole (b : bitmap) : rect =
  { left = 0; top = 0; right = b.width; bottom = b.height }

(* Whether the point x y is in r. *)
let inside (r : rect) (x : int) (y : int) : bool =
  x >= r.left && x < r.right && y >= r.top && y < r.bottom

(* The pixel of a colour, r, g and b each from 0 to 255. *)
let rgb (r : int) (g : int) (b : int) : int =
  ((r lsr 5) lsl 5) lor ((g lsr 5) lsl 2) lor (b lsr 6)

let black : int = 0
let white : int = 255
let grey : int = rgb 128 128 128
let paper : int = rgb 255 255 234  (* the pale yellow under texts *)
let pale_blue : int = rgb 170 204 255
let dark_blue : int = rgb 0 0 160
let dark_red : int = rgb 160 0 0
let dark_green : int = rgb 0 96 0

(*****************************************************************************)
(* The stages *)
(*****************************************************************************)

(* The runs of set bits of a font's row, from x. *)
let runs (bits : int) (x : int) (emit : int -> int -> unit) : unit =
  let rec stop (j : int) : int =
    if (bits lsr j) land 1 = 0 then j else stop (j + 1)
  in
  let rec go (i : int) : unit =
    if bits lsr i <> 0 then
      if (bits lsr i) land 1 = 0 then go (i + 1)
      else begin
        let j = stop i in
        emit (x + i) (x + j);
        go j
      end
  in
  go 0

let spans (s : shape) (emit : int -> int -> int -> unit) : unit =
  match s with
  | Box r -> for y = r.top to r.bottom - 1 do emit y r.left r.right done
  | Frame r ->
      emit r.top r.left r.right;
      for y = r.top + 1 to r.bottom - 2 do
        emit y r.left (r.left + 1);
        emit y (r.right - 1) r.right
      done;
      if r.bottom - 1 > r.top then emit (r.bottom - 1) r.left r.right
  | Text (f, x, y, s) ->
      for row = 0 to Font.height - 1 do
        let emit = emit (y + row) in
        for i = 0 to String.length s - 1 do
          runs (Font.row f s.[i] row) (x + (i * Font.width)) emit
        done
      done

let clip (r : rect) (emit : int -> int -> int -> unit) (y : int)
    : int -> int -> unit =
  if y < r.top || y >= r.bottom then fun _ _ -> ()
  else begin
    let emit = emit y in
    fun x0 x1 ->
      let a = if x0 < r.left then r.left else x0 in
      let b = if x1 > r.right then r.right else x1 in
      if a < b then emit a b
  end

let paint (b : bitmap) (p : paint) (y : int) : int -> int -> unit =
  let row = y * b.width in
  match p with
  | Color c ->
      let c = Char.chr c in
      fun x0 x1 -> Bytes.fill b.pixels (row + x0) (x1 - x0) c
  | Invert ->
      fun x0 x1 ->
        for x = row + x0 to row + x1 - 1 do
          let v = Char.code (Bytes.get b.pixels x) in
          Bytes.set b.pixels x (Char.chr (255 - v))
        done

(* The shape s painted with p onto b, within r. *)
let draw (b : bitmap) (r : rect) (p : paint) (s : shape) : unit =
  let r =
    { left = max r.left 0; top = max r.top 0; right = min r.right b.width;
      bottom = min r.bottom b.height }
  in
  spans s (clip r (paint b p))

(* move b r dy: r's pixels copied dy rows lower, or higher when dy is
 * negative; row by row, from the side where none is lost. *)
let move (b : bitmap) (r : rect) (dy : int) : unit =
  let row (y : int) : unit =
    let at = (y * b.width) + r.left in
    Bytes.blit b.pixels at b.pixels (at + (dy * b.width)) (r.right - r.left)
  in
  if dy < 0 then for y = r.top to r.bottom - 1 do row y done
  else for k = 1 to r.bottom - r.top do row (r.bottom - k) done

(* In pixels. *)
let text_width (s : string) : int = String.length s * Font.width
