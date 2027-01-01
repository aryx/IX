(*s: micro/games/Platformer.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The game of a runner who jumps, in a world that scrolls by as it
 * runs: the side-scrolling platform games of the 8-bit consoles, here
 * made of boxes. The runner gathers the coins, jumps over the pits and
 * the pillars, stomps on the crawlers (to touch one from the side is
 * to lose a life) and ends at the flag.
 *
 * The genre began with Jump Bug (1981) and Pitfall! (1982); its best
 * known is Nintendo's Super Mario Bros. (1985,
 * https://en.wikipedia.org/wiki/Super_Mario_Bros.). Its runner,
 * crawlers and world are u-IX's own, and the file is named for the
 * genre.
 *
 *     Platformer.view env
 *
 * The runner goes right or left while the arrow is held, and stops
 * when it is let go; up or the space jumps; r starts again. Under t-IX,
 * whose machine does not say when a key is let go, the runner goes on
 * until another arrow: down stops it.
 *
 * The world is a text, a character a tile of 16 pixels: # the ground,
 * B a block, o a coin, c a crawler where it starts, F the flag. Its
 * rows are written here in two halves, to keep the lines short.
 *
 * The runner moves in two steps a tick, its place and speed in
 * quarters of a pixel, so that a jump rises and falls smoothly with
 * ints alone: up at 10 pixels a step, then 3/4 of a pixel slower at
 * each step. A step moves it across, then up or down, and a tile it
 * would go into puts it back against that tile's side: on the ground,
 * under a block, or before a wall. The view follows the runner.
 *
 * dropped:
 * t-IX has no such game. The levels after the first, the powers, the
 * enemies but one kind, the time limit; the speed that grows as an
 * arrow is held.
 *)

(*****************************************************************************)
(* The world *)
(*****************************************************************************)

(*s: constants [[Platformer]] sizes *)
let tile : int = 16
let view_w : int = 512  (* the view's width, 32 tiles *)
let hw : int = 12  (* the runner's width and height, in pixels *)
let hh : int = 16
(*e: constants [[Platformer]] sizes *)

(*s: constant [[Platformer.west]] *)
let west : string list =
  [
    "                                                                ";
    "                                                                ";
    "                                                                ";
    "                                                                ";
    "                                                                ";
    "                               oo                               ";
    "                              BBBB                              ";
    "                                                               o";
    "                           ooo                 oco            BB";
    "                          BBBBB               BBBBB             ";
    "     ooo                         ##     ooo               ##    ";
    "               ##                ##                       ##    ";
    "               ##   c            ##  c               c    ##    ";
    "######################  ################   #####################";
    "######################  ################   #####################";
  ]
(*e: constant [[Platformer.west]] *)

(*s: constant [[Platformer.east]] *)
let east : string list =
  [
    "                                                                ";
    "                                                                ";
    "                                                                ";
    "                                                                ";
    "                                                                ";
    "                                           ooo                  ";
    "                                          BBBBB                 ";
    "oo                                                              ";
    "BBB                                                             ";
    "            BBBBB                   BBBBB          #            ";
    "      ooo            ##        ooo                ##            ";
    "                     ##                          ###            ";
    "                     ##   c                     ####  c   F     ";
    "######   ######################   ##############################";
    "######   ######################   ##############################";
  ]
(*e: constant [[Platformer.east]] *)

(*s: constants [[Platformer]] world *)
let world : string list = List.map2 (fun (a : string) b -> a ^ b) west east
let rows : int = List.length world
(*e: constants [[Platformer]] world *)

(*s: type [[Platformer.crawler]] *)
(* A crawler: its tile's top left, in pixels. *)
type crawler = { mutable cx : int; cy : int; mutable way : int;
                 mutable alive : bool }
(*e: type [[Platformer.crawler]] *)

(*s: type [[Platformer.t]] *)
type t = {
  audio : Cap.audio;
  mutable map : bytes array;  (* the rows, the coins taken out *)
  mutable crawlers : crawler list;
  mutable flag : int;  (* its column *)
  mutable x : int;  (* the runner's top left, in quarters of a pixel *)
  mutable y : int;
  mutable vy : int;
  mutable dir : int;  (* -1 left, 0 still, 1 right *)
  mutable facing : int;
  mutable ground : bool;  (* on something: it can jump *)
  mutable coins : int;
  mutable lives : int;
  mutable won : bool;
}
(*e: type [[Platformer.t]] *)

(*s: function [[Platformer.fdiv]] *)
(* a / b rounded down, for the places above the world or left of it *)
let fdiv (a : int) (b : int) : int =
  if a >= 0 then a / b else ((a + 1) / b) - 1
(*e: function [[Platformer.fdiv]] *)

(*s: function [[Platformer.cols]] *)
let cols (t : t) : int = Bytes.length t.map.(0)
(*e: function [[Platformer.cols]] *)

(*s: function [[Platformer.at]] *)
(* The tile at column c and row r: air above and under the world, a
 * wall at its two ends. *)
let at (t : t) (c : int) (r : int) : char =
  if r < 0 || r >= rows then ' '
  else if c < 0 || c >= cols t then '#'
  else Bytes.get t.map.(r) c
(*e: function [[Platformer.at]] *)

(*s: function [[Platformer.solid]] *)
let solid (ch : char) : bool = ch = '#' || ch = 'B'
(*e: function [[Platformer.solid]] *)

(*s: function [[Platformer.hits]] *)
(* Whether the box of x y w h, in pixels, meets a solid tile. *)
let hits (t : t) (x : int) (y : int) (w : int) (h : int) : bool =
  let found = ref false in
  for c = fdiv x tile to fdiv (x + w - 1) tile do
    for r = fdiv y tile to fdiv (y + h - 1) tile do
      if solid (at t c r) then found := true
    done
  done;
  !found
(*e: function [[Platformer.hits]] *)

(*s: function [[Platformer.respawn]] *)
let respawn (t : t) : unit =
  t.x <- 2 * tile * 4;
  t.y <- 12 * tile * 4;
  t.vy <- 0;
  t.dir <- 0;
  t.facing <- 1
(*e: function [[Platformer.respawn]] *)

(*s: function [[Platformer.start]] *)
(* The world as it starts: its crawlers taken out of the text. *)
let start (t : t) : unit =
  t.map <- Array.of_list (List.map Bytes.of_string world);
  t.crawlers <- [];
  for r = 0 to rows - 1 do
    for c = 0 to cols t - 1 do
      match Bytes.get t.map.(r) c with
      | 'c' ->
          Bytes.set t.map.(r) c ' ';
          t.crawlers <-
            { cx = c * tile; cy = r * tile; way = -1; alive = true }
            :: t.crawlers
      | 'F' -> t.flag <- c
      | _ -> ()
    done
  done;
  t.coins <- 0;
  t.lives <- 3;
  t.won <- false;
  respawn t
(*e: function [[Platformer.start]] *)

(*s: function [[Platformer.die]] *)
let die (t : t) : unit =
  t.lives <- t.lives - 1;
  Speaker.tone t.audio 110 400;
  respawn t
(*e: function [[Platformer.die]] *)

(*****************************************************************************)
(* A step *)
(*****************************************************************************)

(*s: function [[Platformer.move]] *)
(* Across, then up or down, each stopped by a solid tile. *)
let move (t : t) : unit =
  let vx = t.dir * 8 in
  let nx = t.x + vx in
  (if vx <> 0 && hits t (nx / 4) (fdiv t.y 4) hw hh then
     (if vx > 0 then t.x <- (((nx / 4) + hw - 1) / tile * tile - hw) * 4
      else t.x <- ((nx / 4 / tile) + 1) * tile * 4)
   else t.x <- nx);
  t.vy <- min 40 (t.vy + 3);
  let ny = t.y + t.vy in
  let top = fdiv ny 4 in
  if hits t (t.x / 4) top hw hh then begin
    if t.vy > 0 then t.y <- ((((top + hh - 1) / tile) * tile) - hh) * 4
    else t.y <- ((fdiv top tile) + 1) * tile * 4;
    t.vy <- 0
  end
  else t.y <- ny;
  (* on the ground when a pixel under its feet is solid: a fall of less
   * than a pixel reaches no tile *)
  t.ground <- hits t (t.x / 4) (fdiv t.y 4 + 1) hw hh
(*e: function [[Platformer.move]] *)

(*s: function [[Platformer.take]] *)
(* The coins the runner is on, taken. *)
let take (t : t) : unit =
  let x = t.x / 4 and y = fdiv t.y 4 in
  for c = x / tile to (x + hw - 1) / tile do
    for r = fdiv y tile to fdiv (y + hh - 1) tile do
      if at t c r = 'o' then begin
        Bytes.set t.map.(r) c ' ';
        t.coins <- t.coins + 1;
        Speaker.tone t.audio 1320 40
      end
    done
  done
(*e: function [[Platformer.take]] *)

(*s: function [[Platformer.crawl]] *)
(* A crawler goes back at a wall or before a pit; met by the runner, it
 * is stomped from above, else the runner loses a life. *)
let crawl (t : t) (k : crawler) : unit =
  let nx = k.cx + k.way in
  let ahead = (if k.way > 0 then nx + 13 else nx) / tile in
  let r = k.cy / tile in
  if solid (at t ahead r) || not (solid (at t ahead (r + 1))) then
    k.way <- - k.way
  else k.cx <- nx;
  let x = t.x / 4 and y = fdiv t.y 4 in
  if x < k.cx + 14 && x + hw > k.cx && y < k.cy + tile
     && y + hh > k.cy + 4
  then
    if t.vy > 0 && y + hh <= k.cy + 10 then begin
      k.alive <- false;
      t.vy <- -24;
      Speaker.tone t.audio 220 80
    end
    else die t
(*e: function [[Platformer.crawl]] *)

(*s: function [[Platformer.step]] *)
let step (t : t) : unit =
  move t;
  take t;
  t.crawlers |> List.iter (fun (k : crawler) -> if k.alive then crawl t k);
  if t.y / 4 > rows * tile then die t;
  if ((t.x / 4) + (hw / 2)) / tile >= t.flag then begin
    t.won <- true;
    [ 523; 659; 784; 1047 ] |> List.iter (fun (hz : int) ->
        Speaker.tone t.audio hz 120)
  end
(*e: function [[Platformer.step]] *)

(*s: function [[Platformer.playing]] *)
let playing (t : t) : bool = t.lives > 0 && not t.won
(*e: function [[Platformer.playing]] *)

(*s: function [[Platformer.tick]] *)
(* A tick: two steps. *)
let tick (t : t) : bool =
  if playing t then begin
    for _i = 1 to 2 do if playing t then step t done;
    true
  end
  else false
(*e: function [[Platformer.tick]] *)

(*s: function [[Platformer.key]] *)
let key (t : t) (k : char) : unit =
  match Input.arrow k with
  | Some Input.Right -> t.dir <- 1; t.facing <- 1
  | Some Input.Left -> t.dir <- -1; t.facing <- -1
  | Some Input.Down -> t.dir <- 0
  | Some Input.Up -> if t.ground then t.vy <- -40
  | None ->
      if k = ' ' && t.ground then t.vy <- -40
      else if k = 'r' then start t
(*e: function [[Platformer.key]] *)

(*s: function [[Platformer.release]] *)
(* The arrow of the way the runner goes let go: it stops. When the other
 * arrow was pressed meanwhile, the runner has turned and goes on. *)
let release (t : t) (k : char) : unit =
  match Input.arrow k with
  | Some Input.Right when t.dir > 0 -> t.dir <- 0
  | Some Input.Left when t.dir < 0 -> t.dir <- 0
  | _ -> ()
(*e: function [[Platformer.release]] *)

(*****************************************************************************)
(* Its pane *)
(*****************************************************************************)

(*s: constants [[Platformer]] colors *)
let sky : int = Graphics.rgb 96 160 255
let earth : int = Graphics.rgb 160 96 32
let grass : int = Graphics.rgb 32 192 32
let block : int = Graphics.rgb 224 128 64
(*e: constants [[Platformer]] colors *)

(*s: function [[Platformer.camera]] *)
(* The view's left side in the world, in pixels: the runner a little
 * left of its middle, the world's ends not passed. *)
let camera (t : t) : int =
  max 0 (min ((cols t * tile) - view_w) ((t.x / 4) - 200))
(*e: function [[Platformer.camera]] *)

(*s: function [[Platformer.draw]] *)
let draw (t : t) (b : Graphics.bitmap) (font : Font.t) (r : Graphics.rect)
    : unit =
  Graphics.draw b r (Color Graphics.dark_blue) (Box r);
  let x0 = r.left + 8 and y0 = r.top + 28 in
  let field : Graphics.rect =
    { left = x0; top = y0; right = x0 + view_w; bottom = y0 + (rows * tile) }
  in
  Graphics.draw b field (Color sky) (Box field);
  let cam = camera t in
  (* a box of the world, in pixels, put in the view *)
  let box (x : int) (y : int) (w : int) (h : int) (c : int) : unit =
    Graphics.draw b field (Color c)
      (Box { left = x0 + x - cam; top = y0 + y; right = x0 + x - cam + w;
             bottom = y0 + y + h })
  in
  for c = cam / tile to (cam + view_w) / tile do
    for row = 0 to rows - 1 do
      let x = c * tile and y = row * tile in
      match at t c row with
      | '#' ->
          box x y tile tile earth;
          if not (solid (at t c (row - 1))) then box x y tile 4 grass
      | 'B' ->
          box x y tile tile Graphics.dark_red;
          box (x + 1) (y + 1) (tile - 2) (tile - 2) block
      | 'o' -> box (x + 5) (y + 3) 6 10 Graphics.yellow
      | 'F' ->
          box (x + 7) (y - (8 * tile)) 2 (9 * tile) Graphics.white;
          let px = x0 + x + 7 - cam and py = y0 + y - (8 * tile) in
          Graphics.draw b field (Color Graphics.green)
            (Polygon [ (px, py); (px, py + 12); (px - 16, py + 6) ])
      | _ -> ()
    done
  done;
  t.crawlers |> List.iter (fun (k : crawler) ->
      if k.alive then begin
        box k.cx (k.cy + 4) 14 12 Graphics.dark_red;
        box (k.cx + 3) (k.cy + 7) 2 2 Graphics.white;
        box (k.cx + 9) (k.cy + 7) 2 2 Graphics.white
      end);
  let x = t.x / 4 and y = fdiv t.y 4 in
  box x (y + 6) hw (hh - 6) Graphics.blue;
  box (x + 2) y 8 7 (Graphics.rgb 255 200 160);
  box (if t.facing > 0 then x + 7 else x + 3) (y + 2) 2 2 Graphics.black;
  let says =
    match () with
    | _ when t.won -> "   the flag! r to play again"
    | _ when t.lives = 0 -> "   game over: r to play again"
    | _ when t.dir = 0 && t.x = 2 * tile * 4 ->
        "   arrows: run, up: jump"
    | _ -> ""
  in
  Graphics.draw b r (Color Graphics.white)
    (Text (font, (x0, r.top + 6),
           "coins " ^ string_of_int t.coins ^ "  lives "
           ^ string_of_int t.lives ^ says))
(*e: function [[Platformer.draw]] *)

(*s: function [[Platformer.update]] *)
(* The keys to the runner, the ticks to the world. *)
let update (t : t) (e : UI.event) : bool =
  match e with
  | UI.Key k -> key t k; true
  | UI.Release k -> release t k; false
  | UI.Tick -> tick t
  | UI.Press _ | UI.Drag _ -> false
(*e: function [[Platformer.update]] *)

(*s: functions [[Platformer]] element and view *)
(* The game in a page is Edit.insert "Platformer.element ()"; click it, then
 * the keys play. *)
let element (a : Cap.audio) () : UI.element =
  let t =
    { audio = a; map = Array.make 0 (Bytes.make 0 ' '); crawlers = [];
      flag = 0; x = 0; y = 0;
      vy = 0; dir = 0; facing = 1; ground = false; coins = 0; lives = 3;
      won = false }
  in
  start t;
  { size = (16 + view_w, 36 + (rows * tile)); paint = draw t;
    update = update t }

(* [view env] opens the game's pane. *)
let view (env : Cap.t) : unit =
  ignore (Panes.open_app "Platformer" (element env.audio ()) Panes.Left)
(*e: functions [[Platformer]] element and view *)
(*e: micro/games/Platformer.ml *)
