(*s: micro/games/Wolfenstein.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * A walk through a maze seen from inside, looking for its treasures,
 * which guards defend, as in id Software's Wolfenstein 3D (1992,
 * https://en.wikipedia.org/wiki/Wolfenstein_3D). It is m-IX's
 * games/fps/TinyWolfenstein.ml, with whole numbers only.
 *
 *     Wolfenstein.view env
 *
 * Left and right turn, up and down walk, the space shoots, m shows the
 * map, t takes the pictures off the walls or puts them back, and r
 * starts again. An arrow counts for as long as it is held. Under t-IX,
 * whose machine does not say when a key is let go, each arrow typed is
 * one step.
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
 * t-IX has no such game. Against the original: the doors, the floors to
 * climb, the other weapons, and the guards' backs and sides, since they
 * are always seen from the front here.
 *)

(*****************************************************************************)
(* The map *)
(*****************************************************************************)

(*s: constant [[Wolfenstein.map]] *)
(* The walls are # R G B, one letter for each colour; $ is a treasure,
 * g a guard and @ is where the walk starts. The walls all around
 * matter: they are what stops every ray. *)
let map : string array =
  [
    "################";
    "#g.....#.....g.#";
    "#.$....#...$...#";
    "#......R.......#";
    "#..GG.....BB...#";
    "#..G......B....#";
    "#......@.......#";
    "#.....RRR......#";
    "#..$...........#";
    "###.####.#######";
    "#......#..g....#";
    "#.$....#...$...#";
    "#....g.#.......#";
    "#..........B...#";
    "#......$.....g.#";
    "################";
  ] |> Array.of_list
(*e: constant [[Wolfenstein.map]] *)

(*s: function [[Wolfenstein.solid]] *)
let solid (c : char) : bool = c = '#' || c = 'R' || c = 'G' || c = 'B'
(*e: function [[Wolfenstein.solid]] *)

(*s: function [[Wolfenstein.find]] *)
(* The cells of the map that have the letter c, as (column, row). *)
let find (c : char) : (int * int) list =
  let cells = ref [] in
  for row = 0 to Array.length map - 1 do
    for col = 0 to String.length map.(row) - 1 do
      if map.(row).[col] = c then cells := (col, row) :: !cells
    done
  done;
  !cells
(*e: function [[Wolfenstein.find]] *)

(*****************************************************************************)
(* Fixed point *)
(*****************************************************************************)

(*s: constants [[Wolfenstein]] fixed point *)
let one : int = 1024  (* the side of a cell, and the sine of 90 degrees *)
let turn : int = 512  (* the angles of a full turn *)
(*e: constants [[Wolfenstein]] fixed point *)

(*s: function [[Wolfenstein.sin]] *)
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
(*e: function [[Wolfenstein.sin]] *)

(*s: function [[Wolfenstein.cos]] *)
let cos (angle : int) : int = sin (angle + (turn / 4))
(*e: function [[Wolfenstein.cos]] *)

(*****************************************************************************)
(* The game *)
(*****************************************************************************)

(*s: type [[Wolfenstein.guard]] *)
type guard = {
  mutable place : int * int;
  mutable goal : int * int;  (* where it last saw the eye *)
  mutable wounds : int;  (* it dies of the third *)
  mutable wait : int;  (* the ticks before it shoots *)
  mutable clip : int;  (* the bullets to take from its body *)
}
(*e: type [[Wolfenstein.guard]] *)

(*s: type [[Wolfenstein.t]] *)
type t = {
  mutable x : int;  (* the eye, from the map's top left *)
  mutable y : int;  (* (it grows downwards, as the rows do) *)
  mutable angle : int;  (* 0 looks right, a quarter of a turn down *)
  mutable turning : int;  (* what the arrows held do: -1, 0 or 1 *)
  mutable walking : int;
  (*s: [[Wolfenstein.t]] fields without releases *)
  mutable releases : bool;  (* whether a key was ever let go *)
  mutable stepped : bool;  (* by an arrow typed, since the last tick *)
  (*e: [[Wolfenstein.t]] fields without releases *)
  (*s: [[Wolfenstein.t]] map field *)
  mutable shows_map : bool;
  (*e: [[Wolfenstein.t]] map field *)
  (*s: [[Wolfenstein.t]] treasures fields *)
  audio : Cap.audio;
  mutable treasures : (int * int) list;  (* the middles of those left *)
  mutable found : int;
  (*e: [[Wolfenstein.t]] treasures fields *)
  (*s: [[Wolfenstein.t]] textures field *)
  mutable textured : bool;  (* the walls have pictures, or one colour *)
  (*e: [[Wolfenstein.t]] textures field *)
  (*s: [[Wolfenstein.t]] guards fields *)
  mutable guards : guard list;  (* the dead ones too *)
  mutable health : int;  (* out of 100 *)
  mutable bullets : int;
  mutable flash : int;  (* the ticks that the gun's fire is still seen *)
  mutable hurt : int;  (* and those that a wound is *)
  (*e: [[Wolfenstein.t]] guards fields *)
  (*s: [[Wolfenstein.t]] frame rate fields *)
  clock : Cap.clock;
  mutable ticked : int;  (* when the last tick came, by Clock.millis *)
  mutable frames : int;  (* those drawn since fps was computed *)
  mutable elapsed : int;  (* the milliseconds that they took *)
  mutable fps : int;  (* 0 until a second of frames *)
  (*e: [[Wolfenstein.t]] frame rate fields *)
}
(*e: type [[Wolfenstein.t]] *)

(*s: function [[Wolfenstein.start]] *)
let start (t : t) : unit =
  let middle ((col, row) : int * int) : int * int =
    ((col * one) + (one / 2), (row * one) + (one / 2))
  in
  (*s: [[Wolfenstein.start()]] the treasures *)
  t.treasures <- List.map middle (find '$');
  t.found <- 0;
  (*e: [[Wolfenstein.start()]] the treasures *)
  (*s: [[Wolfenstein.start()]] the guards *)
  t.guards <-
    find 'g'
    |> List.map (fun (cell : int * int) ->
           let place = middle cell in
           { place = place; goal = place; wounds = 0; wait = 0; clip = 4 });
  t.health <- 100;
  t.bullets <- 8;
  t.flash <- 0;
  t.hurt <- 0;
  (*e: [[Wolfenstein.start()]] the guards *)
  let (x, y) = middle (List.hd (find '@')) in
  t.x <- x;
  t.y <- y;
  t.angle <- 3 * turn / 4
(*e: function [[Wolfenstein.start]] *)

(*s: function [[Wolfenstein.slide]] *)
(* Where who is at x y gets by moving by dx, then by dy, each only if
 * there is no wall there: so who walks into a wall at an angle slides
 * along it. The eye stays a fifth of a cell away from a wall, which
 * would else fill the screen. *)
let slide ((x, y) : int * int) (dx : int) (dy : int) : int * int =
  let free (x : int) (y : int) : bool =
    not (solid map.(y / one).[x / one])
  in
  let margin (d : int) : int = if d > 0 then one / 5 else - (one / 5) in
  let x = if free (x + dx + margin dx) y then x + dx else x in
  let y = if free x (y + dy + margin dy) then y + dy else y in
  (x, y)
(*e: function [[Wolfenstein.slide]] *)

(*s: function [[Wolfenstein.far]] *)
(* The square of the distance from the eye. *)
let far (t : t) ((x, y) : int * int) : int =
  let dx = x - t.x and dy = y - t.y in
  (dx * dx) + (dy * dy)
(*e: function [[Wolfenstein.far]] *)

(*s: function [[Wolfenstein.near]] *)
let near (t : t) (place : int * int) : bool = far t place <= one * one / 4
(*e: function [[Wolfenstein.near]] *)

(*s: function [[Wolfenstein.take]] *)
(* The treasures less than half a cell away are taken. *)
let take (t : t) : unit =
  (*s: [[Wolfenstein.take()]] the guards' bullets *)
  (* and the bullets of the dead guards *)
  t.guards
  |> List.iter (fun (g : guard) ->
         if g.wounds >= 3 && g.clip > 0 && near t g.place then begin
           t.bullets <- t.bullets + g.clip;
           g.clip <- 0;
           Speaker.tone t.audio 660 80
         end);
  (*e: [[Wolfenstein.take()]] the guards' bullets *)
  let left = List.filter (fun p -> not (near t p)) t.treasures in
  let taken = List.length t.treasures - List.length left in
  if taken > 0 then begin
    t.treasures <- left;
    t.found <- t.found + taken;
    (if left = [] then [ 523; 659; 784; 1047 ] else [ 880; 1320 ])
    |> List.iter (fun (hz : int) -> Speaker.tone t.audio hz 80)
  end
(*e: function [[Wolfenstein.take]] *)

(*s: function [[Wolfenstein.step]] *)
(* A twentieth of a second of turning and walking, each -1, 0 or 1. *)
let step (t : t) (turning : int) (walking : int) : unit =
  (*s: [[Wolfenstein.step()]] who is dead stays there *)
  let turning = if t.health > 0 then turning else 0 in
  let walking = if t.health > 0 then walking else 0 in
  (*e: [[Wolfenstein.step()]] who is dead stays there *)
  t.angle <- (t.angle + (turning * 8)) land (turn - 1);
  if walking <> 0 then begin
    let speed = walking * one / 8 in
    let (x, y) =
      slide (t.x, t.y) (cos t.angle * speed / one)
        (sin t.angle * speed / one)
    in
    t.x <- x;
    t.y <- y;
    (*s: [[Wolfenstein.step()]] take what is there *)
    take t
    (*e: [[Wolfenstein.step()]] take what is there *)
  end
(*e: function [[Wolfenstein.step]] *)

(*s: function [[Wolfenstein.measure]] *)
(* The frames per second, computed again after each second of them. Only
 * the ticks that change the view count, since the others draw nothing. It
 * is 20 at most, the ticks' own rate (Desktop.period), and less when
 * the machine is too slow to draw a frame between two ticks. *)
let measure (t : t) (changes : bool) : unit =
  let now = Clock.millis t.clock in
  if changes then begin
    t.frames <- t.frames + 1;
    t.elapsed <- t.elapsed + now - t.ticked;
    if t.elapsed >= 1000 then begin
      t.fps <- ((t.frames * 1000) + (t.elapsed / 2)) / t.elapsed;
      t.frames <- 0;
      t.elapsed <- 0
    end
  end;
  t.ticked <- now
(*e: function [[Wolfenstein.measure]] *)

(*****************************************************************************)
(* Casting the rays *)
(*****************************************************************************)

(*s: constants [[Wolfenstein]] view *)
let width : int = 512  (* the view's, in pixels *)
let height : int = 288
let column : int = 4  (* the pixels that one ray draws, across *)
let columns : int = width / column
(* Half of what the eye sees across, one cell ahead: 0.66 of a cell,
 * which makes a view of 66 degrees. *)
let plane : int = 676
(* The pixels that a cell takes on the screen, one cell ahead. *)
let scale : int = width * one / (2 * plane)
(*e: constants [[Wolfenstein]] view *)

(*s: type [[Wolfenstein.hit]] *)
(* The wall that a ray met. Its distance is not the ray's length but
 * what is measured straight ahead of the eye: else a wall that the eye
 * faces would be farther at the two ends of the screen than at its
 * middle, and would look round. *)
type hit = {
  distance : int;
  wall : char;
  side : bool;  (* met on its left or right side, not on the others *)
  (*s: [[Wolfenstein.hit]] textures field *)
  at : int;  (* where along that side, from 0 to one *)
  (*e: [[Wolfenstein.hit]] textures field *)
}
(*e: type [[Wolfenstein.hit]] *)

(*s: function [[Wolfenstein.along]] *)
(* How far to go along a ray to move by n on one axis, when the ray
 * moves by d there for each cell that it goes ahead. A ray that does
 * not move on that axis never gets there: any length more than the
 * map's stands for it. *)
let along (n : int) (d : int) : int =
  if d = 0 then 0x1000000 else n * one / abs d
(*e: function [[Wolfenstein.along]] *)

(*s: function [[Wolfenstein.cast]] *)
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
      {
        distance = far; wall = wall; side = side;
        (*s: [[Wolfenstein.cast()]] where the wall is met *)
        at =
          (if side then y + (dy * far / one) else x + (dx * far / one))
          land (one - 1);
        (*e: [[Wolfenstein.cast()]] where the wall is met *)
      }
    else if side then go col row (next_x + every_x) next_y
    else go col row next_x (next_y + every_y)
  in
  go (x / one) (y / one) (first x dx) (first y dy)
(*e: function [[Wolfenstein.cast]] *)

(*s: function [[Wolfenstein.ray]] *)
(* The direction of the ray through the screen's column i: one cell
 * ahead, then to the left or to the right by a part of plane, from all
 * of it at the first column to none at the middle. *)
let ray (t : t) (i : int) : int * int =
  let dx = cos t.angle and dy = sin t.angle in
  let across = ((2 * i) + 1 - columns) * plane / columns in
  (dx - (dy * across / one), dy + (dx * across / one))
(*e: function [[Wolfenstein.ray]] *)

(*s: function [[Wolfenstein.seen_from]] *)
(* A place as the eye sees it: how far ahead, and how far to the right. *)
let seen_from (t : t) ((x, y) : int * int) : int * int =
  let dx = cos t.angle and dy = sin t.angle in
  ( (((x - t.x) * dx) + ((y - t.y) * dy)) / one,
    (((y - t.y) * dx) - ((x - t.x) * dy)) / one )
(*e: function [[Wolfenstein.seen_from]] *)

(*****************************************************************************)
(* The guards *)
(*****************************************************************************)

(*s: constant [[Wolfenstein.reload]] *)
let reload : int = 30  (* the ticks between two shots of a guard *)
(*e: constant [[Wolfenstein.reload]] *)

(*s: function [[Wolfenstein.sees]] *)
(* The rays serve again: one goes from the guard to the eye, and the
 * guard sees the eye if the first wall is not before it. The direction
 * is the whole way to the eye, so the eye is at a distance of one. *)
let sees (t : t) (g : guard) : bool =
  let (x, y) = g.place in
  (cast x y (t.x - x) (t.y - y)).distance >= one
(*e: function [[Wolfenstein.sees]] *)

(*s: function [[Wolfenstein.act]] *)
(* A tick of a living guard. It goes to where it last saw the eye, and
 * so follows it past a corner, but stops two cells before an eye that
 * it sees, and shoots. A shot never misses, but hurts less from afar.
 * The result is whether there is something to draw. *)
let act (t : t) (g : guard) : bool =
  let seen = sees t g in
  if seen then g.goal <- (t.x, t.y);
  (* who comes in has 15 ticks to shoot first *)
  g.wait <- (if seen then g.wait - 1 else reload / 2);
  let (x, y) = g.place in
  let (goal_x, goal_y) = g.goal in
  let dx = goal_x - x and dy = goal_y - y in
  let away = max (abs dx) (abs dy) in
  if g.wait <= 0 then begin
    g.wait <- reload;
    t.health <- max 0 (t.health - max 2 (12 - (away / one)));
    t.hurt <- 3;
    Speaker.tone t.audio 90 40
  end;
  if away > (if seen then 2 * one else one / 4) then
    g.place <- slide g.place (dx * one / 16 / away) (dy * one / 16 / away);
  seen || g.place <> (x, y)
(*e: function [[Wolfenstein.act]] *)

(*s: function [[Wolfenstein.fight]] *)
(* The ticks of all of them, and of what the shots show. *)
let fight (t : t) : bool =
  let shows = t.flash > 0 || t.hurt > 0 in
  t.flash <- max 0 (t.flash - 1);
  t.hurt <- max 0 (t.hurt - 1);
  t.guards
  |> List.fold_left (fun (acts : bool) (g : guard) ->
         (g.wounds < 3 && t.health > 0 && act t g) || acts)
       shows
(*e: function [[Wolfenstein.fight]] *)

(*s: function [[Wolfenstein.fire]] *)
(* The space: the bullet goes straight ahead, to the nearest guard there
 * if no wall is before it. A guard hit takes time to shoot again. *)
let fire (t : t) : unit =
  if t.health > 0 && t.bullets > 0 && t.flash = 0 then begin
    t.bullets <- t.bullets - 1;
    t.flash <- 3;
    Speaker.tone t.audio 140 40;
    let wall = (cast t.x t.y (cos t.angle) (sin t.angle)).distance in
    let aimed (g : guard) : bool =
      let (ahead, across) = seen_from t g.place in
      g.wounds < 3 && ahead > 0 && ahead < wall && abs across < one / 4
    in
    let nearer (g : guard) (h : guard) : int =
      compare (far t g.place) (far t h.place)
    in
    match List.sort nearer (List.filter aimed t.guards) with
    | [] -> ()
    | g :: _ ->
        g.wounds <- g.wounds + 1;
        g.wait <- max g.wait (reload / 2);
        if g.wounds = 3 then Speaker.tone t.audio 220 80
  end
(*e: function [[Wolfenstein.fire]] *)

(*****************************************************************************)
(* Its pane *)
(*****************************************************************************)

(*s: function [[Wolfenstein.paint]] *)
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
(*e: function [[Wolfenstein.paint]] *)

(*s: function [[Wolfenstein.color]] *)
let color (h : hit) : int =
  let (r, g, b) = paint h in
  Graphics.rgb r g b
(*e: function [[Wolfenstein.color]] *)

(*s: constants [[Wolfenstein]] colors *)
let ceiling : int = Graphics.rgb 64 64 64
let ground : int = Graphics.rgb 96 96 64
(*e: constants [[Wolfenstein]] colors *)

(*s: type [[Wolfenstein.box]] *)
(* Draws a box of the view: its x, y, width, height and colour. *)
type box = int -> int -> int -> int -> int -> unit
(*e: type [[Wolfenstein.box]] *)

(*s: function [[Wolfenstein.draw_strip]] *)
(* The column [at] of a picture, h pixels high from top, in the column i
 * of the screen. The points of one letter that touch are one box. *)
let draw_strip (box : box) (i : int) (top : int) (h : int)
    (picture : string array) (at : int) (color : char -> int option) : unit =
  let rows = Array.length picture in
  let from = ref 0 in
  for row = 0 to rows - 1 do
    let point = picture.(row).[at] in
    if row = rows - 1 || picture.(row + 1).[at] <> point then begin
      let y = top + (h * !from / rows) in
      (match color point with
       | Some c ->
           box (i * column) y column (top + (h * (row + 1) / rows) - y) c
       | None -> ());
      from := row + 1
    end
  done
(*e: function [[Wolfenstein.draw_strip]] *)

(*s: function [[Wolfenstein.draw_background]] *)
let draw_background (box : box) : unit =
  box 0 0 width (height / 2) ceiling;
  box 0 (height / 2) width (height / 2) ground
(*e: function [[Wolfenstein.draw_background]] *)

(*s: function [[Wolfenstein.draw_face]] *)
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
(*e: function [[Wolfenstein.draw_face]] *)

(*s: function [[Wolfenstein.draw_walls]] *)
(* The walls, each column as high as it is near.
 *
 * opti: the columns of one colour that touch are drawn together
 * (draw_face), since a box costs by its rows much more than by its
 * width (Stdlib.fill_bytes_).
 * A frame of a turn runs 73% fewer instructions.
 * old: a box for each column *)
let draw_walls (box : box) (hits : hit array) : unit =
  draw_background box;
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
(*e: function [[Wolfenstein.draw_walls]] *)

(*s: function [[Wolfenstein.texture]] *)
let texture (wall : char) : string array =
  if wall = 'R' || wall = 'G' then WolfensteinArt.bricks
  else WolfensteinArt.stones
(*e: function [[Wolfenstein.texture]] *)

(*s: function [[Wolfenstein.lit]] *)
let lit (h : hit) (light : char) : int option =
  let n = Char.code light - Char.code '0' in
  let (r, g, b) = paint h in
  Some (Graphics.rgb (r * n / 4) (g * n / 4) (b * n / 4))
(*e: function [[Wolfenstein.lit]] *)

(*s: function [[Wolfenstein.draw_textured]] *)
(* The walls again, with their pictures: a column of the screen shows the
 * column of the picture where its ray hit, as high as the wall. *)
let draw_textured (box : box) (hits : hit array) : unit =
  draw_background box;
  for i = 0 to columns - 1 do
    let hit = hits.(i) in
    let h = scale * one / hit.distance in
    draw_strip box i ((height - h) / 2) h (texture hit.wall)
      (hit.at * 16 / one) (lit hit)
  done
(*e: function [[Wolfenstein.draw_textured]] *)

(*s: function [[Wolfenstein.draw_picture]] *)
(* A picture w pixels wide, its bottom left at left and bottom, in the
 * columns of the screen where it is shown. *)
let draw_picture (box : box) (picture : string array) (left : int)
    (bottom : int) (w : int) (shown : int -> bool) : unit =
  let points = String.length picture.(0) in
  let h = w * Array.length picture / points in
  let last = min (columns - 1) ((left + w - 1) / column) in
  for i = max 0 (left / column) to last do
    if shown i then begin
      (* the picture's column that the middle of this one shows *)
      let at = ((i * column) + (column / 2) - left) * points / w in
      let at = max 0 (min (points - 1) at) in
      draw_strip box i (bottom - h) h picture at WolfensteinArt.palette
    end
  done
(*e: function [[Wolfenstein.draw_picture]] *)

(*s: function [[Wolfenstein.draw_standing]] *)
(* What stands on the ground of the maze, as a flat picture that always
 * faces the eye. It is drawn only in the columns where no wall is
 * nearer. *)
let draw_standing (t : t) (box : box) (hits : hit array)
    ((place, picture) : (int * int) * string array) : unit =
  let (ahead, across) = seen_from t place in
  if ahead > one / 8 then begin
    let wall = scale * one / ahead in
    let w = wall * String.length picture.(0) / 16 in
    let left = (width / 2) + (across * scale / ahead) - (w / 2) in
    draw_picture box picture left ((height / 2) + (wall / 2)) w
      (fun (i : int) -> ahead < hits.(i).distance)
  end
(*e: function [[Wolfenstein.draw_standing]] *)

(*s: function [[Wolfenstein.standing]] *)
let standing (t : t) : ((int * int) * string array) list =
  let things =
    List.map (fun (p : int * int) -> (p, WolfensteinArt.cup)) t.treasures
  in
  (*s: [[Wolfenstein.standing()]] the guards *)
  let picture (g : guard) : string array =
    if g.wounds >= 3 then WolfensteinArt.body
    else if g.wait > reload - 3 then
      WolfensteinArt.firing WolfensteinArt.guard
    else WolfensteinArt.guard
  in
  let things =
    things @ List.map (fun (g : guard) -> (g.place, picture g)) t.guards
  in
  (*e: [[Wolfenstein.standing()]] the guards *)
  things
(*e: function [[Wolfenstein.standing]] *)

(*s: function [[Wolfenstein.draw_fight]] *)
(* The gun, held in the middle, and red all around for a wound. *)
let draw_fight (t : t) (box : box) : unit =
  let w = 96 in
  let gun = WolfensteinArt.gun in
  let picture = if t.flash > 0 then WolfensteinArt.firing gun else gun in
  if t.health > 0 then
    draw_picture box picture ((width - w) / 2) height w (fun (_ : int) -> true);
  if t.hurt > 0 || t.health = 0 then begin
    let edge = 8 and c = Graphics.red in
    box 0 0 width edge c;
    box 0 (height - edge) width edge c;
    box 0 0 edge height c;
    box (width - edge) 0 edge height c
  end
(*e: function [[Wolfenstein.draw_fight]] *)

(*s: function [[Wolfenstein.draw_map]] *)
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
  (*s: [[Wolfenstein.draw_map()]] the treasures *)
  t.treasures |> List.iter (fun ((x, y) : int * int) ->
      dot x y 2 WolfensteinArt.gold);
  (*e: [[Wolfenstein.draw_map()]] the treasures *)
  (*s: [[Wolfenstein.draw_map()]] the guards *)
  t.guards |> List.iter (fun (g : guard) ->
      let (x, y) = g.place in
      if g.wounds < 3 then dot x y 2 Graphics.green);
  (*e: [[Wolfenstein.draw_map()]] the guards *)
  dot t.x t.y 2 Graphics.red
(*e: function [[Wolfenstein.draw_map]] *)

(*s: function [[Wolfenstein.draw]] *)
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
  (*s: [[Wolfenstein.draw()]] the walls with their pictures *)
  let draw_walls = if t.textured then draw_textured else draw_walls in
  (*e: [[Wolfenstein.draw()]] the walls with their pictures *)
  draw_walls box hits;
  (*s: [[Wolfenstein.draw()]] what stands in the maze *)
  (* the nearest last, over the others *)
  standing t
  |> List.sort (fun ((p, _) : (int * int) * string array) (q, _) ->
         compare (far t q) (far t p))
  |> List.iter (draw_standing t box hits);
  (*e: [[Wolfenstein.draw()]] what stands in the maze *)
  (*s: [[Wolfenstein.draw()]] the gun and the wounds *)
  draw_fight t box;
  (*e: [[Wolfenstein.draw()]] the gun and the wounds *)
  (*s: [[Wolfenstein.draw()]] the map *)
  if t.shows_map then draw_map t box hits;
  (*e: [[Wolfenstein.draw()]] the map *)
  (*s: [[Wolfenstein.draw()]] the text above *)
  let says =
    "treasures " ^ string_of_int t.found ^ " of "
    ^ string_of_int (t.found + List.length t.treasures)
    ^ (if t.treasures = [] then "   all the treasures! r to play again"
       else "")
  in
  (*s: [[Wolfenstein.draw()]] the health and the bullets *)
  let says =
    if t.treasures = [] then says
    else if t.health = 0 then says ^ "   you were shot! r to play again"
    else
      says ^ ", health " ^ string_of_int t.health
      ^ ", bullets " ^ string_of_int t.bullets
      ^ (if t.found = 0 then " (space, m, t, r)" else "")
  in
  (*e: [[Wolfenstein.draw()]] the health and the bullets *)
  Graphics.draw b r (Color Graphics.white)
    (Text (font, x0, r.top + 6, says));
  (*e: [[Wolfenstein.draw()]] the text above *)
  (*s: [[Wolfenstein.draw()]] the frame rate *)
  if t.fps > 0 then begin
    let rate = string_of_int t.fps ^ " fps" in
    Graphics.draw b r (Color Graphics.white)
      (Text (font, x0 + width - Graphics.text_width rate, r.top + 6, rate))
  end
  (*e: [[Wolfenstein.draw()]] the frame rate *)
(*e: function [[Wolfenstein.draw]] *)

(*s: function [[Wolfenstein.key]] *)
(* An arrow held is noted, and the ticks do the rest. The result is
 * whether to draw now: an arrow is drawn by the next tick, since a key
 * held comes again faster than a slow machine draws. *)
let key (t : t) (k : char) : bool =
  let hold (turning : int) (walking : int) : unit =
    (*s: [[Wolfenstein.key()]] step without releases *)
    (* under t-IX no key is ever let go, and the walk would not stop:
     * until a first Release, each arrow typed is a step instead *)
    if not t.releases then begin
      step t turning walking;
      t.stepped <- true
    end
    else
    (*e: [[Wolfenstein.key()]] step without releases *)
    if turning <> 0 then t.turning <- turning
    else t.walking <- walking
  in
  match Input.arrow k with
  | Some Input.Left -> hold (-1) 0; false
  | Some Input.Right -> hold 1 0; false
  | Some Input.Up -> hold 0 1; false
  | Some Input.Down -> hold 0 (-1); false
  | None ->
      match k with
      | 'r' -> start t; true
      (*s: [[Wolfenstein.key()]] map case *)
      | 'm' -> t.shows_map <- not t.shows_map; true
      (*e: [[Wolfenstein.key()]] map case *)
      (*s: [[Wolfenstein.key()]] textures case *)
      | 't' -> t.textured <- not t.textured; true
      (*e: [[Wolfenstein.key()]] textures case *)
      (*s: [[Wolfenstein.key()]] guards case *)
      | ' ' -> fire t; false
      (*e: [[Wolfenstein.key()]] guards case *)
      | _ -> false
(*e: function [[Wolfenstein.key]] *)

(*s: function [[Wolfenstein.release]] *)
let release (t : t) (k : char) : unit =
  (*s: [[Wolfenstein.release()]] note it *)
  t.releases <- true;
  (*e: [[Wolfenstein.release()]] note it *)
  match Input.arrow k with
  | Some Input.Left when t.turning < 0 -> t.turning <- 0
  | Some Input.Right when t.turning > 0 -> t.turning <- 0
  | Some Input.Up when t.walking > 0 -> t.walking <- 0
  | Some Input.Down when t.walking < 0 -> t.walking <- 0
  | _ -> ()
(*e: function [[Wolfenstein.release]] *)

(*s: function [[Wolfenstein.update]] *)
(* A tick draws the view again only when something in it changes. *)
let update (t : t) (e : UI.event) : bool =
  match e with
  | UI.Key k -> key t k
  | UI.Release k -> release t k; false
  | UI.Tick ->
      let changes = t.turning <> 0 || t.walking <> 0 in
      if changes then step t t.turning t.walking;
      (*s: [[Wolfenstein.update()]] a step made by a key *)
      let changes = changes || t.stepped in
      t.stepped <- false;
      (*e: [[Wolfenstein.update()]] a step made by a key *)
      (*s: [[Wolfenstein.update()]] the guards *)
      let changes = fight t || changes in
      (*e: [[Wolfenstein.update()]] the guards *)
      (*s: [[Wolfenstein.update()]] the frame rate *)
      measure t changes;
      (*e: [[Wolfenstein.update()]] the frame rate *)
      changes
  | UI.Press _ | UI.Drag _ -> false
(*e: function [[Wolfenstein.update]] *)

(*s: functions [[Wolfenstein]] element and view *)
(* The game in a page is Edit.insert "Wolfenstein.element ()"; click it,
 * then the keys play. It takes env for its speaker and its clock, since
 * the toplevel gives a phrase one capability only. *)
let element (env : Cap.t) () : UI.element =
  let t =
    {
      x = 0; y = 0; angle = 0; turning = 0; walking = 0;
      (*s: [[Wolfenstein.element()]] without releases *)
      releases = false; stepped = false;
      (*e: [[Wolfenstein.element()]] without releases *)
      (*s: [[Wolfenstein.element()]] map *)
      shows_map = false;
      (*e: [[Wolfenstein.element()]] map *)
      (*s: [[Wolfenstein.element()]] treasures *)
      audio = env.audio; treasures = []; found = 0;
      (*e: [[Wolfenstein.element()]] treasures *)
      (*s: [[Wolfenstein.element()]] textures *)
      textured = true;
      (*e: [[Wolfenstein.element()]] textures *)
      (*s: [[Wolfenstein.element()]] guards *)
      guards = []; health = 0; bullets = 0; flash = 0; hurt = 0;
      (*e: [[Wolfenstein.element()]] guards *)
      (*s: [[Wolfenstein.element()]] frame rate *)
      clock = env.clock; ticked = Clock.millis env.clock; frames = 0;
      elapsed = 0; fps = 0;
      (*e: [[Wolfenstein.element()]] frame rate *)
    }
  in
  start t;
  { size = (16 + width, 36 + height); paint = draw t; update = update t }

(* [view env] opens the game's pane. *)
let view (env : Cap.t) : unit =
  ignore (Panes.open_app "Wolfenstein" (element env ()) Panes.Left)
(*e: functions [[Wolfenstein]] element and view *)
(*e: micro/games/Wolfenstein.ml *)
