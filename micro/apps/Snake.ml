(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The game: a snake that the arrows turn, one cell a tick (a tenth of
 * a second, System's), longer by one each time it eats, the game over
 * when it hits a wall or itself; r starts again.
 *
 *     Snake.view env
 *
 * The food's places come from a generator of numbers that stay under
 * 30 bits (the ZX81's, x' = (75 x + 74) mod 65537), so that a game is
 * the same on micro-machine and under OCaml, and a recorded one the
 * same at each run (micro/tests/screen/apps/).
 *
 * dropped:
 * It takes the place of t-IX's tetris (TinyAppTetris), and leaves out
 * the pieces and their rotations, the next piece shown, the levels that
 * go faster, and the sounds and the music: u-IX's machine has no sound
 * device.
 *)

let cols : int = 32
let rows : int = 20
let size : int = 12  (* a cell's, in pixels *)

type t = {
  mutable body : (int * int) list;  (* the head first *)
  mutable dir : int * int;
  mutable food : int * int;
  mutable seed : int;
  mutable over : bool;
  mutable score : int;
}

let random (s : t) (n : int) : int =
  s.seed <- ((75 * s.seed) + 74) mod 65537;
  s.seed mod n

let rec place_food (s : t) : unit =
  let f = (random s cols, random s rows) in
  if List.mem f s.body then place_food s else s.food <- f

let start (s : t) : unit =
  s.body <- [ (8, 10); (7, 10); (6, 10) ];
  s.dir <- (1, 0);
  s.over <- false;
  s.score <- 0;
  place_food s

let create () : t =
  let s =
    { body = []; dir = (1, 0); food = (0, 0); seed = 1; over = false;
      score = 0 }
  in
  start s;
  s

let score (s : t) : int = s.score

let rec all_but_last (l : (int * int) list) : (int * int) list =
  match l with [] | [ _ ] -> [] | x :: rest -> x :: all_but_last rest

(* tick s: a cell moved; false when the game is over. *)
let tick (s : t) : bool =
  if s.over then false
  else begin
    let x, y = List.hd s.body in
    let dx, dy = s.dir in
    let head = (x + dx, y + dy) in
    let hx, hy = head in
    if hx < 0 || hy < 0 || hx >= cols || hy >= rows || List.mem head s.body
    then s.over <- true
    else if head = s.food then begin
      s.body <- head :: s.body;
      s.score <- s.score + 1;
      place_food s
    end
    else s.body <- head :: all_but_last s.body;
    true
  end

(* turn s k: the arrows, 128 to 131 (up, down, left, right, as
 * tiny-machine-window types them), and r. *)
let turn (s : t) (k : char) : unit =
  let dx, dy = s.dir in
  let go (d : int * int) : unit =
    let nx, ny = d in
    (* not back on itself *)
    if nx <> -dx || ny <> -dy then s.dir <- d
  in
  match Char.code k with
  | 128 -> go (0, -1)
  | 129 -> go (0, 1)
  | 130 -> go (-1, 0)
  | 131 -> go (1, 0)
  | _ -> if k = 'r' then start s

(*****************************************************************************)
(* Its viewer *)
(*****************************************************************************)

let draw (s : t) (b : Graphics.bitmap) (font : Font.t) (r : Graphics.rect)
    : unit =
  Graphics.draw b r (Color (Graphics.rgb 32 32 64)) (Box r);
  let left = r.left + 8 in
  let top = r.top + 28 in
  let field : Graphics.rect =
    { left = left - 1; top = top - 1; right = left + (cols * size) + 1;
      bottom = top + (rows * size) + 1 }
  in
  Graphics.draw b r (Color Graphics.white) (Frame field);
  let cell (p : int * int) (c : int) : unit =
    let x, y = p in
    let x = left + (x * size) in
    let y = top + (y * size) in
    Graphics.draw b r (Color c)
      (Box { left = x + 1; top = y + 1; right = x + size - 1;
             bottom = y + size - 1 })
  in
  cell s.food (Graphics.rgb 255 64 64);
  List.iter (fun p -> cell p (Graphics.rgb 96 224 96)) s.body;
  let says =
    "score " ^ string_of_int s.score
    ^ (if s.over then "   game over: r to play again" else "")
  in
  Graphics.draw b r (Color Graphics.white) (Text (font, left, r.top + 6, says))

(* The game in a page: Edit.insert "Snake.element ()"; click it, then
 * the keys steer. *)
let element () : Texts.element =
  let s = create () in
  { size = (16 + (cols * size), 36 + (rows * size));
    paint = draw s; press = (fun _ _ _ -> ()); on_key = turn s;
    on_tick = (fun () -> tick s) }

(* view env: the game's viewer. *)
let view (_ : Cap.t) : unit =
  let s = create () in
  ignore
    (Viewers.open_app "Snake"
       { draw = draw s; click = (fun _ _ _ -> ()); key = turn s;
         tick = (fun () -> tick s) } 0)
