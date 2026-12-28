(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * A walk through a maze seen from inside, looking for its treasures, as
 * in id Software's Wolfenstein 3D (1992,
 * https://en.wikipedia.org/wiki/Wolfenstein_3D). It is m-IX's
 * games/fps/TinyWolfenstein.ml, with whole numbers only.
 *
 *     Wolfenstein.view env
 *
 * Left and right turn, up and down walk, m shows the map, t takes the
 * pictures off the walls or puts them back, and r starts again. An
 * arrow counts for as long as it is held. Under t-IX, whose machine does
 * not say when a key is let go, each arrow typed is one step.
 *
 * Nothing here is in three dimensions. The world is a grid seen from
 * above, its walls all have the same height, and the eye is always
 * halfway up them. So what a column of the screen shows depends on one
 * number: how far the first wall is, along the ray that leaves the eye
 * through that column. The wall is drawn there as one box, whose height
 * is a constant divided by that distance:
 *
 *      the map, from above               the screen
 *       #########                      |   |||   |
 *       #   \|/ #   one ray for each   |  |||||  |   a near wall is tall
 *       #    @  #   screen column      | ||||||| |   a far wall is short
 *
 * u-ML has no floats, so a length is an int that counts 1024ths of a
 * cell, and so is a sine. The PCs of 1992 had no fast floats either,
 * and Wolfenstein 3D also computed in fixed point.
 *
 * dropped:
 * t-IX has no such game. Against the original: the doors, the guards and
 * the guns.
 *)

(*****************************************************************************)
(* The map *)
(*****************************************************************************)

(* The walls are # R G B, one letter for each colour; $ is a treasure
 * and @ is where the walk starts. The walls all around matter: they
 * are what stops every ray. *)
let map : string array =
  [
    "################";
    "#......#.......#";
    "#.$....#...$...#";
    "#......R.......#";
    "#..GG.....BB...#";
    "#..G......B....#";
    "#......@.......#";
    "#.....RRR......#";
    "#..$...........#";
    "###.####.#######";
    "#......#.......#";
    "#.$....#...$...#";
    "#......#.......#";
    "#..........B...#";
    "#......$.......#";
    "################";
  ] |> Array.of_list

let solid (c : char) : bool = c = '#' || c = 'R' || c = 'G' || c = 'B'

(* The cells of the map that have the letter c, as (column, row). *)
let find (c : char) : (int * int) list =
  let cells = ref [] in
  for row = 0 to Array.length map - 1 do
    for col = 0 to String.length map.(row) - 1 do
      if map.(row).[col] = c then cells := (col, row) :: !cells
    done
  done;
  !cells

(*****************************************************************************)
(* Fixed point *)
(*****************************************************************************)

let one : int = 1024  (* the side of a cell, and the sine of 90 degrees *)
let turn : int = 512  (* the angles of a full turn *)

(* Bhaskara's formula, from India in the 7th century: with p = a(180 - a),
 * the sine of a degrees is 4p / (40500 - p), wrong by 0.002 at most. It
 * is written here for a half turn of 256, and it needs no table. *)
let sin (angle : int) : int =
  let a = angle land (turn - 1) in
  let half = turn / 2 in
  let b = a land (half - 1) in
  let p = b * (half - b) in
  let s = 4 * p * one / ((5 * half * half / 4) - p) in
  if a < half then s else - s

let cos (angle : int) : int = sin (angle + (turn / 4))

(*****************************************************************************)
(* The game *)
(*****************************************************************************)

type t = {
  audio : Cap.audio;
  clock : Cap.clock;
  mutable x : int;  (* the eye, from the map's top left *)
  mutable y : int;  (* (it grows downwards, as the rows do) *)
  mutable angle : int;  (* 0 looks right, a quarter of a turn down *)
  mutable treasures : (int * int) list;  (* the middles of those left *)
  mutable found : int;
  mutable turning : int;  (* what the arrows held do: -1, 0 or 1 *)
  mutable walking : int;
  mutable releases : bool;  (* whether a key was ever let go (key()) *)
  mutable shows_map : bool;
  mutable textured : bool;  (* the walls have pictures, or one colour *)
  mutable ticked : int;  (* when the last tick came, by Clock.millis *)
  mutable frames : int;  (* those drawn since fps was computed *)
  mutable elapsed : int;  (* the milliseconds that they took *)
  mutable fps : int;  (* 0 until a second of frames *)
}

let start (t : t) : unit =
  let middle ((col, row) : int * int) : int * int =
    ((col * one) + (one / 2), (row * one) + (one / 2))
  in
  let (x, y) = middle (List.hd (find '@')) in
  t.x <- x;
  t.y <- y;
  t.angle <- 3 * turn / 4;
  t.treasures <- List.map middle (find '$');
  t.found <- 0

(* The eye moves by dx, then by dy, each only if there is no wall there:
 * so who walks into a wall at an angle slides along it. The eye stays
 * a fifth of a cell away from a wall, which would else fill the
 * screen. *)
let walk (t : t) (dx : int) (dy : int) : unit =
  let free (x : int) (y : int) : bool =
    not (solid map.(y / one).[x / one])
  in
  let margin (d : int) : int = if d > 0 then one / 5 else - (one / 5) in
  if free (t.x + dx + margin dx) t.y then t.x <- t.x + dx;
  if free t.x (t.y + dy + margin dy) then t.y <- t.y + dy

(* The treasures less than half a cell away are taken. *)
let take (t : t) : unit =
  let far ((x, y) : int * int) : bool =
    let dx = x - t.x and dy = y - t.y in
    (dx * dx) + (dy * dy) > one * one / 4
  in
  let left = List.filter far t.treasures in
  let taken = List.length t.treasures - List.length left in
  if taken > 0 then begin
    t.treasures <- left;
    t.found <- t.found + taken;
    (if left = [] then [ 523; 659; 784; 1047 ] else [ 880; 1320 ])
    |> List.iter (fun (hz : int) -> Speaker.tone t.audio hz 80)
  end

(* A twentieth of a second of turning and walking, each -1, 0 or 1. *)
let step (t : t) (turning : int) (walking : int) : unit =
  t.angle <- (t.angle + (turning * 8)) land (turn - 1);
  if walking <> 0 then begin
    let speed = walking * one / 8 in
    walk t (cos t.angle * speed / one) (sin t.angle * speed / one);
    take t
  end

(* The frames per second, computed again after each second of them. Only
 * the ticks that move the eye count, since the others draw nothing. It
 * is 20 at most, the ticks' own rate (Desktop.period), and less when
 * the machine is too slow to draw a frame between two ticks. *)
let measure (t : t) (moves : bool) : unit =
  let now = Clock.millis t.clock in
  if moves then begin
    t.frames <- t.frames + 1;
    t.elapsed <- t.elapsed + now - t.ticked;
    if t.elapsed >= 1000 then begin
      t.fps <- ((t.frames * 1000) + (t.elapsed / 2)) / t.elapsed;
      t.frames <- 0;
      t.elapsed <- 0
    end
  end;
  t.ticked <- now

(*****************************************************************************)
(* Casting the rays *)
(*****************************************************************************)

let width : int = 512  (* the view's, in pixels *)
let height : int = 288
let column : int = 4  (* the pixels that one ray draws, across *)
let columns : int = width / column
(* Half of what the eye sees across, one cell ahead: 0.66 of a cell,
 * which makes a view of 66 degrees. *)
let plane : int = 676
(* The pixels that a cell takes on the screen, one cell ahead. *)
let scale : int = width * one / (2 * plane)

(* The wall that a ray met. Its distance is not the ray's length but
 * what is measured straight ahead of the eye: else a wall that the eye
 * faces would be farther at the two ends of the screen than at its
 * middle, and would look round. *)
type hit = {
  distance : int;
  wall : char;
  side : bool;  (* met on its left or right side, not on the others *)
  at : int;  (* where along that side, from 0 to one *)
}

(* How far to go along a ray to move by n on one axis, when the ray
 * moves by d there for each cell that it goes ahead. A ray that does
 * not move on that axis never gets there: any length more than the
 * map's stands for it. *)
let along (n : int) (d : int) : int =
  if d = 0 then 0x1000000 else n * one / abs d

(* The first wall from x y in the direction dx dy. The ray goes from one
 * line of the grid to the next, always to the nearer of the next
 * vertical line, at next_x along the ray, and the next horizontal one,
 * at next_y:
 *
 *     +-----+-----+-----+
 *     |     |     |#####|    three lines are crossed here, so three
 *     |     |  __-+#####|    cells are looked at
 *     +-----+-- --+-----+
 *     | @_--|     |     |
 *     +-----+-----+-----+
 *)
let cast (x : int) (y : int) (dx : int) (dy : int) : hit =
  let step_x = if dx < 0 then -1 else 1 in
  let step_y = if dy < 0 then -1 else 1 in
  let every_x = along one dx and every_y = along one dy in
  (* from the eye to the first line, on one axis *)
  let first (at : int) (d : int) : int =
    let inside = at land (one - 1) in
    along (if d < 0 then inside else one - inside) d
  in
  let rec go (col : int) (row : int) (next_x : int) (next_y : int) : hit =
    let side = next_x < next_y in
    let col = if side then col + step_x else col in
    let row = if side then row else row + step_y in
    let wall = map.(row).[col] in
    if solid wall then
      let far = max 1 (min next_x next_y) in
      let met = if side then y + (dy * far / one) else x + (dx * far / one) in
      { distance = far; wall = wall; side = side; at = met land (one - 1) }
    else if side then go col row (next_x + every_x) next_y
    else go col row next_x (next_y + every_y)
  in
  go (x / one) (y / one) (first x dx) (first y dy)

(* The direction of the ray through the screen's column i: one cell
 * ahead, then to the left or to the right by a part of plane, from all
 * of it at the first column to none at the middle. *)
let ray (t : t) (i : int) : int * int =
  let dx = cos t.angle and dy = sin t.angle in
  let across = ((2 * i) + 1 - columns) * plane / columns in
  (dx - (dy * across / one), dy + (dx * across / one))

(*****************************************************************************)
(* Its pane *)
(*****************************************************************************)

(* The red, green and blue of a wall. The sides are darker, so that the
 * corners are seen. *)
let paint (h : hit) : int * int * int =
  let (r, g, b) =
    match h.wall with
    | 'R' -> (224, 64, 64)
    | 'G' -> (32, 192, 64)
    | 'B' -> (64, 96, 255)
    | _ -> (192, 192, 128)
  in
  if h.side then (r * 2 / 3, g * 2 / 3, b * 2 / 3) else (r, g, b)

let color (h : hit) : int =
  let (r, g, b) = paint h in
  Graphics.rgb r g b

let ceiling : int = Graphics.rgb 64 64 64
let ground : int = Graphics.rgb 96 96 64
let gold : int = Graphics.rgb 255 192 0

(* The picture of a treasure, 8 by 8. *)
let cup : string array =
  [
    "########";
    "#.yyyy.#";
    "#.yyyy.#";
    ".#yyyy#.";
    "...yy...";
    "...##...";
    "..####..";
    ".######.";
  ] |> Array.of_list

(* Draws a box of the view: its x, y, width, height and colour. *)
type box = int -> int -> int -> int -> int -> unit

(* The columns from first to last, all of one colour c, whose walls go up
 * and down from the middle of the view by the lengths of halves; the
 * part up to drawn is there already. What all these columns have is
 * drawn as two wide boxes, one above the middle and one below, then
 * the same is done on each side of the lowest column:
 *
 *            ____
 *        ___|    |      two columns on the left of the lowest, and
 *     __|   |    |__    one on its right, are higher than it
 *     __|___|____|__|_  <- drawn
 *)
let rec draw_face (box : box) (halves : int array) (c : int) (first : int)
    (last : int) (drawn : int) : unit =
  if first <= last then begin
    let lowest = ref first in
    for i = first + 1 to last do
      if halves.(i) < halves.(!lowest) then lowest := i
    done;
    let half = halves.(!lowest) in
    if half > drawn then begin
      let x = first * column and w = (last + 1 - first) * column in
      box x ((height / 2) - half) w (half - drawn) c;
      box x ((height / 2) + drawn) w (half - drawn) c
    end;
    draw_face box halves c first (!lowest - 1) half;
    draw_face box halves c (!lowest + 1) last half
  end

(* The ceiling and the ground, then the walls.
 *
 * opti: the columns of one colour that touch are drawn together
 * (draw_face), since a box costs by its rows much more than by its
 * width (Stdlib.fill_bytes_).
 * A frame of a turn runs 73% fewer instructions.
 * old: a box for each column *)
let draw_walls (box : box) (hits : hit array) : unit =
  box 0 0 width (height / 2) ceiling;
  box 0 (height / 2) width (height / 2) ground;
  let halves =
    Array.init columns (fun (i : int) ->
        min (height / 2) (scale * one / 2 / hits.(i).distance))
  in
  let first = ref 0 in
  for i = 0 to columns - 1 do
    let c = color hits.(i) in
    if i = columns - 1 || color hits.(i + 1) <> c then begin
      draw_face box halves c !first i 0;
      first := i + 1
    end
  done

(* The pictures on the walls, 16 by 16 for the side of a cell. A digit is
 * the light of a point, in quarters of the wall's own colour: so one
 * picture serves for walls of several colours. *)
let bricks : string array =
  [
    "4444444244444442";
    "4333333243333332";
    "4333333243333332";
    "2222222222222222";
    "4442444444424444";
    "3332433333324333";
    "3332433333324333";
    "2222222222222222";
    "4444444244444442";
    "4333333243333332";
    "4333333243333332";
    "2222222222222222";
    "4442444444424444";
    "3332433333324333";
    "3332433333324333";
    "2222222222222222";
  ] |> Array.of_list

let stones : string array =
  [
    "4444444444244444";
    "4333333333243333";
    "4333333433243333";
    "4334333333243343";
    "4333333333243333";
    "4333333333243333";
    "3333333333233333";
    "2222222222222222";
    "4444244444444444";
    "3333243333333333";
    "3333243334333333";
    "3433243333333433";
    "3333243333333333";
    "3333243333333333";
    "3333233333333333";
    "2222222222222222";
  ] |> Array.of_list

let texture (wall : char) : string array =
  if wall = 'R' || wall = 'G' then bricks else stones

let lit (h : hit) (light : char) : int =
  let n = Char.code light - Char.code '0' in
  let (r, g, b) = paint h in
  Graphics.rgb (r * n / 4) (g * n / 4) (b * n / 4)

(* The walls again, with their pictures: a column of the screen shows the
 * column of the picture where its ray hit, as high as the wall. The
 * points of one light that touch are one box. *)
let draw_textured (box : box) (hits : hit array) : unit =
  box 0 0 width (height / 2) ceiling;
  box 0 (height / 2) width (height / 2) ground;
  for i = 0 to columns - 1 do
    let hit = hits.(i) in
    let h = scale * one / hit.distance in
    let top = (height - h) / 2 in
    let picture = texture hit.wall and at = hit.at * 16 / one in
    let from = ref 0 in
    for row = 0 to 15 do
      let light = picture.(row).[at] in
      if row = 15 || picture.(row + 1).[at] <> light then begin
        let y = top + (h * !from / 16) in
        box (i * column) y column (top + (h * (row + 1) / 16) - y)
          (lit hit light);
        from := row + 1
      end
    done
  done

(* The treasure at x y, as a flat picture that always faces the eye, half
 * as high as a wall and standing on the ground. It is drawn a column at
 * a time, and only where no wall is nearer. *)
let draw_treasure (t : t) (box : box) (hits : hit array)
    ((x, y) : int * int) : unit =
  let dx = cos t.angle and dy = sin t.angle in
  let ahead = (((x - t.x) * dx) + ((y - t.y) * dy)) / one in
  let across = (((y - t.y) * dx) - ((x - t.x) * dy)) / one in
  if ahead > one / 8 then begin
    let size = scale * one / ahead / 2 in
    let left = (width / 2) + (across * scale / ahead) - (size / 2) in
    let last = min (columns - 1) ((left + size - 1) / column) in
    for i = max 0 (left / column) to last do
      if ahead < hits.(i).distance then begin
        (* the picture's column that the middle of this one shows *)
        let at = ((i * column) + (column / 2) - left) * 8 / size in
        let at = max 0 (min 7 at) in
        for row = 0 to 7 do
          let top = (height / 2) + (size * row / 8) in
          let h = (height / 2) + (size * (row + 1) / 8) - top in
          match cup.(row).[at] with
          | '#' -> box (i * column) top column h gold
          | 'y' -> box (i * column) top column h Graphics.yellow
          | _ -> ()
        done
      end
    done
  end

(* The map from above, 6 pixels a cell, with the end of each ray: the
 * walls that the eye sees. *)
let draw_map (t : t) (box : box) (hits : hit array) : unit =
  let cell = 6 in
  let dot (x : int) (y : int) (size : int) (c : int) : unit =
    box (8 + (x * cell / one)) (8 + (y * cell / one)) size size c
  in
  dot 0 0 (cell * Array.length map) Graphics.black;
  for row = 0 to Array.length map - 1 do
    for col = 0 to String.length map.(row) - 1 do
      if solid map.(row).[col] then
        dot (col * one) (row * one) cell Graphics.grey
    done
  done;
  for i = 0 to columns - 1 do
    let (dx, dy) = ray t i in
    let far = hits.(i).distance in
    dot (t.x + (dx * far / one)) (t.y + (dy * far / one)) 1 Graphics.yellow
  done;
  t.treasures |> List.iter (fun ((x, y) : int * int) -> dot x y 2 gold);
  dot t.x t.y 2 Graphics.red

let draw (t : t) (b : Graphics.bitmap) (font : Font.t) (r : Graphics.rect)
    : unit =
  Graphics.draw b r (Color Graphics.dark_blue) (Box r);
  let x0 = r.left + 8 and y0 = r.top + 28 in
  let field : Graphics.rect =
    { left = x0; top = y0; right = x0 + width; bottom = y0 + height }
  in
  let box (x : int) (y : int) (w : int) (h : int) (c : int) : unit =
    Graphics.draw b field (Color c)
      (Box { left = x0 + x; top = y0 + y; right = x0 + x + w;
             bottom = y0 + y + h })
  in
  let hits =
    Array.init columns (fun (i : int) ->
        let (dx, dy) = ray t i in
        cast t.x t.y dx dy)
  in
  (if t.textured then draw_textured else draw_walls) box hits;
  (* the nearest last, over the others *)
  let distance ((x, y) : int * int) : int =
    let dx = x - t.x and dy = y - t.y in
    (dx * dx) + (dy * dy)
  in
  t.treasures
  |> List.sort (fun (p : int * int) q -> compare (distance q) (distance p))
  |> List.iter (draw_treasure t box hits);
  if t.shows_map then draw_map t box hits;
  let says =
    if t.treasures = [] then "   all the treasures! r to play again"
    else if t.found = 0 then "  arrows, m: map, t: textures"
    else ""
  in
  Graphics.draw b r (Color Graphics.white)
    (Text (font, x0, r.top + 6,
           "treasures " ^ string_of_int t.found ^ " of "
           ^ string_of_int (t.found + List.length t.treasures) ^ says));
  if t.fps > 0 then begin
    let rate = string_of_int t.fps ^ " fps" in
    Graphics.draw b r (Color Graphics.white)
      (Text (font, x0 + width - Graphics.text_width rate, r.top + 6, rate))
  end

(* An arrow held is noted, and the ticks do the rest. But under t-IX no
 * key is ever let go, and the walk would not stop: until a first
 * Release, each arrow typed is a step instead. *)
let key (t : t) (k : char) : unit =
  let hold (turning : int) (walking : int) : unit =
    if not t.releases then step t turning walking
    else if turning <> 0 then t.turning <- turning
    else t.walking <- walking
  in
  match Input.arrow k with
  | Some Input.Left -> hold (-1) 0
  | Some Input.Right -> hold 1 0
  | Some Input.Up -> hold 0 1
  | Some Input.Down -> hold 0 (-1)
  | None ->
      if k = 'm' then t.shows_map <- not t.shows_map
      else if k = 't' then t.textured <- not t.textured
      else if k = 'r' then start t

let release (t : t) (k : char) : unit =
  t.releases <- true;
  match Input.arrow k with
  | Some Input.Left when t.turning < 0 -> t.turning <- 0
  | Some Input.Right when t.turning > 0 -> t.turning <- 0
  | Some Input.Up when t.walking > 0 -> t.walking <- 0
  | Some Input.Down when t.walking < 0 -> t.walking <- 0
  | _ -> ()

(* A tick draws the view again only when the eye moves. *)
let update (t : t) (e : UI.event) : bool =
  match e with
  | UI.Key k -> key t k; true
  | UI.Release k -> release t k; false
  | UI.Tick ->
      let moves = t.turning <> 0 || t.walking <> 0 in
      measure t moves;
      if moves then step t t.turning t.walking;
      moves
  | UI.Press _ | UI.Drag _ -> false

(* The game in a page is Edit.insert "Wolfenstein.element ()"; click it,
 * then the keys play. It takes env for its speaker and its clock, since
 * the toplevel gives a phrase one capability only. *)
let element (env : Cap.t) () : UI.element =
  let t =
    { audio = env.audio; clock = env.clock; x = 0; y = 0; angle = 0;
      treasures = []; found = 0; turning = 0; walking = 0; releases = false;
      shows_map = false; textured = true; ticked = Clock.millis env.clock;
      frames = 0; elapsed = 0; fps = 0 }
  in
  start t;
  { size = (16 + width, 36 + height); paint = draw t; update = update t }

(* [view env] opens the game's pane. *)
let view (env : Cap.t) : unit =
  ignore (Panes.open_app "Wolfenstein" (element env ()) Panes.Left)
