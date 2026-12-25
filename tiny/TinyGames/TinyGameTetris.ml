(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * testing:
 * The rules are tested on the host by feeding keys and frames to these
 * functions and printing the well as text (tests/TinyGameTetris_test.sh);
 * the picture can be tested with KGraphics.ml.
 *)
module P = TinyLibPlayground

(*****************************************************************************)
(* Pieces *)
(*****************************************************************************)

(* the falling piece: which of the seven (I J L O S T Z), how many
 * quarter turns, where its square of 4 by 4 is in the well (its top
 * left cell's column and row; a row above the well is negative) *)
type piece = { kind : int; turn : int; x : int; y : int }

(* a kind's four turns, a turn four rows from the top, a row a
 * hexadecimal digit, its high bit the left cell *)
let turns =
  "0F00222200F04444" ^ "8E0064400E2044C0" ^ "2E0044600E80C440"
  ^ "6600660066006600" ^ "6C00462006C08C40"
  ^ "4E0046400E404C40" ^ "C60026400C604C80"

(* a kind's colour, a byte of the table: cyan, blue, orange, yellow, green,
 * purple, red *)
let colours = "\050\054\248\252\063\180\240"

let digit c = if c >= 'A' then Char.code c - 55 else Char.code c - 48
let filled kind turn row col =
  (digit turns.[(((kind * 4) + turn) * 4) + row] lsr (3 - col)) land 1 = 1

(* a piece's four cells in the well: a column and a row each *)
let cells { kind; turn; x; y } =
  let rec from row col acc =
    if row = 4 then acc
    else if col = 4 then from (row + 1) 0 acc
    else
      from row (col + 1)
        (if filled kind turn row col then (x + col, y + row) :: acc else acc)
  in
  from 0 0 []

(*****************************************************************************)
(* The model *)
(*****************************************************************************)

(* What changes when a piece lands: the well (200 cells, a row after
 * the other from the top; 0 an empty one, else a kind and 1), as
 * shapes with the panel beside it; the next piece's kind; the random
 * numbers' state; the score, the rows removed *)
type board = { 
  well : int array;
  ground : P.shape;
  next : int;
  seed : int;
  score : int;
  rows : int;
}

(* and what changes as it falls: the piece, the frames before it goes
 * down a row, whether the game is over; and whether the music is off
 * (m) *)
type model = {
  board : board;
  piece : piece;
  wait : int;
  over : bool;
  quiet : bool;
}

(* a piece is where it may be: in the well's sides and floor (its top
 * may be over the well), on no cell taken *)
let fits (well : int array) p =
  List.for_all (fun (c, r) ->
      c >= 0 && c < 10 && r < 20 && (r < 0 || well.((r * 10) + c) = 0))
    (cells p)

(* the frames a row takes: a second, a tenth less each level, a level every
 * ten rows *)
let delay rows = max 3 (30 - (3 * (rows / 10)))

(*****************************************************************************)
(* The picture *)
(*****************************************************************************)

(* a cell is 16 pixels, the well's corner at (8, 8) *)
let cell kind col row =
  P.Move (8 + (16 * col), 8 + (16 * row), P.Rect (Char.code colours.[kind], 15, 15))
let shown (p : piece) =
  P.Group (List.map (fun (c, r) -> cell p.kind c r)
           (List.filter (fun (_, r) -> r >= 0) (cells p)))

(* the well's cells and the panel: its numbers, the next piece *)
let ground_of (well : int array) next score rows =
  let rec taken i acc =
    if i = 200 then acc
    else
      taken (i + 1)
        (if well.(i) = 0 then acc
         else cell (well.(i) - 1) (i mod 10) (i / 10) :: acc) in
  let line y name n =
    P.Group [ P.Move (184, y, P.Words (P.grey 10, name));
            P.Move (184, y + 16, P.Words (P.white, string_of_int n)) ] in
  let panel =
    P.Group [ P.Move (184, 8, P.Words (P.white, "TETRIS"));
            line 48 "score" score;
            line 96 "rows" rows;
            line 144 "level" (rows / 10) ] in
  let coming = P.Group [ P.Move (184, 192, P.Words (P.grey 10, "next")); 
                       shown { kind = next; turn = 0; x = 11; y = 13 } ] in
  (* the keys, under the next piece, since nothing else says them *)
  let keys =
    P.Group [ P.Move (184, 280, P.Words (P.grey 10, "arrows, space"));
            P.Move (184, 296, P.Words (P.grey 10, "m: music"));
            P.Move (184, 312, P.Words (P.grey 10, "q: quit")) ] in
  P.Group (P.Rect (P.black, 288, 336)
         :: P.Move (8, 8, P.Rect (P.grey 1, 160, 320))
         :: panel :: coming :: keys :: taken 0 [])

let banner =
  P.Move (16, 136, P.Group [ P.Rect (P.white, 144, 48); 
                         P.Move (2, 2, P.Rect (P.black, 140, 44)); 
                         P.Move (36, 6, P.Words (P.white, "GAME OVER"));
                         P.Move (20, 24, P.Words (P.grey 10, "space: again")) ])

let view m =
  if m.over then [ m.board.ground; shown m.piece; banner ]
  else [ m.board.ground; shown m.piece ]

(*****************************************************************************)
(* The rules *)
(*****************************************************************************)

(* the next piece enters at the top, another one is next: the game is
 * over if it has no room *)
let enter (well : int array) next seed score rows quiet =
  let piece = { kind = next; turn = 0; x = 3; y = 0 } in
  let seed = P.random seed in
  let board = { well; ground = ground_of well (seed mod 7) score rows;
                next = seed mod 7; seed; score; rows } in
  { board; piece; wait = delay rows; over = not (fits well piece); quiet }

let start seed quiet =
  let seed = P.random (1 + (seed land 0xffff)) in
  enter (Array.make 200 0) (seed mod 7) seed 0 0 quiet

(* the piece lands: its cells are the well's, in another well; the full
 * rows are removed (the others copied from the bottom, a full one
 * passed over); the score, by how many at once *)
let land_ { board = b; piece; quiet; _ } =
  let well = Array.make 200 0 in
  for i = 0 to 199 do well.(i) <- b.well.(i) done;
  List.iter (fun (c, r) -> if r >= 0 then well.((r * 10) + c) <- piece.kind + 1)
    (cells piece);
  let left = Array.make 200 0 in
  let full r =
    let rec from c = c = 10 || (well.((r * 10) + c) <> 0 && from (c + 1)) in
    from 0 in
  let rec down r into n =
    if r < 0 then n
    else if full r then down (r - 1) into (n + 1)
    else (for c = 0 to 9 do left.((into * 10) + c) <- well.((r * 10) + c) done;
          down (r - 1) (into - 1) n)
  in
  let n = down 19 19 0 in
  let gain =
    if n = 0 then 0 else if n = 1 then 100 else if n = 2 then 300
    else if n = 3 then 500 else 800 in
  enter left b.next b.seed (b.score + 4 + (gain * (1 + (b.rows / 10))))
    (b.rows + n) quiet

(* the piece somewhere else, if it may be there: else the same model *)
let moved m p = if fits m.board.well p then { m with piece = p; over = false } else m

(* a row down, or landed *)
let fall m =
  let lower = { m.piece with y = m.piece.y + 1 } in
  if fits m.board.well lower then
    { m with piece = lower; wait = delay m.board.rows; over = false }
  else land_ m

let rec drop m =
  if fits m.board.well { m.piece with y = m.piece.y + 1 } then drop (fall m)
  else land_ m

let frame m =
  if m.over then m
  else if m.wait > 1 then { m with wait = m.wait - 1; over = false }
  else fall m

(* the arrows (up: a quarter turn, where it is, or a cell to the left,
 * or to the right), the space; m the music off or on *)
let key (k : P.key) (m : model) : model =
  let p = m.piece in
  match k with
  | P.Char 'm' -> { m with quiet = not m.quiet }
  | P.Char ' ' when m.over -> start m.board.seed m.quiet
  | _ when m.over -> m
  | P.Left -> moved m { p with x = p.x - 1 }
  | P.Right -> moved m { p with x = p.x + 1 }
  | P.Down -> fall m
  | P.Char ' ' -> drop m
  | P.Up ->
      let turned dx = { p with turn = (p.turn + 1) mod 4; x = p.x + dx } in
      let a = moved m (turned 0) in
      if a != m then a
      else (let b = moved m (turned (-1)) in
            if b != m then b else moved m (turned 1))
  | _ -> m

let update (e : P.event) m =
  match e with
  | P.Key k -> key k m
  | P.Frame -> frame m
  | P.Mouse _ -> m

(*****************************************************************************)
(* The sounds *)
(*****************************************************************************)

(* m-ix's Tetris's (games/puzzle/Tetris.ml, its sfxr numbers), as few
 * numbers: a piece landed, a thud; rows gone, a coin's two notes (G and
 * the C above); four at once, C E G C; a level, a slide up; the game
 * over, a slide down *)
let note hz ms : P.sound = { wave = P.Square; hz; to_hz = hz; ms; volume = 40 }
let landed : P.sound list =
  [ { wave = P.Square; hz = 120; to_hz = 60; ms = 80; volume = 50 } ]
let cleared = [ note 784 60; note 1047 200 ]
let four = [ note 523 50; note 659 50; note 784 50; note 1047 400 ]
let level_up : P.sound list =
  [ { wave = P.Square; hz = 300; to_hz = 1200; ms = 300; volume = 40 } ]
let game_over : P.sound list =
  [ { wave = P.Triangle; hz = 440; to_hz = 80; ms = 700; volume = 90 } ]

(* What changed. The board is what changes when a piece lands (its
 * type's comment), so a new board means a piece landed, or a game
 * began after one was over; its rows say how many went. *)
let sound was m =
  if m.board == was.board || was.over then []
  else if m.over then game_over
  else
    let rows = m.board.rows - was.board.rows in
    if rows = 4 then four
    else if rows > 0 && m.board.rows / 10 > was.board.rows / 10 then level_up
    else if rows > 0 then cleared
    else landed

(*****************************************************************************)
(* The music *)
(*****************************************************************************)

(* Korobeiniki, m-ix's (games/puzzle/Tetris.ml, in ABC: L:1/8,
 * Q:1/4=150, K:Am), its eight bars of eighths: the melody on a square,
 * an octave bass on a triangle (the NES's band). A note is its pitch in
 * Hz (e is E5, 659; B is B4, 494; z a rest) and its eighths. *)
let melody =
  let e = 659 and b = 494 and c = 523 and d = 587
  and a4 = 440 and f = 698 and a = 880 and g = 784 in
  [
  (e, 2); (b, 1); (c, 1); (d, 2); (c, 1); (b, 1);
  (a4, 2); (a4, 1); (c, 1); (e, 2); (d, 1); (c, 1);
  (b, 3); (c, 1); (d, 2); (e, 2);
  (c, 2); (a4, 2); (a4, 4);
  (0, 1); (d, 2); (f, 1); (a, 2); (g, 1); (f, 1);
  (e, 3); (c, 1); (e, 2); (d, 1); (c, 1);
  (b, 2); (b, 1); (c, 1); (d, 2); (e, 2);
  (c, 2); (a4, 2); (a4, 4) ]

(* a bar of the bass: a note and its octave above, four times (E,,E,
 * is E2 then E3) *)
let bar low =
  [ (low, 1); (2 * low, 1); (low, 1); (2 * low, 1);
    (low, 1); (2 * low, 1); (low, 1); (2 * low, 1) ]
let bass = List.concat (List.map bar [ 82; 110; 82; 110; 73; 65; 82; 110 ])

(* 200 ms an eighth, a tenth faster each level (m-ix's faster); none
 * when the game is over or the music is off *)
let theme : P.part list = [ { timbre = P.Square; level = 28; notes = melody };
                             { timbre = P.Triangle; level = 48; notes = bass } ]
let music m : P.tune option =
  if m.over || m.quiet then None
  else Some { pace = 2000 / (10 + (m.board.rows / 10)); parts = theme }

(*****************************************************************************)
(* Entry point *)
(*****************************************************************************)

(* the game, run by main below (user/tetris.ml its one line) *)
let game : model P.game = {
    width = 288; height = 336;
    init = (fun seed -> start seed false);
    view; update;
    sound; music 
}

(* the program, tetris: the game run, its speaker, seed and clock the
 * system's *)
type caps =
  < Cap.draw; Cap.mouse; Cap.keyboard; Cap.audio; Cap.random; Cap.clock >

let main (caps : < caps; .. >) (_ : string array) = P.run caps game
