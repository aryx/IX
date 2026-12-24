(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The paint program: strokes of a brush or a pencil dragged with the
 * left button, and polygons clicked corner by corner, in a colour of the
 * palette at the top. A brush's stroke is its square swept from each
 * point of the mouse to the next, a hexagon each (Graphics' Polygon), so
 * that a fast drag leaves no gaps; a pencil's is a Graphics' Line, a
 * pixel wide, from each point to the next. A polygon may cross itself,
 * where the even-odd rule leaves holes: a star of five points has its
 * centre empty.
 *
 *     Paint.view env
 *
 * Keys: b the brush, l the pencil, p a polygon (Return fills the
 * corners clicked), u undoes the last stroke or polygon, c clears.
 *
 * dropped:
 * Against t-IX's paint (TinyOffice's Paint): its picture of fat pixels,
 * kept as letters in an office page and saved with it. u-IX's picture
 * is its shapes, drawn again at each paint, and kept nowhere: it goes
 * when its viewer closes. No pixel is edited one by one, nothing is
 * filled by a bucket, and the colours are the palette's nine.
 *)

(*****************************************************************************)
(* The picture *)
(*****************************************************************************)

type mode = Brush | Pencil | Corners

(* A stroke, or a polygon: a stroke's hexagons or lines, the last
 * first. A part of two points is a line, of more a polygon. *)
type shape = { ink : int; mutable parts : (int * int) list list }

type t = {
  mutable shapes : shape list;  (* the last first *)
  mutable color : int;
  mutable mode : mode;
  mutable last : (int * int) option;  (* the brush's last point *)
  mutable corners : (int * int) list;  (* clicked, the last first *)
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

(* The part of a stroke from a to b. *)
let part (t : t) (a : int * int) (b : int * int) : (int * int) list =
  match t.mode with Pencil -> [ a; b ] | Brush | Corners -> sweep a b

(* The brush or pencil at p: a stroke begun, or the last one taken on
 * to p. *)
let stroke (t : t) (p : int * int) : unit =
  match t.last with
  | Some q -> (
      t.last <- Some p;
      match t.shapes with
      | s :: _ -> s.parts <- part t q p :: s.parts
      | [] -> ())
  | None ->
      t.last <- Some p;
      t.shapes <- { ink = t.color; parts = [ part t p p ] } :: t.shapes

(* Whether a drag draws. *)
let brushing (t : t) : bool =
  match t.mode with Brush | Pencil -> true | Corners -> false

(* The polygon of the corners clicked, filled when it has three. *)
let fill (t : t) : unit =
  if List.length t.corners >= 3 then
    t.shapes <- { ink = t.color; parts = [ List.rev t.corners ] }
                :: t.shapes;
  t.corners <- []

(*****************************************************************************)
(* Its viewer *)
(*****************************************************************************)

let bar : int = 24  (* the palette's height, above the picture *)
let swatch : int = 24  (* a colour's width in the palette *)

let palette : int list =
  [ Graphics.black; Graphics.red; Graphics.green; Graphics.blue;
    Graphics.yellow; Graphics.cyan; Graphics.magenta; Graphics.grey;
    Graphics.white ]

(* The part ps, moved by x y from the picture's to the screen's. *)
let figure (x : int) (y : int) (ps : (int * int) list) : Graphics.shape =
  match ps |> List.map (fun p -> (x + fst p, y + snd p)) with
  | [ a; b ] -> Graphics.Line (fst a, snd a, fst b, snd b)
  | ps -> Graphics.Polygon ps

let draw (t : t) (b : Graphics.bitmap) (font : Font.t) (r : Graphics.rect)
    : unit =
  let x0 = r.left and y0 = r.top + bar in
  let canvas : Graphics.rect =
    { left = r.left; top = y0; right = r.right; bottom = r.bottom }
  in
  Graphics.draw b r (Color (Graphics.rgb 64 64 64)) (Box r);
  Graphics.draw b r (Color Graphics.white) (Box canvas);
  palette |> List.iteri (fun i c ->
      let k : Graphics.rect =
        { left = r.left + 4 + (i * swatch); top = r.top + 4;
          right = r.left + (i * swatch) + swatch; bottom = r.top + 20 }
      in
      Graphics.draw b r (Color c) (Box k);
      if c = t.color then Graphics.draw b r Invert (Frame k));
  Graphics.draw b r (Color Graphics.white)
    (Text (font, r.left + 8 + (List.length palette * swatch), r.top + 4,
           (match t.mode with
            | Brush -> "brush"
            | Pencil -> "pencil"
            | Corners -> "polygon")
           ^ ": b l p, Return fills, u undo, c clear"));
  List.rev t.shapes |> List.iter (fun (s : shape) ->
      s.parts |> List.iter (fun ps ->
          Graphics.draw b canvas (Color s.ink) (figure x0 y0 ps)));
  t.corners |> List.iter (fun p ->
      let x = x0 + fst p and y = y0 + snd p in
      Graphics.draw b canvas (Color t.color)
        (Box { left = x - 2; top = y - 2; right = x + 3; bottom = y + 3 }))

(* The left button pressed in the palette chooses a colour, and in the
 * picture begins a stroke or adds a corner; held, it takes the stroke
 * on. Return fills the corners clicked. *)
let update (t : t) (e : Texts.event) : bool =
  match e with
  | Texts.Press (r, x, y) when y < r.top + bar ->
      let i = (x - r.left - 4) / swatch in
      t.last <- None;
      if i >= 0 && i < List.length palette then t.color <- List.nth palette i;
      true
  | Texts.Press (r, x, y) when brushing t ->
      t.last <- None;
      stroke t (x - r.left, y - r.top - bar);
      true
  | Texts.Press (r, x, y) ->
      t.corners <- (x - r.left, y - r.top - bar) :: t.corners;
      true
  | Texts.Drag (r, x, y) when brushing t && t.last <> None
                              && y >= r.top + bar ->
      stroke t (x - r.left, y - r.top - bar);
      true
  | Texts.Key 'b' -> t.mode <- Brush; t.corners <- []; true
  | Texts.Key 'l' -> t.mode <- Pencil; t.corners <- []; true
  | Texts.Key 'p' -> t.mode <- Corners; t.corners <- []; true
  | Texts.Key '\n' -> fill t; true
  | Texts.Key 'u' ->
      (match t.shapes with _ :: rest -> t.shapes <- rest | [] -> ());
      true
  | Texts.Key 'c' -> t.shapes <- []; t.corners <- []; true
  | Texts.Key _ | Texts.Drag _ | Texts.Tick -> false

(* The picture in a page is Edit.insert "Paint.element ()". *)
let element () : Texts.element =
  let t =
    { shapes = []; color = Graphics.black; mode = Brush; last = None;
      corners = [] }
  in
  { size = (520, 360); paint = draw t; update = update t }

(* [view env] opens a paint program's viewer. *)
let view (_ : Cap.t) : unit =
  ignore (Viewers.open_app "Paint" (element ()) Viewers.Left)
