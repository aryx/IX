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
 * span's end. No span is kept: a call of emit makes its partial
 * applications (u-ML's f a b is (f a) b), and nothing is made per
 * pixel. Nile's own spans carry coverage, for edges smoothed; u-IX's
 * fonts are bitmaps, and its spans are whole pixels.
 *
 * A pixel is a byte, red, green and blue in 3, 3 and 2 bits, as the
 * machine's screen's (Screen).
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

(* The pixel of a colour, r, g and b each from 0 to 255. *)
let rgb (r : int) (g : int) (b : int) : int =
  ((r lsr 5) lsl 5) lor ((g lsr 5) lsl 2) lor (b lsr 6)

let black : int = 0
let white : int = 255

(*****************************************************************************)
(* The stages *)
(*****************************************************************************)

(* The runs of set bits of a font's row, from x. *)
let rec runs (bits : int) (x : int) (y : int) (i : int)
    (emit : int -> int -> int -> unit) : unit =
  if i < Font.width then
    if bits land (1 lsl i) = 0 then runs bits x y (i + 1) emit
    else begin
      let rec stop (j : int) : int =
        if j < Font.width && bits land (1 lsl j) <> 0 then stop (j + 1) else j
      in
      let j = stop i in
      emit y (x + i) (x + j);
      runs bits x y j emit
    end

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
      for i = 0 to String.length s - 1 do
        for row = 0 to Font.height - 1 do
          runs (Font.row f s.[i] row) (x + (i * Font.width)) (y + row) 0 emit
        done
      done

let clip (r : rect) (emit : int -> int -> int -> unit) (y : int) (x0 : int)
    (x1 : int) : unit =
  if y >= r.top && y < r.bottom then begin
    let a = max x0 r.left and b = min x1 r.right in
    if a < b then emit y a b
  end

let paint (b : bitmap) (p : paint) (y : int) (x0 : int) (x1 : int) : unit =
  let row = y * b.width in
  match p with
  | Color c -> Bytes.fill b.pixels (row + x0) (x1 - x0) (Char.chr c)
  | Invert ->
      for x = x0 to x1 - 1 do
        let v = Char.code (Bytes.get b.pixels (row + x)) in
        Bytes.set b.pixels (row + x) (Char.chr (255 - v))
      done

(* The shape s painted with p onto b, within r. *)
let draw (b : bitmap) (r : rect) (p : paint) (s : shape) : unit =
  let r =
    { left = max r.left 0; top = max r.top 0; right = min r.right b.width;
      bottom = min r.bottom b.height }
  in
  spans s (clip r (paint b p))

(* In pixels. *)
let text_width (s : string) : int = String.length s * Font.width
