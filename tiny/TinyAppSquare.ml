(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* TinyLibPlayground.ml's first game, a page: a square the arrows move, 8
 * pixels a key, or the mouse drags, on a field it does not leave; it
 * blinks twice a second, and the seconds are counted.
 * TinyLibPlayground_test.sh draws a model of it on the host; TinyKernel's check plays it in a window
 * (play.events), where it is the program square (user/square.ml). *)

module P = TinyLibPlayground

(* where the square is, the frames so far *)
type model = { x : int; y : int; frames : int }

let grey = 0xaa
let white = 255
let black = 0
let blue = 0x36
let yellow = 0xfc

let view m =
  [ P.Rect (grey, 320, 240); P.Rect (blue, 320, 20);
    P.Move (8, 2, P.Words (white, "square: the arrows move it, q quits"));
    P.Move (8, 216, P.Words (black, string_of_int (m.frames / 30) ^ " s"));
    P.Move (m.x, m.y,
          P.Group [ P.Rect (black, 16, 16);
                  P.Move (2, 2, P.Rect ((if m.frames / 15 mod 2 = 0 then yellow
                                     else white), 12, 12)) ]) ]

(* (a new model at each frame; its shapes are others twice a second, when
 * it blinks, and the playground draws then). The left button down puts
 * the square's middle under the mouse, and holding it drags the square. *)
let update (e : P.event) m =
  let at x y =
    { x = max 0 (min 304 x); y = max 24 (min 196 y); frames = m.frames } in
  match e with
  | P.Key P.Up -> at m.x (m.y - 8)
  | P.Key P.Down -> at m.x (m.y + 8)
  | P.Key P.Left -> at (m.x - 8) m.y
  | P.Key P.Right -> at (m.x + 8) m.y
  | P.Key _ -> m
  | P.Frame -> { x = m.x; y = m.y; frames = m.frames + 1 }
  | P.Mouse (x, y, buttons) ->
      if buttons land 1 <> 0 then at (x - 8) (y - 8) else m

let game : model P.game = {
  width = 320; height = 240; init = (fun _ -> { x = 152; y = 112; frames = 0 });
  view = view; update = update; sound = (fun _ _ -> []);
  music = (fun _ -> None);
}
