(*s: micro/graphics/Graphics.ml *)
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
 *     draw b r p s = spans s (clip r (paint b p))
 *
 * For example, a Frame from 0 0 to 6 3 (left, top, right, bottom),
 * drawn within r from 2 0 to 9 9:
 *
 *     the shape         spans s          clip r          paint b p
 *                       y  x0 x1         y  x0 x1        x 0123456
 *     ######     -->    0   0  6   -->   0   2  6   -->  0   ####
 *     #    #            1   0  1         (dropped)       1      #
 *     ######            1   5  6   -->   1   5  6        2   ####
 *                       2   0  6   -->   2   2  6
 *
 * A stage is a function given the next one, which it calls for each span
 * (emit y x0 x1, x1 past the span's end), and no span is kept: the
 * spans flow through the stages as they are made. A text's spans are
 * the runs of set bits of its characters' rows, so a character is
 * drawn as a few calls, not pixel by pixel. opti: emit y does a row's
 * work once (clip's test of y, paint's row address) and returns a
 * function for the row's spans, since u-ML's f a b is (f a) b: a call
 * makes a closure for each argument but the last. Nile's own spans
 * carry coverage, for edges smoothed; u-IX's fonts are bitmaps, and
 * its spans are whole pixels.
 *
 * A pixel is a byte, red, green and blue in 3, 3 and 2 bits. The
 * bitmap that Desktop draws in is the screen's own (Screen): a bytes in
 * the heap that nothing but drawing touches, until Screen.show gives
 * its address to the machine's device 3, all of it at once, after each
 * event that changed something. What the machine does with it is the
 * host's (micro/docs/machine.md): on Unix it writes it as a PPM to
 * t-IX's tiny-machine-window, a program of its own on a pipe; under
 * t-IX it sends the rows that changed as draw messages to tiny-kernel's
 * screen; for the tests it keeps the last one, to write to a file.
 *
 *    Graphics.draw --> the screen's bitmap --Screen.show--> device 3
 *        --> tiny-machine-window (Unix), tiny-kernel's draw (t-IX),
 *            or a PPM (the tests)
 *
 * dropped:
 * Against t-IX's graphics (KGraphics in tiny-kernel, TinyLibDraw a
 * program's side): the images other than the one bitmap, named by
 * numbers, and the messages by which a program draws on them; draw's
 * source and mask, a paint being a colour or Invert, so another bitmap
 * is only copied whole (copy), and the bitmap's own rows moved (move); a
 * character mixed by its mask's levels, a font being bits here; Plan
 * 9's table of colours; and the loops over a row in assembly. A
 * program of u-IX draws by calls in its own address space, where one of
 * t-IX writes messages to the kernel's device, which draws them.
 *)

(*****************************************************************************)
(* The types *)
(*****************************************************************************)

(*s: type [[Graphics.bitmap]] *)
type bitmap = { width : int; height : int; pixels : bytes }
(*e: type [[Graphics.bitmap]] *)

(*s: type [[Graphics.rect]] *)
(* A rectangle: from left to right and top to bottom, the last two
 * excluded. *)
type rect = { left : int; top : int; right : int; bottom : int }
(*e: type [[Graphics.rect]] *)

(*s: type [[Graphics.shape]] *)
type shape =
  | Box of rect
  | Frame of rect  (* its four sides, a pixel wide *)
  | Text of Font.t * int * int * string  (* its top left at x y *)
  | Polygon of (int * int) list  (* its corners in order, filled *)
  | Line of int * int * int * int  (* from x0 y0 to x1 y1, a pixel wide *)
(*e: type [[Graphics.shape]] *)

(*s: type [[Graphics.paint]] *)
type paint = Color of int | Invert
(*e: type [[Graphics.paint]] *)

(*s: functions [[Graphics]] simple rectangles and texts *)
let create (w : int) (h : int) : bitmap =
  { width = w; height = h; pixels = Bytes.make (w * h) '\000' }

let whole (b : bitmap) : rect =
  { left = 0; top = 0; right = b.width; bottom = b.height }

(* Whether the point x y is in r. *)
let inside (r : rect) (x : int) (y : int) : bool =
  x >= r.left && x < r.right && y >= r.top && y < r.bottom

(* In pixels. *)
let text_width (s : string) : int = String.length s * Font.width
(*e: functions [[Graphics]] simple rectangles and texts *)

(*****************************************************************************)
(* The colours *)
(*****************************************************************************)

(*s: function [[Graphics.rgb]] *)
(* The pixel of a colour, r, g and b each from 0 to 255. *)
let rgb (r : int) (g : int) (b : int) : int =
  ((r lsr 5) lsl 5) lor ((g lsr 5) lsl 2) lor (b lsr 6)
(*e: function [[Graphics.rgb]] *)

(*s: constants [[Graphics]] colors *)
let black : int = 0
let white : int = 255
let grey : int = rgb 128 128 128

(* The primaries and their mixes, two by two. *)
let red : int = rgb 255 0 0
let green : int = rgb 0 255 0
let blue : int = rgb 0 0 255
let yellow : int = rgb 255 255 0
let cyan : int = rgb 0 255 255
let magenta : int = rgb 255 0 255

(* Softer ones, for texts and frames. *)
let paper : int = rgb 255 255 234  (* the pale yellow under texts *)
let pale_blue : int = rgb 170 204 255
let dark_blue : int = rgb 0 0 160
let dark_red : int = rgb 160 0 0
let dark_green : int = rgb 0 96 0
let light_grey : int = rgb 192 192 192  (* what the eye is to skip *)
(*e: constants [[Graphics]] colors *)

(*****************************************************************************)
(* The stages *)
(*****************************************************************************)

(*s: function [[Graphics.run_end]] *)
(* The first clear bit of bits from j. *)
let rec run_end (bits : int) (j : int) : int =
  if (bits lsr j) land 1 = 0 then j else run_end bits (j + 1)
(*e: function [[Graphics.run_end]] *)

(*s: function [[Graphics.runs]] *)
(* [runs bits x emit i]: the runs of set bits of a font's row, from its
 * bit i, emitted as spans from x. opti: runs and run_end are at the
 * top level, where a call makes no closure; nested in runs as two
 * local functions, they made two for each character's row, and a
 * session ran 3.6% more instructions. *)
let rec runs (bits : int) (x : int) (emit : int -> int -> unit) (i : int)
    : unit =
  match () with
  | _ when bits lsr i = 0 -> ()
  | _ when (bits lsr i) land 1 = 0 -> runs bits x emit (i + 1)
  | _ ->
      let j = run_end bits i in
      emit (x + i) (x + j);
      runs bits x emit j
(*e: function [[Graphics.runs]] *)

(*s: function [[Graphics.cross]] *)
(* [cross a b y xs]: xs, and the x where the edge from a to b crosses
 * the row y, at the row's middle, if it does. An edge has its top row
 * and not its bottom one, so a corner between two edges is counted
 * once, and a level edge never. *)
let cross (a : int * int) (b : int * int) (y : int) (xs : int list)
    : int list =
  let top, bottom = if snd a <= snd b then (a, b) else (b, a) in
  let x0, y0 = top in
  let x1, y1 = bottom in
  match () with
  | _ when y < y0 || y >= y1 -> xs
  | _ -> (x0 + ((((2 * (y - y0)) + 1) * (x1 - x0)) / (2 * (y1 - y0)))) :: xs
(*e: function [[Graphics.cross]] *)

(*s: function [[Graphics.pairs]] *)
(* The spans from the first x to the second, the third to the fourth...:
 * inside the polygon by the even-odd rule, the crossings sorted. *)
let rec pairs (emit : int -> int -> unit) (xs : int list) : unit =
  match xs with
  | a :: b :: rest -> emit a b; pairs emit rest
  | _ -> ()
(*e: function [[Graphics.pairs]] *)

(*s: function [[Graphics.fill]] *)
(* A polygon's rows: at each, its edges crossed, from left to right. The
 * edges go from each corner to the next, and from the last to the
 * first. *)
let fill (ps : (int * int) list) (emit : int -> int -> int -> unit)
    : unit =
  let edges =
    List.map2 (fun a b -> (a, b)) ps
      (List.rev_append (List.rev (List.tl ps)) [ List.hd ps ])
  in
  let ys = ps |> List.map snd in
  for y = List.fold_left min (List.hd ys) ys
      to List.fold_left max (List.hd ys) ys - 1 do
    edges
    |> List.fold_left (fun xs e -> cross (fst e) (snd e) y xs) []
    |> List.sort compare
    |> pairs (emit y)
  done
(*e: function [[Graphics.fill]] *)

(*s: type [[Graphics.line_]] *)
(* A line on its way to its end x1 y1: dx and dy its extents, dy
 * negative, and sx and sy the directions of its steps, 1 or -1. *)
type line_ = { x1 : int; y1 : int; dx : int; dy : int; sx : int; sy : int }
(*e: type [[Graphics.line_]] *)

(*s: function [[Graphics.step]] *)
(* [step l emit x y err]: the line's pixels from x y on, a span each, by
 * Bresenham's algorithm. err is dx + dy less what the steps so far
 * strayed from the true line: a step goes along x when 2 err >= dy, and
 * along y when 2 err <= dx, both on a diagonal. Unlike a polygon, the
 * line has no area, and every one of its rows gets its pixels. *)
let rec step (l : line_) (emit : int -> int -> int -> unit) (x : int)
    (y : int) (err : int) : unit =
  emit y x (x + 1);
  let e2 = 2 * err in
  let along_x = e2 >= l.dy in
  let along_y = e2 <= l.dx in
  match () with
  | _ when x = l.x1 && y = l.y1 -> ()
  | _ ->
      step l emit
        (if along_x then x + l.sx else x)
        (if along_y then y + l.sy else y)
        (err + (if along_x then l.dy else 0) + (if along_y then l.dx else 0))
(*e: function [[Graphics.step]] *)

(*s: function [[Graphics.sign]] *)
let sign (n : int) : int = if n < 0 then -1 else 1
(*e: function [[Graphics.sign]] *)

(*s: function [[Graphics.spans]] *)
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
          runs (Font.row f s.[i] row) (x + (i * Font.width)) emit 0
        done
      done
  | Polygon [] -> ()
  | Polygon ps -> fill ps emit
  | Line (x0, y0, x1, y1) ->
      let dx = abs (x1 - x0) and dy = - abs (y1 - y0) in
      step { x1; y1; dx; dy; sx = sign (x1 - x0); sy = sign (y1 - y0) }
        emit x0 y0 (dx + dy)
(*e: function [[Graphics.spans]] *)

(*s: function [[Graphics.clip]] *)
let clip (r : rect) (emit : int -> int -> int -> unit) (y : int)
    : int -> int -> unit =
  match () with
  | _ when y < r.top || y >= r.bottom -> fun _ _ -> ()
  | _ ->
      let emit = emit y in
      fun x0 x1 ->
        let a = if x0 < r.left then r.left else x0 in
        let b = if x1 > r.right then r.right else x1 in
        if a < b then emit a b
(*e: function [[Graphics.clip]] *)

(*s: function [[Graphics.paint]] *)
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
(*e: function [[Graphics.paint]] *)

(*****************************************************************************)
(* Drawing *)
(*****************************************************************************)

(*s: function [[Graphics.draw]] *)
(* The shape s painted with p onto b, within r.
 *
 * opti: a box of one colour is clipped once, not at each row; a frame is
 * four such boxes. Through the stages, each row of a box called two
 * closures and made others, which was two thirds of the instructions of
 * a game's frame, and most of what it allocated. A frame of Breakout,
 * Snake or Platformer ran 72% to 80% fewer instructions. Then the
 * machine fills the rows, all in one message (Bytes.fill_rows): a frame
 * of Wolfenstein runs 64% fewer again.
 * old: spans s (clip r (paint b p)), for every shape *)
let rec draw (b : bitmap) (r : rect) (p : paint) (s : shape) : unit =
  let r =
    { left = max r.left 0; top = max r.top 0; right = min r.right b.width;
      bottom = min r.bottom b.height }
  in
  match (s, p) with
  | Box q, Color c ->
      let left = max r.left q.left in
      let n = min r.right q.right - left in
      let top = max r.top q.top in
      let rows = min r.bottom q.bottom - top in
      if n > 0 && rows > 0 then
        Bytes.fill_rows b.pixels ((top * b.width) + left) n rows b.width
          (Char.chr c)
  | Frame q, Color _ ->
      draw b r p (Box { q with bottom = q.top + 1 });
      draw b r p (Box { q with top = q.bottom - 1 });
      draw b r p (Box { q with right = q.left + 1 });
      draw b r p (Box { q with left = q.right - 1 })
  | _ -> spans s (clip r (paint b p))
(*e: function [[Graphics.draw]] *)

(*s: function [[Graphics.copy]] *)
(* [copy src b r]: src's pixels put in b from r's top left, as many as
 * fit in r, a row at a time. *)
let copy (src : bitmap) (b : bitmap) (r : rect) : unit =
  let w = min src.width (min r.right b.width - r.left) in
  let h = min src.height (min r.bottom b.height - r.top) in
  if w > 0 then
    for y = 0 to h - 1 do
      Bytes.blit src.pixels (y * src.width) b.pixels
        (((r.top + y) * b.width) + r.left) w
    done
(*e: function [[Graphics.copy]] *)

(*s: function [[Graphics.move_row]] *)
(* The row y of r copied dy rows lower. *)
let move_row (b : bitmap) (r : rect) (dy : int) (y : int) : unit =
  let at = (y * b.width) + r.left in
  Bytes.blit b.pixels at b.pixels (at + (dy * b.width)) (r.right - r.left)
(*e: function [[Graphics.move_row]] *)

(*s: function [[Graphics.move]] *)
(* move b r dy: r's pixels copied dy rows lower, or higher when dy is
 * negative; row by row, from the side where none is lost. *)
let move (b : bitmap) (r : rect) (dy : int) : unit =
  if dy < 0 then for y = r.top to r.bottom - 1 do move_row b r dy y done
  else for k = 1 to r.bottom - r.top do move_row b r dy (r.bottom - k) done
(*e: function [[Graphics.move]] *)
(*e: micro/graphics/Graphics.ml *)
