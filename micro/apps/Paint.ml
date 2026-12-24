(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The paint program: strokes of a brush or a pencil dragged with the
 * left button, lines and polygons clicked point by point, in a colour
 * of the palette at the top. Under the palette, the tools are words to
 * click, the chosen one inverted, and the palette's row says what the
 * tool waits for:
 *
 *     brush    drag: the brush's square swept from each point of the
 *              mouse to the next, a hexagon each (Graphics' Polygon),
 *              so that a fast drag leaves no gaps
 *     pencil   drag: a Graphics' Line, a pixel wide, from each point
 *              to the next
 *     line     two clicks, its ends
 *     polygon  a click for each corner, its edges shown as they come;
 *              a click on the first corner again (or Return) fills it.
 *              It may cross itself, where the even-odd rule leaves
 *              holes: a star of five points has its centre empty.
 *     undo     the last stroke, line or polygon taken away (or u)
 *     clear    all of them (or c)
 *
 *     Paint.view env
 *
 * opti: the picture is drawn in a bitmap of its own, which a paint
 * copies to the screen; a drag adds its new part to it, and only undo,
 * clear or a new size draw it all again. Drawn whole at each move, ten
 * brush strokes made a move cost 18 million instructions, a third of a
 * second on the host's machine, and the moves piled up behind.
 *
 * dropped:
 * Against t-IX's paint (TinyOffice's Paint): its picture of fat pixels,
 * kept as letters in an office page and saved with it. u-IX's picture
 * is its shapes, and kept nowhere: it goes when its viewer closes. No
 * pixel is edited one by one, nothing is filled by a bucket, and the
 * colours are the palette's nine.
 *)

(*****************************************************************************)
(* The picture *)
(*****************************************************************************)

type mode = Brush | Pencil | Ends | Corners

(* A stroke, a line or a polygon: a stroke's hexagons or lines, the last
 * first. A part of two points is a line, of more a polygon. *)
type shape = { ink : int; mutable parts : (int * int) list list }

type t = {
  mutable shapes : shape list;  (* the last first *)
  mutable color : int;
  mutable mode : mode;
  mutable last : (int * int) option;  (* the stroke's last point *)
  mutable corners : (int * int) list;  (* clicked, the last first *)
  (* the shapes drawn; of no size when they are to be drawn again *)
  mutable picture : Graphics.bitmap;
  (* the parts not yet in picture, with their ink, the last first *)
  mutable fresh : (int * (int * int) list) list;
}

(* The brush's square is twice that, in pixels. *)
let brush : int = 3

(* [sweep a b]: the brush's square moved from a to b, the hexagon around
 * the square at a and the square at b. *)
let sweep (a : int * int) (b : int * int) : (int * int) list =
  let a, b = if fst a <= fst b then (a, b) else (b, a) in
  let ax, ay = a in
  let bx, by = b in
  let h = brush in
  match () with
  | _ when ay <= by ->
      [ (ax - h, ay - h); (ax + h, ay - h); (bx + h, by - h);
        (bx + h, by + h); (bx - h, by + h); (ax - h, ay + h) ]
  | _ ->
      [ (ax - h, ay - h); (bx - h, by - h); (bx + h, by - h);
        (bx + h, by + h); (ax + h, ay + h); (ax - h, ay + h) ]

(* The part ps added to the shape s, and to what picture lacks. *)
let add (t : t) (s : shape) (ps : (int * int) list) : unit =
  s.parts <- ps :: s.parts;
  t.fresh <- (s.ink, ps) :: t.fresh

(* A new shape, of the part ps. *)
let start (t : t) (ps : (int * int) list) : unit =
  let s = { ink = t.color; parts = [] } in
  t.shapes <- s :: t.shapes;
  add t s ps

(* The part of a stroke from a to b. *)
let part (t : t) (a : int * int) (b : int * int) : (int * int) list =
  match t.mode with
  | Pencil -> [ a; b ]
  | Brush | Ends | Corners -> sweep a b

(* The brush or pencil at p: a stroke begun, or the last one taken on
 * to p. *)
let stroke (t : t) (p : int * int) : unit =
  match t.last, t.shapes with
  | Some q, s :: _ -> t.last <- Some p; add t s (part t q p)
  | _ -> t.last <- Some p; start t (part t p p)

(* Whether a drag draws. *)
let brushing (t : t) : bool =
  match t.mode with Brush | Pencil -> true | Ends | Corners -> false

(* The polygon of the corners clicked, filled when it has three. *)
let fill (t : t) : unit =
  if List.length t.corners >= 3 then start t (List.rev t.corners);
  t.corners <- []

(* Whether a click at a is on the corner b, give or take a few pixels. *)
let near (a : int * int) (b : int * int) : bool =
  abs (fst a - fst b) <= 5 && abs (snd a - snd b) <= 5

(* A click at p in the picture. *)
let press (t : t) (p : int * int) : unit =
  match t.mode, t.corners with
  | Brush, _ | Pencil, _ -> t.last <- None; stroke t p
  | Ends, [ a ] -> start t [ a; p ]; t.corners <- []
  | Ends, _ -> t.corners <- [ p ]
  | Corners, cs when List.length cs >= 3 && near p (List.hd (List.rev cs))
    -> fill t
  | Corners, cs -> t.corners <- p :: cs

(*****************************************************************************)
(* The tools *)
(*****************************************************************************)

type tool = Mode of mode | Undo | Clear

let tools : (string * tool) list =
  [ ("brush", Mode Brush); ("pencil", Mode Pencil); ("line", Mode Ends);
    ("polygon", Mode Corners); ("undo", Undo); ("clear", Clear) ]

(* What the tool waits for, said after the palette. *)
let hint (m : mode) : string =
  match m with
  | Brush -> "drag to paint"
  | Pencil -> "drag to draw"
  | Ends -> "click both ends"
  | Corners -> "click corners, then the first"

(* The picture drawn again, at the next paint. *)
let stale (t : t) : unit = t.picture <- Graphics.create 0 0

let choose (t : t) (tool : tool) : unit =
  t.corners <- [];
  t.last <- None;
  match tool with
  | Mode m -> t.mode <- m
  | Undo ->
      (match t.shapes with _ :: rest -> t.shapes <- rest | [] -> ());
      stale t
  | Clear -> t.shapes <- []; stale t

let chosen (t : t) (tool : tool) : bool =
  match tool with Mode m -> m = t.mode | Undo | Clear -> false

(* [placed x ts]: the tools' words from x on, each with its left side. *)
let rec placed (x : int) (ts : (string * tool) list)
    : (int * string * tool) list =
  match ts with
  | [] -> []
  | (name, tool) :: rest ->
      (x, name, tool) :: placed (x + Graphics.text_width name + 16) rest

(* The tool whose word is at x. *)
let rec tool_at (x : int) (ps : (int * string * tool) list) : tool option =
  match ps with
  | [] -> None
  | (left, name, tool) :: _
    when x >= left && x < left + Graphics.text_width name -> Some tool
  | _ :: rest -> tool_at x rest

(*****************************************************************************)
(* Its viewer *)
(*****************************************************************************)

let row : int = 24  (* the palette's height, then the tools' *)
let bar : int = 2 * row  (* above the picture *)
let swatch : int = 24  (* a colour's width in the palette *)

let palette : int list =
  [ Graphics.black; Graphics.red; Graphics.green; Graphics.blue;
    Graphics.yellow; Graphics.cyan; Graphics.magenta; Graphics.grey;
    Graphics.white ]

let figure (ps : (int * int) list) : Graphics.shape =
  match ps with
  | [ a; b ] -> Graphics.Line (fst a, snd a, fst b, snd b)
  | ps -> Graphics.Polygon ps

let put (b : Graphics.bitmap) (ink : int) (ps : (int * int) list) : unit =
  Graphics.draw b (Graphics.whole b) (Color ink) (figure ps)

(* [render t w h]: the picture brought up to date, w by h: drawn again
 * whole when it is not that size, else given its fresh parts. *)
let render (t : t) (w : int) (h : int) : unit =
  match () with
  | _ when t.picture.width <> w || t.picture.height <> h ->
      t.picture <- Graphics.create w h;
      Graphics.draw t.picture (Graphics.whole t.picture)
        (Color Graphics.white) (Box (Graphics.whole t.picture));
      List.rev t.shapes |> List.iter (fun (s : shape) ->
          List.rev s.parts |> List.iter (put t.picture s.ink));
      t.fresh <- []
  | _ ->
      List.rev t.fresh |> List.iter (fun f -> put t.picture (fst f) (snd f));
      t.fresh <- []

(* The corners ps moved by x y, from the picture's to the screen's. *)
let shift (x : int) (y : int) (ps : (int * int) list) : (int * int) list =
  ps |> List.map (fun p -> (x + fst p, y + snd p))

(* The palette and the hint, then the tools, the chosen one inverted. *)
let draw_bar (t : t) (b : Graphics.bitmap) (font : Font.t)
    (r : Graphics.rect) : unit =
  Graphics.draw b r (Color (Graphics.rgb 64 64 64)) (Box r);
  palette |> List.iteri (fun i c ->
      let k : Graphics.rect =
        { left = r.left + 4 + (i * swatch); top = r.top + 4;
          right = r.left + (i * swatch) + swatch; bottom = r.top + 20 }
      in
      Graphics.draw b r (Color c) (Box k);
      if c = t.color then Graphics.draw b r Invert (Frame k));
  Graphics.draw b r (Color Graphics.white)
    (Text (font, r.left + 8 + (List.length palette * swatch), r.top + 4,
           hint t.mode));
  placed (r.left + 8) tools |> List.iter (fun (x, name, tool) ->
      let y = r.top + row + 4 in
      Graphics.draw b r (Color Graphics.white) (Text (font, x, y, name));
      if chosen t tool then
        Graphics.draw b r Invert
          (Box { left = x - 4; top = y - 2;
                 right = x + Graphics.text_width name + 4;
                 bottom = y + Font.height + 2 }))

let draw (t : t) (b : Graphics.bitmap) (font : Font.t) (r : Graphics.rect)
    : unit =
  let x0 = r.left and y0 = r.top + bar in
  let canvas : Graphics.rect =
    { left = r.left; top = y0; right = r.right; bottom = r.bottom }
  in
  draw_bar t b font
    { left = r.left; top = r.top; right = r.right; bottom = y0 };
  render t (r.right - r.left) (r.bottom - y0);
  Graphics.copy t.picture b canvas;
  (* the corners clicked so far, joined *)
  let cs = shift x0 y0 t.corners in
  (match cs with
   | _ :: rest when rest <> [] ->
       List.map2 (fun a b -> [ a; b ]) (List.rev (List.tl (List.rev cs))) rest
       |> List.iter (fun ps ->
           Graphics.draw b canvas (Color t.color) (figure ps))
   | _ -> ());
  cs |> List.iter (fun p ->
      let x = fst p and y = snd p in
      Graphics.draw b canvas (Color t.color)
        (Box { left = x - 2; top = y - 2; right = x + 3; bottom = y + 3 }))

(* The left button pressed in the palette chooses a colour, on a tool's
 * word the tool, and in the picture does the tool's work; held, it
 * takes a stroke on. *)
let update (t : t) (e : Texts.event) : bool =
  match e with
  | Texts.Press (r, x, y) when y < r.top + row ->
      let i = (x - r.left - 4) / swatch in
      t.last <- None;
      if i >= 0 && i < List.length palette then t.color <- List.nth palette i;
      true
  | Texts.Press (r, x, y) when y < r.top + bar -> (
      match tool_at x (placed (r.left + 8) tools) with
      | Some tool -> choose t tool; true
      | None -> false)
  | Texts.Press (r, x, y) -> press t (x - r.left, y - r.top - bar); true
  | Texts.Drag (r, x, y) when brushing t && t.last <> None
                              && y >= r.top + bar ->
      stroke t (x - r.left, y - r.top - bar);
      true
  | Texts.Key '\n' -> fill t; true
  | Texts.Key 'u' -> choose t Undo; true
  | Texts.Key 'c' -> choose t Clear; true
  | Texts.Key _ | Texts.Drag _ | Texts.Tick -> false

(* The picture in a page is Edit.insert "Paint.element ()". *)
let element () : Texts.element =
  let t =
    { shapes = []; color = Graphics.black; mode = Brush; last = None;
      corners = []; picture = Graphics.create 0 0; fresh = [] }
  in
  { size = (520, 384); paint = draw t; update = update t }

(* [view env] opens a paint program's viewer. *)
let view (_ : Cap.t) : unit =
  ignore (Viewers.open_app "Paint" (element ()) Viewers.Left)
