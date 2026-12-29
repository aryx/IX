(*s: micro/demos/Mandelbrot.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The Mandelbrot set (Benoit Mandelbrot, 1980,
 * https://en.wikipedia.org/wiki/Mandelbrot_set): the points c of the
 * plane from which z = z * z + c, starting at 0, never goes far. They
 * are black; the colour of another is how many turns it took to leave.
 *
 *     Mandelbrot.view
 *
 * A click looks twice closer there, z twice farther, and r starts again.
 *
 * The picture comes as squares of 16 pixels, then of 8, 4, 2 and 1, a
 * part at each tick: it is there at once, and gets sharper, and the
 * rest of the system goes on meanwhile.
 *)

(*****************************************************************************)
(* The set *)
(*****************************************************************************)

(*s: constants [[Mandelbrot]] fixed point *)
(* u-ML has no floats: a number is an int that counts 8192ths. It is the
 * most that 30 bits allow: z is kept within 2 on each axis, and the
 * square of 2, 16384 * 16384, is 2 to the 28. *)
let bits : int = 13
let one : int = 1 lsl bits

let turns : int = 64  (* who stays for so many is said to be in the set *)
(*e: constants [[Mandelbrot]] fixed point *)

(*s: function [[Mandelbrot.escape]] *)
(* [escape cx cy x y n]: the turns that z = x + iy makes in all before it
 * is farther than 2, n of them being done. *)
let rec escape (cx : int) (cy : int) (x : int) (y : int) (n : int) : int =
  if n = turns || abs x > 2 * one || abs y > 2 * one then n
  else begin
    let x2 = (x * x) asr bits and y2 = (y * y) asr bits in
    if x2 + y2 > 4 * one then n
    else
      escape cx cy (x2 - y2 + cx) ((((x * y) asr bits) * 2) + cy) (n + 1)
  end
(*e: function [[Mandelbrot.escape]] *)

(*s: constant [[Mandelbrot.colors]] *)
(* The colours go around three times faster in blue than in red. *)
let colors : int array =
  let wave (n : int) : int = 255 - (abs ((n mod 32) - 16) * 15) in
  Array.init (turns + 1) (fun (n : int) ->
      if n = turns then Graphics.black
      else Graphics.rgb (wave n) (wave (n * 2)) (wave (n * 3)))
(*e: constant [[Mandelbrot.colors]] *)

(*****************************************************************************)
(* The picture *)
(*****************************************************************************)

(*s: constants [[Mandelbrot]] view *)
let width : int = 512
let height : int = 336
let far : int = 48  (* the first view's step *)
(*e: constants [[Mandelbrot]] view *)

(*s: type [[Mandelbrot.t]] *)
type t = {
  picture : Graphics.bitmap;
  mutable x : int;  (* the point in the middle, in 8192ths *)
  mutable y : int;
  mutable step : int;  (* from a pixel to the next; 1 is the closest *)
  (*s: [[Mandelbrot.t]] fields, progress *)
  mutable square : int;  (* the squares being drawn, 0 when all is done *)
  mutable at : int;  (* the next one of them, by rows *)
  (*e: [[Mandelbrot.t]] fields, progress *)
}
(*e: type [[Mandelbrot.t]] *)

(*s: function [[Mandelbrot.restart]] *)
let restart (t : t) (x : int) (y : int) (step : int) : unit =
  (*s: [[Mandelbrot.restart()]] progress *)
  t.square <- 16;
  t.at <- 0;
  (*e: [[Mandelbrot.restart()]] progress *)
  t.x <- x;
  t.y <- y;
  t.step <- step
(*e: function [[Mandelbrot.restart]] *)

(*s: function [[Mandelbrot.work]] *)
(* The squares drawn until the turns made are enough for a tick. A square
 * whose corner is that of a larger one has its colour already. *)
let work (t : t) : unit =
  let made = ref 0 in
  while !made < 50000 && t.square > 0 do
    let across = width / t.square in
    let col = t.at mod across and row = t.at / across in
    let px = col * t.square and py = row * t.square in
    if t.square = 16 || col land 1 = 1 || row land 1 = 1 then begin
      let n =
        escape
          (t.x + ((px - (width / 2)) * t.step))
          (t.y + ((py - (height / 2)) * t.step))
          0 0 0
      in
      made := !made + n + 4;
      if t.square = 1 then
        Bytes.set t.picture.pixels ((py * width) + px) (Char.chr colors.(n))
      else
        Graphics.draw t.picture (Graphics.whole t.picture) (Color colors.(n))
          (Box { left = px; top = py; right = px + t.square;
                 bottom = py + t.square })
    end;
    t.at <- t.at + 1;
    if t.at = across * (height / t.square) then begin
      t.at <- 0;
      t.square <- t.square / 2
    end
  done
(*e: function [[Mandelbrot.work]] *)

(*****************************************************************************)
(* Its pane *)
(*****************************************************************************)

(*s: function [[Mandelbrot.update]] *)
let update (t : t) (e : UI.event) : bool =
  match e with
  | UI.Press (r, x, y) ->
      if x < r.left + width && y < r.top + height then
        restart t
          (t.x + ((x - r.left - (width / 2)) * t.step))
          (t.y + ((y - r.top - (height / 2)) * t.step))
          (max 1 (t.step / 2));
      false
  | UI.Key 'z' -> restart t t.x t.y (min far (t.step * 2)); false
  | UI.Key 'r' -> restart t (- one / 2) 0 far; false
  | UI.Tick ->
      let busy = t.square > 0 in
      if busy then work t;
      busy
  | UI.Key _ | UI.Release _ | UI.Drag _ -> false
(*e: function [[Mandelbrot.update]] *)

(*s: function [[Mandelbrot.draw]] *)
let draw (t : t) (b : Graphics.bitmap) (_ : Font.t) (r : Graphics.rect)
    : unit =
  Graphics.draw b r (Color Graphics.black) (Box r);
  Graphics.copy t.picture b r
(*e: function [[Mandelbrot.draw]] *)

(*s: functions [[Mandelbrot]] element and view *)
(* The picture in a page is Edit.insert "Mandelbrot.element ()". *)
let element () : UI.element =
  let t =
    { picture = Graphics.create width height; x = 0; y = 0; step = 0;
      square = 0; at = 0 }
  in
  restart t (- one / 2) 0 far;
  { size = (width, height); paint = draw t; update = update t }

(* [view env] opens its pane. *)
let view (_ : Cap.t) : unit =
  ignore (Panes.open_app "Mandelbrot" (element ()) Panes.Left)
(*e: functions [[Mandelbrot]] element and view *)
(*e: micro/demos/Mandelbrot.ml *)
