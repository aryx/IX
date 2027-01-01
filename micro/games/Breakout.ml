(*s: micro/games/Breakout.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The game of bricks and a ball, as Atari's Breakout (1976) and its
 * many heirs: the ball bounces off the walls, the bricks and the
 * paddle, a brick it hits goes, and a ball that falls past the paddle
 * is lost. The arrows move the paddle while they are held, as does the
 * mouse held in the field; the space launches the ball, and r starts
 * again.
 *
 *     Breakout.view env
 *
 * The ball moves in three steps a tick, two pixels at most each, so that
 * it does not go through a brick between two ticks. Where it hits the
 * paddle says where it goes: its middle sends it up, its ends to the
 * side. Each bounce is a tone of the speaker (Speaker.tone).
 *
 * dropped:
 * t-IX has no such game. The ball's speed going up, the levels, the
 * bricks that take two hits.
 *)

(*****************************************************************************)
(* The game *)
(*****************************************************************************)

(*s: constants [[Breakout]] *)
let width : int = 384  (* the field's, in pixels *)
let height : int = 288
let bcols : int = 8  (* the bricks *)
let brows : int = 5
let bw : int = width / bcols
let bh : int = 14
let btop : int = 32  (* the first row's top *)
let ball : int = 6  (* its side *)
let pw : int = 56  (* the paddle's width *)
let py : int = height - 20  (* its top *)
(*e: constants [[Breakout]] *)

(*s: type [[Breakout.t]] *)
type t = {
  audio : Cap.audio;
  bricks : bool array;  (* row by row, true while the brick is there *)
  mutable x : int;  (* the ball's top left, in halves of a pixel *)
  mutable y : int;
  mutable dx : int;  (* its move, a step *)
  mutable dy : int;
  mutable paddle : int;  (* its middle *)
  mutable glide : int;  (* the way the arrow held moves it: -1, 0, 1 *)
  mutable releases : bool;  (* whether a key was ever let go (key()) *)
  mutable moving : bool;  (* false while the ball waits on the paddle *)
  mutable lives : int;
  mutable score : int;
}
(*e: type [[Breakout.t]] *)

(*s: functions [[Breakout]] start *)
(* The ball put back on the paddle, waiting for the space. *)
let rest (t : t) : unit =
  t.moving <- false;
  t.x <- 2 * (t.paddle - (ball / 2));
  t.y <- 2 * (py - ball)

let start (t : t) : unit =
  for i = 0 to (bcols * brows) - 1 do t.bricks.(i) <- true done;
  t.paddle <- width / 2;
  t.lives <- 3;
  t.score <- 0;
  rest t

let left (t : t) : int =
  Array.to_list t.bricks |> List.filter (fun (b : bool) -> b) |> List.length

let over (t : t) : bool = t.lives = 0 || left t = 0
(*e: functions [[Breakout]] start *)

(*s: function [[Breakout.brick]] *)
(* The brick under the point x y, if it is there: its index. *)
let brick (t : t) (x : int) (y : int) : int option =
  let c = x / bw and r = (y - btop) / bh in
  if y < btop || r >= brows || c < 0 || c >= bcols then None
  else if t.bricks.((r * bcols) + c) then Some ((r * bcols) + c)
  else None
(*e: function [[Breakout.brick]] *)

(*s: function [[Breakout.step]] *)
(* One step of the ball. *)
let step (t : t) : unit =
  let nx = t.x + t.dx and ny = t.y + t.dy in
  let cx = (nx + ball) / 2 and cy = (ny + ball) / 2 in  (* its middle *)
  if nx < 0 || nx > 2 * (width - ball) then begin
    t.dx <- - t.dx;
    Speaker.tone t.audio 220 20
  end;
  if ny < 0 then t.dy <- - t.dy;
  (match brick t cx cy with
   | Some i ->
       t.bricks.(i) <- false;
       t.dy <- - t.dy;
       t.score <- t.score + (10 * (brows - (i / bcols)));
       Speaker.tone t.audio 660 30
   | None -> ());
  (* the paddle, crossed from above *)
  if t.dy > 0 && t.y <= 2 * (py - ball) && ny >= 2 * (py - ball)
     && cx >= t.paddle - (pw / 2) && cx <= t.paddle + (pw / 2)
  then begin
    t.dy <- - t.dy;
    let d = (cx - t.paddle) / 7 in
    t.dx <-
      (if d = 0 then (if t.dx < 0 then -1 else 1) else max (-4) (min 4 d));
    Speaker.tone t.audio 440 30
  end;
  t.x <- t.x + t.dx;
  t.y <- t.y + t.dy;
  if t.y > 2 * height then begin
    t.lives <- t.lives - 1;
    Speaker.tone t.audio 110 300;
    rest t
  end
(*e: function [[Breakout.step]] *)

(*s: function [[Breakout.roll]] *)
(* Three steps of the ball, if it moves. *)
let roll (t : t) : bool =
  if t.moving && not (over t) then begin
    step t;
    if t.moving then step t;
    if t.moving then step t;
    if over t then t.moving <- false;
    true
  end
  else false
(*e: function [[Breakout.roll]] *)

(*s: function [[Breakout.move]] *)
(* The paddle's middle at x, kept in the field; the ball with it while
 * it waits. *)
let move (t : t) (x : int) : unit =
  t.paddle <- max (pw / 2) (min (width - (pw / 2)) x);
  if not t.moving && not (over t) then rest t
(*e: function [[Breakout.move]] *)

(*s: constant [[Breakout.pace]] *)
(* The pixels the paddle glides by, a tick. *)
let pace : int = 12
(*e: constant [[Breakout.pace]] *)

(*s: function [[Breakout.tick]] *)
(* A tick: the paddle, then the ball. *)
let tick (t : t) : bool =
  if t.glide <> 0 then move t (t.paddle + (t.glide * pace));
  roll t || t.glide <> 0
(*e: function [[Breakout.tick]] *)

(*s: function [[Breakout.push]] *)
(* An arrow: the paddle glides that way until the arrow is let go, its
 * first step at once, so that a short press moves it too. Under t-IX no
 * key is ever let go, and the paddle would not stop: until a first
 * Release, be it the space's, each arrow typed is a jump instead. *)
let push (t : t) (way : int) : unit =
  if not t.releases then move t (t.paddle + (way * 2 * pace))
  else if t.glide <> way then begin
    t.glide <- way;
    move t (t.paddle + (way * pace))
  end
(*e: function [[Breakout.push]] *)

(*s: function [[Breakout.release]] *)
let release (t : t) (k : char) : unit =
  t.releases <- true;
  match Input.arrow k with
  | Some Input.Left when t.glide < 0 -> t.glide <- 0
  | Some Input.Right when t.glide > 0 -> t.glide <- 0
  | _ -> ()
(*e: function [[Breakout.release]] *)

(*s: function [[Breakout.key]] *)
let key (t : t) (k : char) : unit =
  match Input.arrow k with
  | Some Input.Left -> push t (-1)
  | Some Input.Right -> push t 1
  | Some Input.Up | Some Input.Down -> ()
  | None ->
      if k = ' ' && not t.moving && not (over t) then begin
        t.moving <- true;
        t.dx <- 2;
        t.dy <- -4
      end
      else if k = 'r' then start t
(*e: function [[Breakout.key]] *)

(*****************************************************************************)
(* Its pane *)
(*****************************************************************************)

(*s: constants [[Breakout]] colors *)
let night : int = Graphics.rgb 32 32 64
let colors : int list =
  [ Graphics.red; Graphics.rgb 255 160 0; Graphics.yellow; Graphics.green;
    Graphics.cyan ]
(*e: constants [[Breakout]] colors *)

(*s: function [[Breakout.draw]] *)
let draw (t : t) (b : Graphics.bitmap) (font : Font.t) (r : Graphics.rect)
    : unit =
  Graphics.draw b r (Color night) (Box r);
  let x0 = r.left + 8 and y0 = r.top + 28 in
  let box (x : int) (y : int) (w : int) (h : int) (c : int) : unit =
    Graphics.draw b r (Color c)
      (Box { left = x0 + x; top = y0 + y; right = x0 + x + w;
             bottom = y0 + y + h })
  in
  Graphics.draw b r (Color Graphics.white)
    (Frame { left = x0 - 1; top = y0 - 1; right = x0 + width + 1;
             bottom = y0 + height + 1 });
  for i = 0 to (bcols * brows) - 1 do
    if t.bricks.(i) then
      box ((i mod bcols) * bw + 1) (btop + ((i / bcols) * bh) + 1) (bw - 2)
        (bh - 2) (List.nth colors (i / bcols))
  done;
  box (t.paddle - (pw / 2)) py pw 6 Graphics.white;
  if t.lives > 0 then box (t.x / 2) (t.y / 2) ball ball Graphics.yellow;
  let says =
    match () with
    | _ when left t = 0 -> "   all the bricks: you win! r to play again"
    | _ when t.lives = 0 -> "   game over: r to play again"
    | _ when not t.moving -> "   space: launch"
    | _ -> ""
  in
  Graphics.draw b r (Color Graphics.white)
    (Text (font, (x0, r.top + 6),
           "score " ^ string_of_int t.score ^ "  balls "
           ^ string_of_int t.lives ^ says))
(*e: function [[Breakout.draw]] *)

(*s: function [[Breakout.update]] *)
(* The arrows and the space to the game, the mouse to the paddle, the
 * ticks to the ball. *)
let update (t : t) (e : UI.event) : bool =
  match e with
  | UI.Key k -> key t k; true
  | UI.Release k -> release t k; false
  | UI.Press (r, x, _) -> move t (x - r.left - 8); true
  | UI.Drag (r, x, _) -> move t (x - r.left - 8); true
  | UI.Tick -> tick t
(*e: function [[Breakout.update]] *)

(*s: functions [[Breakout]] element and view *)
(* The game in a page is Edit.insert "Breakout.element ()"; click it,
 * then the keys play. *)
let element (a : Cap.audio) () : UI.element =
  let t =
    { audio = a; bricks = Array.make (bcols * brows) true; x = 0; y = 0;
      dx = 0; dy = 0; paddle = 0; glide = 0; releases = false; moving = false;
      lives = 3; score = 0 }
  in
  start t;
  { size = (16 + width, 36 + height); paint = draw t; update = update t }

(* [view env] opens the game's pane. *)
let view (env : Cap.t) : unit =
  ignore (Panes.open_app "Breakout" (element env.audio ()) Panes.Left)
(*e: functions [[Breakout]] element and view *)
(*e: micro/games/Breakout.ml *)
