(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The Game of Life (John Conway, 1970,
 * https://en.wikipedia.org/wiki/Conway%27s_Game_of_Life): a cell with
 * three living neighbours is born, one with two or three goes on, and
 * the others die. The colour of a cell is its age.
 *
 *     Life.view
 *
 * It starts with Bill Gosper's gun (1970), which sends a glider every 30
 * generations. A click makes or kills a cell, the button held draws,
 * the space stops the time or lets it go on, c clears and r starts
 * again. The field has no sides: what leaves it on the right comes back
 * on the left, so the gliders end by destroying their gun.
 *)

(*****************************************************************************)
(* The field *)
(*****************************************************************************)

let columns : int = 72
let rows : int = 40

type t = {
  mutable ages : bytes;  (* a cell's, 0 when dead; 8 for the older ones *)
  mutable generation : int;
  mutable stopped : bool;
  mutable ticks : int;
  mutable drawing : bool;  (* the button held gives life, or takes it *)
}

let empty () : bytes = Bytes.make (columns * rows) '\000'

let gun : string list =
  [ "........................#...........";
    "......................#.#...........";
    "............##......##............##";
    "...........#...#....##............##";
    "##........#.....#...##..............";
    "##........#...#.##....#.#...........";
    "..........#.....#.......#...........";
    "...........#...#....................";
    "............##......................" ]

let start (t : t) : unit =
  t.ages <- empty ();
  t.generation <- 0;
  gun |> List.iteri (fun (row : int) (line : string) ->
      for col = 0 to String.length line - 1 do
        if line.[col] = '#' then
          Bytes.set t.ages (((row + 2) * columns) + col + 2) '\001'
      done)

(* Each living cell adds one to the counts of its eight neighbours: there
 * are far fewer of them than of cells, so this is much less work than
 * to look around each cell. *)
let count (ages : bytes) : bytes =
  let counts = empty () in
  for row = 0 to rows - 1 do
    for col = 0 to columns - 1 do
      if Bytes.get ages ((row * columns) + col) <> '\000' then
        for dy = rows - 1 to rows + 1 do
          for dx = columns - 1 to columns + 1 do
            let i =
              ((row + dy) mod rows * columns) + ((col + dx) mod columns)
            in
            if dy <> rows || dx <> columns then
              Bytes.set counts i (Char.chr (Char.code (Bytes.get counts i) + 1))
          done
        done
    done
  done;
  counts

let step (t : t) : unit =
  let counts = count t.ages in
  for i = 0 to (columns * rows) - 1 do
    let age = Char.code (Bytes.get t.ages i) in
    let n = Char.code (Bytes.get counts i) in
    let lives = n = 3 || (n = 2 && age > 0) in
    Bytes.set t.ages i (Char.chr (if lives then min 8 (age + 1) else 0))
  done;
  t.generation <- t.generation + 1

(*****************************************************************************)
(* Its pane *)
(*****************************************************************************)

let size : int = 8  (* a cell's, in pixels *)
let top : int = 24  (* the field's, under a line of text *)

(* From a birth, white, to the cells that do not change, blue. *)
let colors : int array =
  Array.of_list
    [ 0; Graphics.white; Graphics.yellow; Graphics.rgb 255 192 0;
      Graphics.rgb 255 128 0; Graphics.rgb 255 64 64; Graphics.rgb 224 0 128;
      Graphics.rgb 160 64 255; Graphics.rgb 64 96 255 ]

let draw (t : t) (b : Graphics.bitmap) (font : Font.t) (r : Graphics.rect)
    : unit =
  Graphics.draw b r (Color Graphics.black) (Box r);
  Graphics.draw b r (Color Graphics.white)
    (Text (font, (r.left + 4, r.top + 4),
           "generation " ^ string_of_int t.generation
           ^ "  (click, space, c, r)"));
  for i = 0 to (columns * rows) - 1 do
    let age = Char.code (Bytes.get t.ages i) in
    if age > 0 then begin
      let x = r.left + (i mod columns * size) in
      let y = r.top + top + (i / columns * size) in
      Graphics.draw b r (Color colors.(age))
        (Box { left = x; top = y; right = x + size - 1; bottom = y + size - 1 })
    end
  done

(* The cell at x y given life or killed, as t.drawing says. *)
let set (t : t) (i : int) : unit =
  Bytes.set t.ages i (if t.drawing then '\001' else '\000')

let cell (r : Graphics.rect) (x : int) (y : int) : int option =
  let col = (x - r.left) / size and row = (y - r.top - top) / size in
  if x >= r.left && col < columns && y >= r.top + top && row < rows then
    Some ((row * columns) + col)
  else None

let update (t : t) (e : UI.event) : bool =
  match e with
  | UI.Press (r, x, y) -> (
      match cell r x y with
      | Some i -> t.drawing <- Bytes.get t.ages i = '\000'; set t i; true
      | None -> false)
  | UI.Drag (r, x, y) -> (
      match cell r x y with Some i -> set t i; true | None -> false)
  | UI.Key ' ' -> t.stopped <- not t.stopped; false
  | UI.Key 'c' -> t.ages <- empty (); t.generation <- 0; true
  | UI.Key 'r' -> start t; true
  | UI.Tick ->
      t.ticks <- t.ticks + 1;
      let now = t.ticks mod 2 = 0 && not t.stopped in
      if now then step t;
      now
  | UI.Key _ | UI.Release _ -> false

(* The game in a page is Edit.insert "Life.element ()". *)
let element () : UI.element =
  let t =
    { ages = empty (); generation = 0; stopped = false; ticks = 0;
      drawing = true }
  in
  start t;
  { size = (columns * size, top + (rows * size)); paint = draw t;
    update = update t }

(* [view env] opens the game's pane. *)
let view (_ : Cap.t) : unit =
  ignore (Panes.open_app "Life" (element ()) Panes.Left)
