(*s: micro/games/Snake.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The game: a snake that the arrows turn, one cell every two ticks
 * (a tenth of a second), longer by one each time it eats, the game over
 * when it hits a wall or itself; r starts again. A bite is a short
 * high tone of the speaker, the end a low one.
 *
 *     Snake.view env
 *
 * The food's places come from a generator of numbers that stay under
 * 30 bits (the ZX81's, x' = (75 x + 74) mod 65537), so that a game is
 * the same on micro-machine and under OCaml, and a recorded one the
 * same at each run (micro/tests/screen/apps/).
 *
 * dropped:
 * It takes the place of t-IX's tetris (TinyGameTetris), and leaves out
 * the pieces and their rotations, the next piece shown, the levels that
 * go faster, and the music.
 *)

(*****************************************************************************)
(* The game *)
(*****************************************************************************)

(*s: constants [[Snake]] *)
let cols : int = 32
let rows : int = 20
let size : int = 12  (* a cell's, in pixels *)
(*e: constants [[Snake]] *)

(*s: type [[Snake.t]] *)
type t = {
  audio : Cap.audio;
  mutable body : (int * int) list;  (* the head first *)
  mutable dir : int * int;  (* the cells the head moves by, a move *)
  mutable food : int * int;
  mutable seed : int;  (* random()'s last number *)
  mutable pause : bool;  (* whether the next tick moves nothing *)
  mutable over : bool;
  mutable score : int;
}
(*e: type [[Snake.t]] *)

(*s: function [[Snake.random]] *)
(* [random s n] is a number from 0 to n - 1. *)
let random (s : t) (n : int) : int =
  s.seed <- ((75 * s.seed) + 74) mod 65537;
  s.seed mod n
(*e: function [[Snake.random]] *)

(*s: function [[Snake.place_food]] *)
let rec place_food (s : t) : unit =
  let f = (random s cols, random s rows) in
  if List.mem f s.body then place_food s else s.food <- f
(*e: function [[Snake.place_food]] *)

(*s: function [[Snake.start]] *)
let start (s : t) : unit =
  s.body <- [ (8, 10); (7, 10); (6, 10) ];
  s.dir <- (1, 0);
  s.over <- false;
  s.score <- 0;
  place_food s
(*e: function [[Snake.start]] *)

(*s: function [[Snake.tick]] *)
(* [tick s] moves the snake by a cell, one tick in two, and says whether
 * to draw again: false when it did not move, and once the game is
 * over. *)
let tick (s : t) : bool =
  s.pause <- not s.pause;
  if s.over || s.pause then false
  else begin
    let x, y = List.hd s.body in
    let dx, dy = s.dir in
    let hx = x + dx and hy = y + dy in
    let head = (hx, hy) in
    if hx < 0 || hy < 0 || hx >= cols || hy >= rows || List.mem head s.body
    then begin
      s.over <- true;
      Speaker.tone s.audio 110 300
    end
    else if head = s.food then begin
      Speaker.tone s.audio 880 60;
      s.body <- head :: s.body;
      s.score <- s.score + 1;
      place_food s
    end
    else s.body <- head :: List.rev (List.tl (List.rev s.body));
    true
  end
(*e: function [[Snake.tick]] *)

(*s: function [[Snake.turn]] *)
(* [turn s k] turns the snake by the arrow k, and r starts again. *)
let turn (s : t) (k : char) : unit =
  let dx, dy = s.dir in
  (* The snake cannot turn back on itself. *)
  let go (nx : int) (ny : int) : unit =
    if nx <> -dx || ny <> -dy then s.dir <- (nx, ny)
  in
  match Input.arrow k with
  | Some Input.Up -> go 0 (-1)
  | Some Input.Down -> go 0 1
  | Some Input.Left -> go (-1) 0
  | Some Input.Right -> go 1 0
  | None -> if k = 'r' then start s
(*e: function [[Snake.turn]] *)

(*****************************************************************************)
(* Its pane *)
(*****************************************************************************)

(*s: constants [[Snake]] colors *)
let night : int = Graphics.rgb 32 32 64  (* the field's *)
let food : int = Graphics.rgb 255 64 64
let body : int = Graphics.rgb 96 224 96
(*e: constants [[Snake]] colors *)

(*s: function [[Snake.draw]] *)
let draw (s : t) (b : Graphics.bitmap) (font : Font.t) (r : Graphics.rect)
    : unit =
  Graphics.draw b r (Color night) (Box r);
  let left = r.left + 8 in
  let top = r.top + 28 in
  let field : Graphics.rect =
    { left = left - 1; top = top - 1; right = left + (cols * size) + 1;
      bottom = top + (rows * size) + 1 }
  in
  Graphics.draw b r (Color Graphics.white) (Frame field);
  let cell ((x, y) : int * int) (c : int) : unit =
    let x = left + (x * size) and y = top + (y * size) in
    Graphics.draw b r (Color c)
      (Box { left = x + 1; top = y + 1; right = x + size - 1;
             bottom = y + size - 1 })
  in
  cell s.food food;
  s.body |> List.iter (fun p -> cell p body);
  let says =
    "score " ^ string_of_int s.score
    ^ (if s.over then "   game over: r to play again" else "")
  in
  Graphics.draw b r (Color Graphics.white)
    (Text (font, (left, r.top + 6), says))
(*e: function [[Snake.draw]] *)

(*s: function [[Snake.update]] *)
(* The arrows to the snake, the ticks to the game. *)
let update (s : t) (e : UI.event) : bool =
  match e with
  | UI.Key k -> turn s k; true
  | UI.Tick -> tick s
  | UI.Release _ | UI.Press _ | UI.Drag _ -> false
(*e: function [[Snake.update]] *)

(*s: functions [[Snake]] element and view *)
(* The game in a page is Edit.insert "Snake.element ()" (the toplevel
 * gives it the speaker); click it, then the keys steer. *)
let element (a : Cap.audio) () : UI.element =
  let s =
    { audio = a; body = []; dir = (1, 0); food = (0, 0); seed = 1;
      pause = false; over = false; score = 0 }
  in
  start s;
  { size = (16 + (cols * size), 36 + (rows * size));
    paint = draw s; update = update s }

(* [view env] opens the game's pane. *)
let view (env : Cap.t) : unit =
  ignore (Panes.open_app "Snake" (element env.audio ()) Panes.Left)
(*e: functions [[Snake]] element and view *)
(*e: micro/games/Snake.ml *)
