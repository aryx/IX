(*s: micro/debugger/Memory.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The heap, seen while the system runs: its two halves as cells, each
 * in the colour of the kind of block there, and under them how full the
 * half in use was in the last half minute (Usage reads the blocks).
 *
 *     Memory.view
 *
 *     +----------------------------------+
 *     | ddddffrrrrrddfddddd..............|  the half in use, bright
 *     +----------------------------------+
 *     | dfdrrrrrrrrrrdddfddddffdddddddddd|  the one left behind, dark
 *     +----------------------------------+
 *     |    /|    /|    /|                |  it fills, then a collection
 *     | __/ | __/ | __/ | __             |  keeps only what lives
 *     +----------------------------------+
 *
 * Open a game beside it: what a frame allocates is the slope. The pane
 * allocates too, and so is in its own picture.
 *
 * dropped:
 * t-IX has no such program, its heaps being each program's own.
 *)

(*****************************************************************************)
(* Samples *)
(*****************************************************************************)

(*s: constants [[Memory]] *)
let columns : int = 64
let rows : int = 12
let cells : int = columns * rows  (* a half's *)
let samples : int = 160
let each : int = 4  (* the ticks between two samples: 5 a second *)
(*e: constants [[Memory]] *)

(*s: type [[Memory.t]] *)
type t = {
  kinds : bytes;  (* a cell's: d, f or r, or ' '; the first half's first *)
  mutable at : int;  (* where the next sample goes on reading *)
  mutable seen : int;  (* the collections, at the last sample *)
  mutable kept : int;  (* the bytes in use soon after the last one *)
  used : int array;  (* the last samples, a ring *)
  mutable next : int;  (* the oldest, the next to be replaced *)
  mutable rate : int;  (* the bytes allocated in the last second *)
  mutable ticks : int;
}
(*e: type [[Memory.t]] *)

(*s: function [[Memory.letter]] *)
let letter (k : Usage.kind) : char =
  match k with
  | Usage.Data -> 'd'
  | Usage.Function -> 'f'
  | Usage.Raw -> 'r'
(*e: function [[Memory.letter]] *)

(*s: function [[Memory.sample]] *)
(* Only the blocks allocated since the last sample are read, or all of
 * them again after a collection, which moved them; and not more than
 * 40,000 at once, the others at the next samples, for a tick to be
 * short. *)
let sample (t : t) : unit =
  let n = Usage.collections () and used = Usage.used () in
  let first = Usage.side () * cells in
  if n <> t.seen then begin
    t.seen <- n;
    t.at <- 0;
    t.kept <- used;
    Bytes.fill t.kinds first cells ' '
  end;
  t.at <-
    Usage.cells t.at 40000 ((Usage.half () / cells) + 1)
      (fun (cell : int) (k : Usage.kind) ->
        Bytes.set t.kinds (first + cell) (letter k));
  (* a second is 5 samples; one with a collection in it says nothing *)
  let before = t.used.((t.next + samples - 5) mod samples) in
  if before > 0 && used >= before then t.rate <- used - before;
  t.used.(t.next) <- used;
  t.next <- (t.next + 1) mod samples
(*e: function [[Memory.sample]] *)

(*****************************************************************************)
(* Its pane *)
(*****************************************************************************)

(*s: constants [[Memory]] sizes *)
let width : int = 640
let cell_h : int = 6
let graph_h : int = 100
(*e: constants [[Memory]] sizes *)

(*s: function [[Memory.color]] *)
(* A kind's colour, or a third of it for the half left behind. The free
 * cells are grey, or dark blue. *)
let color (k : char) (bright : bool) : int =
  let (r, g, b) =
    match k with
    | 'd' -> (96, 224, 96)
    | 'f' -> (255, 160, 32)
    | 'r' -> (96, 160, 255)
    | _ -> if bright then (64, 64, 64) else (96, 96, 192)
  in
  if bright then Graphics.rgb r g b else Graphics.rgb (r / 3) (g / 3) (b / 3)
(*e: function [[Memory.color]] *)

(*s: function [[Memory.mb]] *)
(* In MB, with a digit after the point. *)
let mb (n : int) : string =
  let tenths = n / 104858 in
  string_of_int (tenths / 10) ^ "." ^ string_of_int (tenths mod 10)
(*e: function [[Memory.mb]] *)

(*s: function [[Memory.draw_half]] *)
(* The cells from first, their top left at x y; those of one colour that
 * touch in a row are one box. *)
let draw_half (fill : int -> Graphics.shape -> unit) (t : t) (first : int)
    (x : int) (y : int) (bright : bool) : unit =
  let w = width / columns in
  for row = 0 to rows - 1 do
    let kind (col : int) : char =
      Bytes.get t.kinds (first + (row * columns) + col)
    in
    let from = ref 0 in
    for col = 0 to columns - 1 do
      if col = columns - 1 || kind (col + 1) <> kind col then begin
        let top = y + (row * cell_h) in
        fill (color (kind col) bright)
          (Box { left = x + (!from * w); top;
                 right = x + ((col + 1) * w); bottom = top + cell_h - 1 });
        from := col + 1
      end
    done
  done
(*e: function [[Memory.draw_half]] *)

(*s: function [[Memory.draw_graph]] *)
(* The samples from the oldest, each a mark as high as the half was
 * full; a red line where it was emptied. *)
let draw_graph (fill : int -> Graphics.shape -> unit) (t : t) (x : int)
    (y : int) : unit =
  let w = width / samples and half = Usage.half () in
  let high (used : int) : int = used / 1024 * graph_h / (half / 1024) in
  fill (color ' ' false)
    (Box { left = x; top = y; right = x + width; bottom = y + graph_h });
  for i = 1 to samples - 1 do
    let before = t.used.((t.next + i - 1) mod samples) in
    let used = t.used.((t.next + i) mod samples) in
    let left = x + (i * w) and top = y + graph_h - high used in
    if used < before then
      fill Graphics.red
        (Box { left; top = y + graph_h - high before; right = left + 1;
               bottom = top });
    if used > 0 then
      fill Graphics.yellow
        (Box { left; top = top - 2; right = left + w; bottom = top })
  done
(*e: function [[Memory.draw_graph]] *)

(*s: function [[Memory.draw]] *)
let draw (t : t) (b : Graphics.bitmap) (font : Font.t) (r : Graphics.rect)
    : unit =
  let fill (c : int) (s : Graphics.shape) : unit =
    Graphics.draw b r (Color c) s
  in
  let x = r.left + 8 and y = r.top + 8 in
  let half_h = rows * cell_h in
  let write (c : int) (x : int) (y : int) (s : string) : unit =
    fill c (Text (font, (x, y), s))
  in
  fill Graphics.black (Box r);
  write Graphics.white x y
    ("used " ^ mb (Usage.used ()) ^ " of " ^ mb (Usage.half ()) ^ " MB, "
    ^ string_of_int (t.rate / 1024) ^ " KB a second, collections "
    ^ string_of_int t.seen
    ^ (if t.kept = 0 then "" else ", the last kept " ^ mb t.kept ^ " MB"));
  let y = y + 24 in
  let side = Usage.side () in
  draw_half fill t 0 x y (side = 0);
  draw_half fill t cells x (y + half_h + 8) (side = 1);
  let y = y + (2 * half_h) + 20 in
  draw_graph fill t x y;
  let y = y + graph_h + 8 in
  write (color 'd' true) x y "data";
  write (color 'f' true) (x + 64) y "functions";
  write (color 'r' true) (x + 168) y "texts and pictures"
(*e: function [[Memory.draw]] *)

(*s: function [[Memory.update]] *)
let update (t : t) (e : UI.event) : bool =
  match e with
  | UI.Tick ->
      t.ticks <- t.ticks + 1;
      let now = t.ticks mod each = 0 in
      if now then sample t;
      now
  | UI.Key _ | UI.Release _ | UI.Press _ | UI.Drag _ -> false
(*e: function [[Memory.update]] *)

(*s: functions [[Memory]] element and view *)
(* The heap in a page is Edit.insert "Memory.element ()". *)
let element () : UI.element =
  let t =
    { kinds = Bytes.make (2 * cells) ' '; at = 0; seen = Usage.collections ();
      kept = 0; used = Array.make samples 0; next = 0; rate = 0; ticks = 0 }
  in
  sample t;
  { size = (width + 16, 24 + (2 * rows * cell_h) + graph_h + 52);
    paint = draw t; update = update t }

(* [view env] opens the heap's pane. *)
let view (_ : Cap.t) : unit =
  ignore (Panes.open_app "Memory" (element ()) Panes.Left)
(*e: functions [[Memory]] element and view *)
(*e: micro/debugger/Memory.ml *)
