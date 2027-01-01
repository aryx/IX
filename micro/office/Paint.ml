(*s: micro/office/Paint.ml *)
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
 *     frame    two clicks, opposite corners: its four sides, lines
 *     arrow    two clicks, its tail and its head: a line, and a
 *              triangle at the head
 *     text     a click, then the keys typed, until Return or a click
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
 * is its shapes, and kept nowhere: it goes when its pane closes. No
 * pixel is edited one by one, nothing is filled by a bucket, and the
 * colours are the palette's nine.
 *)

(*****************************************************************************)
(* The picture *)
(*****************************************************************************)

(*s: type [[Paint.mode]] *)
type mode = Brush | Pencil | Ends | Corners | Frames | Arrows | Label
(*e: type [[Paint.mode]] *)

(*s: type [[Paint.shape]] *)
(* A stroke, a line, a polygon, a frame or an arrow: a stroke's hexagons
 * or lines, the last first. A part of two points is a line, of more a
 * polygon. A text is its one point, its top left. *)
type shape = {
  ink : int;
  mutable parts : Graphics.point list list;
  mutable text : string;  (* "" but for a text *)
}
(*e: type [[Paint.shape]] *)

(*s: type [[Paint.t]] *)
type t = {
  mutable shapes : shape list;  (* the last first *)
  mutable color : int;
  mutable mode : mode;
  mutable last : Graphics.point option;  (* the stroke's last point *)
  mutable corners : Graphics.point list;  (* clicked, the last first *)
  (* the shapes drawn; of no size when they are to be drawn again *)
  mutable picture : Graphics.bitmap;
  (* the parts not yet in picture, with their ink, the last first *)
  mutable fresh : (int * Graphics.point list) list;
  mutable writing : shape option;  (* the text the keys go to *)
}
(*e: type [[Paint.t]] *)

(*s: constant [[Paint.brush]] *)
(* The brush's square is twice that, in pixels. *)
let brush : int = 3
(*e: constant [[Paint.brush]] *)

(*s: function [[Paint.sweep]] *)
(* [sweep a b]: the brush's square moved from a to b, the hexagon around
 * the square at a and the square at b. *)
let sweep (a : Graphics.point) (b : Graphics.point) : Graphics.point list =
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
(*e: function [[Paint.sweep]] *)

(*s: functions [[Paint]] adding a part *)
(* The part ps added to the shape s, and to what picture lacks. *)
let add (t : t) (s : shape) (ps : Graphics.point list) : unit =
  s.parts <- ps :: s.parts;
  t.fresh <- (s.ink, ps) :: t.fresh

(* A new shape, of the part ps. *)
let start (t : t) (ps : Graphics.point list) : unit =
  let s = { ink = t.color; parts = []; text = "" } in
  t.shapes <- s :: t.shapes;
  add t s ps
(*e: functions [[Paint]] adding a part *)

(*s: function [[Paint.part]] *)
(* The part of a stroke from a to b. *)
let part (t : t) (a : Graphics.point) (b : Graphics.point)
    : Graphics.point list =
  match t.mode with
  | Pencil -> [ a; b ]
  | Brush | Ends | Corners | Frames | Arrows | Label -> sweep a b
(*e: function [[Paint.part]] *)

(*s: function [[Paint.stroke]] *)
(* The brush or pencil at p: a stroke begun, or the last one taken on
 * to p. *)
let stroke (t : t) (p : Graphics.point) : unit =
  match t.last, t.shapes with
  | Some q, s :: _ -> t.last <- Some p; add t s (part t q p)
  | _ -> t.last <- Some p; start t (part t p p)
(*e: function [[Paint.stroke]] *)

(*s: function [[Paint.brushing]] *)
(* Whether a drag draws. *)
let brushing (t : t) : bool =
  match t.mode with
  | Brush | Pencil -> true
  | Ends | Corners | Frames | Arrows | Label -> false
(*e: function [[Paint.brushing]] *)

(*s: function [[Paint.fill]] *)
(* The polygon of the corners clicked, filled when it has three. *)
let fill (t : t) : unit =
  if List.length t.corners >= 3 then start t (List.rev t.corners);
  t.corners <- []
(*e: function [[Paint.fill]] *)

(*s: function [[Paint.near]] *)
(* Whether a click at a is on the corner b, give or take a few pixels. *)
let near (a : Graphics.point) (b : Graphics.point) : bool =
  abs (fst a - fst b) <= 5 && abs (snd a - snd b) <= 5
(*e: function [[Paint.near]] *)

(*s: function [[Paint.frame]] *)
(* The frame of the corners a and b: its four sides. *)
let frame (t : t) (a : Graphics.point) (b : Graphics.point) : unit =
  let c = (fst b, snd a) and d = (fst a, snd b) in
  start t [ a; c ];
  let s = List.hd t.shapes in
  add t s [ c; b ];
  add t s [ b; d ];
  add t s [ d; a ]
(*e: function [[Paint.frame]] *)

(*s: function [[Paint.isqrt]] *)
let rec isqrt (n : int) (x : int) : int =
  let y = (x + (n / x)) / 2 in
  if y >= x then x else isqrt n y
(*e: function [[Paint.isqrt]] *)

(*s: function [[Paint.arrow]] *)
(* The arrow from a to b: its line, and its head, a triangle 16 pixels
 * long, its sides along the line and across it (ux uy, then -uy ux). *)
let arrow (t : t) (a : Graphics.point) (b : Graphics.point) : unit =
  let dx = fst b - fst a and dy = snd b - snd a in
  let d = (dx * dx) + (dy * dy) + 1 in
  let n = max 1 (isqrt d d) in
  let ux = dx * 16 / n and uy = dy * 16 / n in
  let bx, by = b in
  start t [ a; b ];
  add t (List.hd t.shapes)
    [ b; (bx - ux - (uy / 2), by - uy + (ux / 2));
      (bx - ux + (uy / 2), by - uy - (ux / 2)) ]
(*e: function [[Paint.arrow]] *)

(*s: function [[Paint.write]] *)
(* The keys to the text being written; Return ends it. *)
let write (t : t) (s : shape) (k : char) : unit =
  let n = String.length s.text in
  match k with
  | '\n' -> t.writing <- None
  | _ when (k = '\008' || k = '\127') && n > 0 ->
      s.text <- String.sub s.text 0 (n - 1)
  | _ when Char.code k >= 32 && Char.code k < 127 ->
      s.text <- s.text ^ String.make 1 k
  | _ -> ()
(*e: function [[Paint.write]] *)

(*s: function [[Paint.press]] *)
(* A click at p in the picture. *)
let press (t : t) (p : Graphics.point) : unit =
  t.writing <- None;
  match t.mode, t.corners with
  | Brush, _ | Pencil, _ -> t.last <- None; stroke t p
  | Ends, [ a ] -> start t [ a; p ]; t.corners <- []
  | Frames, [ a ] -> frame t a p; t.corners <- []
  | Arrows, [ a ] -> arrow t a p; t.corners <- []
  | Ends, _ | Frames, _ | Arrows, _ -> t.corners <- [ p ]
  | Label, _ ->
      let s = { ink = t.color; parts = [ [ p ] ]; text = "" } in
      t.shapes <- s :: t.shapes;
      t.writing <- Some s
  | Corners, cs when List.length cs >= 3 && near p (List.hd (List.rev cs))
    -> fill t
  | Corners, cs -> t.corners <- p :: cs
(*e: function [[Paint.press]] *)

(*****************************************************************************)
(* The tools *)
(*****************************************************************************)

(*s: type [[Paint.tool]] *)
type tool = Mode of mode | Undo | Clear
(*e: type [[Paint.tool]] *)

(*s: constant [[Paint.tools]] *)
let tools : (string * tool) list =
  [ ("brush", Mode Brush); ("pencil", Mode Pencil); ("line", Mode Ends);
    ("polygon", Mode Corners); ("frame", Mode Frames); ("arrow", Mode Arrows);
    ("text", Mode Label); ("undo", Undo); ("clear", Clear) ]
(*e: constant [[Paint.tools]] *)

(*s: function [[Paint.hint]] *)
(* What the tool waits for, said after the palette. *)
let hint (m : mode) : string =
  match m with
  | Brush -> "drag to paint"
  | Pencil -> "drag to draw"
  | Ends -> "click both ends"
  | Corners -> "click corners, then the first"
  | Frames -> "click two corners"
  | Arrows -> "click its tail, then its head"
  | Label -> "click, then type"
(*e: function [[Paint.hint]] *)

(*s: function [[Paint.stale]] *)
(* The picture drawn again, at the next paint. *)
let stale (t : t) : unit = t.picture <- Graphics.create 0 0
(*e: function [[Paint.stale]] *)

(*s: function [[Paint.choose]] *)
let choose (t : t) (tool : tool) : unit =
  t.corners <- [];
  t.last <- None;
  t.writing <- None;
  match tool with
  | Mode m -> t.mode <- m
  | Undo ->
      (match t.shapes with _ :: rest -> t.shapes <- rest | [] -> ());
      stale t
  | Clear -> t.shapes <- []; stale t
(*e: function [[Paint.choose]] *)

(*s: function [[Paint.chosen]] *)
let chosen (t : t) (tool : tool) : bool =
  match tool with Mode m -> m = t.mode | Undo | Clear -> false
(*e: function [[Paint.chosen]] *)

(*s: function [[Paint.placed]] *)
(* [placed x ts]: the tools' words from x on, each with its left side. *)
let rec placed (x : int) (ts : (string * tool) list)
    : (int * string * tool) list =
  match ts with
  | [] -> []
  | (name, tool) :: rest ->
      (x, name, tool) :: placed (x + Graphics.text_width name + 16) rest
(*e: function [[Paint.placed]] *)

(*s: function [[Paint.tool_at]] *)
(* The tool whose word is at x. *)
let rec tool_at (x : int) (ps : (int * string * tool) list) : tool option =
  match ps with
  | [] -> None
  | (left, name, tool) :: _
    when x >= left && x < left + Graphics.text_width name -> Some tool
  | _ :: rest -> tool_at x rest
(*e: function [[Paint.tool_at]] *)

(*****************************************************************************)
(* Its pane *)
(*****************************************************************************)

(*s: constants [[Paint]] interface *)
let row : int = 24  (* the palette's height, then the tools' *)
let bar : int = 2 * row  (* above the picture *)
let swatch : int = 24  (* a colour's width in the palette *)

let palette : int list =
  [ Graphics.black; Graphics.red; Graphics.green; Graphics.blue;
    Graphics.yellow; Graphics.cyan; Graphics.magenta; Graphics.grey;
    Graphics.white ]
(*e: constants [[Paint]] interface *)

(*s: function [[Paint.figure]] *)
let figure (ps : Graphics.point list) : Graphics.shape =
  match ps with
  | [ a; b ] -> Graphics.Line (a, b)
  | ps -> Graphics.Polygon ps
(*e: function [[Paint.figure]] *)

(*s: function [[Paint.put]] *)
let put (b : Graphics.bitmap) (ink : int) (ps : Graphics.point list) : unit =
  Graphics.draw b (Graphics.whole b) (Color ink) (figure ps)
(*e: function [[Paint.put]] *)

(*s: function [[Paint.render]] *)
(* [render t font w h]: the picture brought up to date, w by h: drawn
 * again whole when it is not that size, else given its fresh parts. *)
let render (t : t) (font : Font.t) (w : int) (h : int) : unit =
  let b = t.picture in
  match () with
  | _ when b.width <> w || b.height <> h ->
      t.picture <- Graphics.create w h;
      let b = t.picture in
      Graphics.draw b (Graphics.whole b) (Color Graphics.white)
        (Box (Graphics.whole b));
      List.rev t.shapes |> List.iter (fun (s : shape) ->
          match s.parts with
          | [ [ (x, y) ] ] ->
              Graphics.draw b (Graphics.whole b) (Color s.ink)
                (Text (font, (x, y), s.text))
          | _ -> List.rev s.parts |> List.iter (put b s.ink));
      t.fresh <- []
  | _ ->
      List.rev t.fresh |> List.iter (fun f -> put t.picture (fst f) (snd f));
      t.fresh <- []
(*e: function [[Paint.render]] *)

(*s: function [[Paint.shift]] *)
(* The corners ps moved by x y, from the picture's to the screen's. *)
let shift (x : int) (y : int) (ps : Graphics.point list)
    : Graphics.point list =
  ps |> List.map (fun p -> (x + fst p, y + snd p))
(*e: function [[Paint.shift]] *)

(*s: function [[Paint.draw_bar]] *)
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
    (Text (font, (r.left + 8 + (List.length palette * swatch), r.top + 4),
           hint t.mode));
  placed (r.left + 8) tools |> List.iter (fun (x, name, tool) ->
      let y = r.top + row + 4 in
      Graphics.draw b r (Color Graphics.white) (Text (font, (x, y), name));
      if chosen t tool then
        Graphics.draw b r Invert
          (Box { left = x - 4; top = y - 2;
                 right = x + Graphics.text_width name + 4;
                 bottom = y + Font.height + 2 }))
(*e: function [[Paint.draw_bar]] *)

(*s: function [[Paint.draw]] *)
let draw (t : t) (b : Graphics.bitmap) (font : Font.t) (r : Graphics.rect)
    : unit =
  let x0 = r.left and y0 = r.top + bar in
  let canvas : Graphics.rect =
    { left = r.left; top = y0; right = r.right; bottom = r.bottom }
  in
  draw_bar t b font
    { left = r.left; top = r.top; right = r.right; bottom = y0 };
  render t font (r.right - r.left) (r.bottom - y0);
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
(*e: function [[Paint.draw]] *)

(*s: function [[Paint.update]] *)
(* The left button pressed in the palette chooses a colour, on a tool's
 * word the tool, and in the picture does the tool's work; held, it
 * takes a stroke on. *)
let update (t : t) (e : UI.event) : bool =
  match e with
  | UI.Press (r, x, y) when y < r.top + row ->
      let i = (x - r.left - 4) / swatch in
      t.last <- None;
      if i >= 0 && i < List.length palette then t.color <- List.nth palette i;
      true
  | UI.Press (r, x, y) when y < r.top + bar -> (
      match tool_at x (placed (r.left + 8) tools) with
      | Some tool -> choose t tool; true
      | None -> false)
  | UI.Press (r, x, y) -> press t (x - r.left, y - r.top - bar); true
  | UI.Drag (r, x, y) when brushing t && t.last <> None
                              && y >= r.top + bar ->
      stroke t (x - r.left, y - r.top - bar);
      true
  | UI.Key k when t.writing <> None ->
      (match t.writing with Some s -> write t s k | None -> ());
      stale t;
      true
  | UI.Key '\n' -> fill t; true
  | UI.Key 'u' -> choose t Undo; true
  | UI.Key 'c' -> choose t Clear; true
  | UI.Key _ | UI.Release _ | UI.Drag _ | UI.Tick -> false
(*e: function [[Paint.update]] *)

(*s: functions [[Paint]] element and view *)
(* The picture in a page is Edit.insert "Paint.element ()". *)
let element () : UI.element =
  let t =
    { shapes = []; color = Graphics.black; mode = Brush; last = None;
      corners = []; picture = Graphics.create 0 0; fresh = [];
      writing = None }
  in
  { size = (520, 384); paint = draw t; update = update t }

(* [view env] opens a paint program's pane. *)
let view (_ : Cap.t) : unit =
  ignore (Panes.open_app "Paint" (element ()) Panes.Left)
(*e: functions [[Paint]] element and view *)
(*e: micro/office/Paint.ml *)
