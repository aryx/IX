(*s: micro/examples/Ball.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The third example: a ball that bounces, and that the space stops.
 * After Counter, it moves by itself, a little at each tick (20 a
 * second), as the games do: there is no loop and no thread here.
 *
 *     Ball.view
 *)

(*s: constants [[Ball]] *)
let width : int = 400
let height : int = 140
let side : int = 16  (* the ball's: u-IX has no circle *)
(*e: constants [[Ball]] *)

(*s: type [[Ball.t]] *)
type t = {
  mutable x : int;
  mutable y : int;
  mutable dx : int;  (* the pixels it moves by at each tick *)
  mutable dy : int;
  mutable stopped : bool;
}
(*e: type [[Ball.t]] *)

(*s: function [[Ball.move]] *)
(* A side of the box is touched when the next step would cross it. *)
let move (t : t) : unit =
  if t.x + t.dx < 0 || t.x + t.dx > width - side then t.dx <- - t.dx;
  if t.y + t.dy < 0 || t.y + t.dy > height - side then t.dy <- - t.dy;
  t.x <- t.x + t.dx;
  t.y <- t.y + t.dy
(*e: function [[Ball.move]] *)

(*s: function [[Ball.draw]] *)
let draw (t : t) (b : Graphics.bitmap) (_ : Font.t) (r : Graphics.rect)
    : unit =
  let box (x : int) (y : int) (w : int) (h : int) : Graphics.shape =
    Box { left = r.left + x; top = r.top + y; right = r.left + x + w;
          bottom = r.top + y + h }
  in
  Graphics.draw b r (Color Graphics.black) (box 0 0 width height);
  Graphics.draw b r (Color Graphics.yellow) (box t.x t.y side side)
(*e: function [[Ball.draw]] *)

(*s: function [[Ball.update]] *)
let update (t : t) (e : UI.event) : bool =
  match e with
  | UI.Tick when not t.stopped -> move t; true
  | UI.Key ' ' -> t.stopped <- not t.stopped; false
  | _ -> false
(*e: function [[Ball.update]] *)

(*s: functions [[Ball]] element and view *)
let element () : UI.element =
  let t = { x = 40; y = 60; dx = 7; dy = 5; stopped = false } in
  { size = (width, height); paint = draw t; update = update t }

let view (_ : Cap.t) : unit =
  ignore (Panes.open_app "Ball" (element ()) Panes.Left)
(*e: functions [[Ball]] element and view *)
(*e: micro/examples/Ball.ml *)
