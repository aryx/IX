(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* game: a ball that bounces in a box, the arrows turning it, on
 * TinyLibPlayground, which runs a game given as a model and functions:
 * the shapes of a model (view), the model after a key or a frame
 * (update). The playground draws the shapes, waits for a key
 * or the next frame, and ends at a q. It links TinyLibSystem,
 * TinyLibDraw and TinyLibPlayground, from /lib/ml (the Buildfile beside
 * it):
 *
 *	cd /examples; build game; ./game
 *)
module P = TinyLibPlayground

(* where the ball is, and where it goes at each frame *)
type model = { x : int; y : int; dx : int; dy : int }

let width = 320
let height = 240
let size = 16

let view m =
  [ P.Rect (P.grey 10, width, height);
    P.Move (8, 4, P.Words (P.black, "game: the arrows turn it, q quits"));
    P.Move (m.x, m.y, P.Rect (P.red, size, size)) ]

(* an arrow turns the ball that way, at the same speed; a frame is a
 * step, and a wall sends it back (the text's line is the top one) *)
let update e m =
  match e with
  | P.Key P.Left -> { x = m.x; y = m.y; dx = - (abs m.dx); dy = m.dy }
  | P.Key P.Right -> { x = m.x; y = m.y; dx = abs m.dx; dy = m.dy }
  | P.Key P.Up -> { x = m.x; y = m.y; dx = m.dx; dy = - (abs m.dy) }
  | P.Key P.Down -> { x = m.x; y = m.y; dx = m.dx; dy = abs m.dy }
  | P.Key _ | P.Mouse _ -> m
  | P.Frame ->
      let dx = if m.x + m.dx < 0 || m.x + m.dx > width - size then - m.dx else m.dx in
      let dy = if m.y + m.dy < 24 || m.y + m.dy > height - size then - m.dy else m.dy in
      { x = m.x + dx; y = m.y + dy; dx = dx; dy = dy }

let game : model P.game = {
  width = width; height = height;
  init = (fun _ -> { x = 40; y = 60; dx = 3; dy = 2 });
  view = view; update = update; sound = (fun _ _ -> []);
  music = (fun _ -> None);
}

let () = TinyLibSystem.main "game" (fun caps _ -> P.run caps game)
