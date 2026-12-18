(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* The platform that asks the draw device for each shape, on Plan 9
 * (mini-9pi, in a window of mini-rio's or on the bare screen;
 * docs/plans/done/plan_playground.md, stage 3). It is the playground's
 * native platform, with Plan 9's draw device in place of Cairo.
 *
 * A frame is a list of messages: a rectangle to fill, a polygon, an
 * ellipse, the strokes of a word's letters as lines. The kernel has the
 * pixels and does the drawing; the program computes none. The other
 * platform (../software) computes them all and gives the device a
 * picture.
 *
 *     the view's shapes
 *       | each shape's place: its moves, turns and scales, those of the
 *       | groups it is in (Affine), then the window's
 *       v
 *     points on the window, whole numbers
 *       | Draw.fill, fillpoly, fillellipse, poly: a message each
 *       v
 *     an image of the kernel's, off the screen (the frame is not seen
 *       | half drawn)
 *       v  Draw.draw: one copy
 *     the window
 *
 * Two things the device does not do, and so they are not here. First,
 * an edge is not smoothed: a pixel is in a shape or it is not (but a
 * letter's edge is smoothed, below, because the software renderer's
 * mask is given to the device). Second, the device neither scales nor
 * turns a picture, so a Bitmap's pixels are made here, at the size
 * shown, and given to the device once (below, A picture); an Image, a
 * picture by its file's name, is drawn as its box, in grey.
 * A shape that fades is drawn through its colour's opacity, which the
 * device knows.
 *
 * The loop is Plan9_loop's. *)

(* where the program draws: the window, the picture's square in it (or
 * all of the window: the flag window), the image the frame is drawn in
 * before it is shown, the colours made so far (each an image of one
 * pixel, repeated: by its red, green, blue and opacity), and the last
 * frame's shapes *)
type window = {
  view : Display.image;
  at : Rectangle.t;
  back : Display.image;
  width : int;
  height : int;
  scale : float;
  (* ix: the program's units are pixels (the flag window), not the
   * square's 1000 *)
  in_pixels : bool;
  colors : (int, Display.image) Hashtbl.t;
  recent : int array;
  inks : Display.image option array;
  written : (string, Affine.t * Point.t list list * int) Hashtbl.t;
  mutable last : Playground.shape list option;
  (* the last pictures shown, each an image of the kernel's *)
  mutable pictures : picture list;
  (* ix: the image a Pixels' picture is loaded into each frame, and the
   * bytes made for it (pixels_image) *)
  mutable indexed : (Display.image * Bytes.t) option;
  (* ix: does the device draw a picture k times larger (Draw.scale),
   * asked once *)
  mutable kernel_scale : bool option;
  (* the letters drawn so far, each an image of the kernel's (Letters) *)
  letters : (letter, (Display.image * Shape_render_software.mask) option) Hashtbl.t;
  (* what changed since the last frame (Redraw's accounting), and the
   * box being drawn again (None: all of the picture) *)
  redraw : Redraw.t;
  mutable inside : Rectangle.t option;
}

(* a letter in a look, at a size, by a transform's turn and scale *)
and letter = string * float * bool * bool * float * float * float * float

(* a Bitmap's picture as it was last shown: which (the value itself),
 * through which transform, less its place; and the kernel's image of
 * it at that size, or none: one the device is not given (see picture,
 * below) *)
and picture = { pixels : Rgba_image.t; a : float; b : float; c : float; d : float; image : Display.image option }

(* The meter (the flag stats=on, with the loop's): of a frame's showing,
 * the messages made here and the device's time for them, in three
 * parts: the picture made white (or its background drawn), the shapes,
 * the picture copied to the window. The messages are kept until a
 * part's end (Display.hold), then flushed: the device does that part
 * alone, timed (with stats=off one flush a frame). And the letters
 * drawn, a message each. *)
let stats = ref false
let m_messages = ref 0. and m_device = Array.make 3 0.
let m_frames = ref 0 and m_letters = ref 0
let meter (shapes : int) : unit =
  incr m_frames;
  if !m_frames = 40 then begin
    let ms (t : float) = t *. 25. in
    let d = m_device in
    prerr_string
      (Printf.sprintf
         "  the showing: %d shapes, %d letters, messages %.0f ms, the device %.0f ms\n\
         \    (white %.0f, shapes %.0f, copy %.0f) each\n"
         shapes (!m_letters / 40) (ms !m_messages) (ms (d.(0) +. d.(1) +. d.(2)))
         (ms d.(0)) (ms d.(1)) (ms d.(2)));
    flush stderr;
    m_messages := 0.; Array.fill m_device 0 3 0.; m_frames := 0; m_letters := 0
  end

(* a part of a frame's showing ends (stats=on): its messages flushed,
 * the time to make them and the device's for them counted *)
let clock = ref 0.
(* the time, set by run_app from its Cap.clock (0 before) *)
let now : (unit -> float) ref = ref (fun () -> 0.)
let part (display : Display.t) (i : int) : unit =
  if !stats then begin
    let t = !now () in
    m_messages := !m_messages +. (t -. !clock);
    Display.flush display;
    let t' = !now () in
    m_device.(i) <- m_device.(i) +. (t' -. t);
    clock := t'
  end

(* the square's side, at most (the flag size=480; 0: the window's): a
 * shape's cost in the device is its pixels', and a game whose whole
 * picture turns is half as fast on a screen of 1024 by 768 as it was on
 * 640 by 480 (the author's Pi1, 2026-10-09: "cameltry now is at
 * 11fps", where it was 22) *)
let side = ref 0

(* the flag window without a size (Session.window, as SDL's
 * platform): the program's screen is all of the window, a unit a
 * pixel, where it is otherwise a square of 1000 units. A page of mini-page's is then drawn at the
 * pixels it is shown, not drawn for 1000 and made smaller here, each
 * pixel from four (draw_pixels: a new page's 200 ms under QEMU, and
 * its letters blurred) *)
let follows = ref false

(* ix: the flag window=WxH (docs/plans/done/plan_playground_framebuffer.md,
 * F4): the program's screen that size, a unit a pixel, centred, when
 * the window has the room; else all of the window, as the flag window
 * alone. The size it starts at, as on SDL: a
 * window made again (another size, in rio) follows the window.
 * mini-doom's scale=3 is 960 by 600 on a screen of 1024 by 768, where
 * the square of 768 made it 768 by 480, blended. *)
let sized : (int * int) option ref = ref None

let window (display : Display.t) : window =
  let view = Display.screen display in
  Display.hold display !stats;
  let w = Rectangle.dx view.r and h = Rectangle.dy view.r in
  let n = max 1 (min w h) in
  let n = if !side > 0 then min n !side else n in
  let in_pixels, width, height =
    match !sized with
    | Some (sw, sh) when sw <= w && sh <= h -> sized := None; (true, sw, sh)
    | _ -> if !follows then (true, max 1 w, max 1 h) else (false, n, n) in
  let scale = if in_pixels then 1. else float n /. Playground.default_width in
  let x = view.r.min.x + ((w - width) / 2)
  and y = view.r.min.y + ((h - height) / 2) in
  let white = Display.color display Display.white in
  Draw.fill view view.r white;
  Display.free white;
  { view; at = Rectangle.v x y (x + width) (y + height); width; height; scale; in_pixels;
    (* (the screen's format: showing it is a copy) *)
    back =
      Display.alloc display (Rectangle.v 0 0 width height) (Display.format display)
        ~repl:false Display.white;
    colors = Hashtbl.create 64; recent = Array.make 256 (-1); inks = Array.make 256 None; written = Hashtbl.create 16; last = None; pictures = []; indexed = None; kernel_scale = None; letters = Hashtbl.create 512;
    redraw = Redraw.create ~width ~height ~scale Shape_render_software.default_options;
    inside = None }

(* What a shape costs here is counted in the plan
 * (docs/plans/plan_playground_speed.md): by mini-ml's code on arm a
 * frame of 230 rectangles was 7 million instructions before the device
 * had drawn anything, a third of them in what follows; so the common
 * cases have a short way, the general one kept beside it (old:). *)
let fast = ref true

(* a colour's red, green and blue (Hex "#cc0000", or Rgb) *)
let hex_digit (c : char) : int =
  if c >= '0' && c <= '9' then Char.code c - 48
  else if c >= 'a' && c <= 'f' then Char.code c - 87
  else if c >= 'A' && c <= 'F' then Char.code c - 55
  else -1
let rgb_of_color (color : Color.t) : int * int * int =
  match color with
  | Rgb (r, g, b) -> (r, g, b)
  | Hex s when String.length s = 7 && s.[0] = '#' ->
      let pair (i : int) : int = (hex_digit (String.unsafe_get s i) * 16) + hex_digit (String.unsafe_get s (i + 1)) in
      let r = pair 1 and g = pair 3 and b = pair 5 in
      (* (old, for all: a string made and read, 3,000 instructions) *)
      if !fast && r >= 0 && g >= 0 && b >= 0 then (r, g, b)
      else
        let n = int_of_string ("0x" ^ String.sub s 1 6) in
        ((n lsr 16) land 0xFF, (n lsr 8) land 0xFF, n land 0xFF)
  | Hex s -> failwith ("wrong color format: " ^ s)

(* the image to draw with: the colour, as opaque as alpha says (the
 * device wants a colour's red, green and blue already multiplied by
 * its opacity) *)
let ink (win : window) ((r, g, b) : int * int * int) (alpha : float) : Display.image =
  let a = max 0 (min 255 (int_of_float ((alpha *. 255.) +. 0.5))) in
  let key = (((((r lsl 8) lor g) lsl 8) lor b) * 256) + a in
  (* (asked for a moment ago: found without the table, whose hash is a
   * call of the runtime; 256 places, a colour's by its bits) *)
  let slot = (key lxor (key lsr 9) lxor (key lsr 17)) land 255 in
  match if !fast && Array.unsafe_get win.recent slot = key then Array.unsafe_get win.inks slot else None with
  | Some i -> i
  | None ->
  let i =
  match Hashtbl.find_opt win.colors key with
  | Some i -> i
  | None ->
      (* (a game that shades by distance has hundreds: they are let go when too many) *)
      if Hashtbl.length win.colors >= 1024 then begin
        Hashtbl.iter (fun (_ : int) (i : Display.image) -> Display.free i) win.colors;
        Hashtbl.reset win.colors;
        Array.fill win.recent 0 256 (-1)
      end;
      let m (v : int) : int = ((v * a) + 127) / 255 in
      let i = Display.color win.back.display { Display.red = m r; green = m g; blue = m b; alpha = a } in
      Hashtbl.replace win.colors key i;
      i in
  win.recent.(slot) <- key;
  win.inks.(slot) <- Some i;
  i

let round (v : float) : int = int_of_float (Float.floor (v +. 0.5))
let pt ((x, y) : float * float) : Point.t = Point.v (round x) (round y)

(* Is r in the box drawn again (show, below)? A message for a shape
 * outside it is not sent: the device would draw none of it. *)
let shown (win : window) (r : Rectangle.t) : bool =
  match win.inside with
  | None -> true
  | Some b -> r.min.x < b.max.x && b.min.x < r.max.x && r.min.y < b.max.y && b.min.y < r.max.y
(* the same for points, and n pixels around each (all is shown: their
 * box not computed) *)
let shown_points (win : window) (ps : Point.t list) (n : int) : bool =
  win.inside = None
  || shown win
       (List.fold_left
          (fun (r : Rectangle.t) (p : Point.t) ->
            Rectangle.v (min r.min.x (p.x - n)) (min r.min.y (p.y - n)) (max r.max.x (p.x + n + 1)) (max r.max.y (p.y + n + 1)))
          (Rectangle.v max_int max_int min_int min_int) ps)

(* a shape's own scale, then its turn, then its move (Shape_render_software's) *)
let shape_transform (shape : Playground.shape) : Affine.t =
  Affine.compose (Affine.translate shape.x shape.y) (Affine.compose (Affine.rotate_degrees shape.angle) (Affine.scale shape.scale shape.scale))

(* is m only moves and scales along the axes: a rectangle stays one *)
let upright (m : Affine.t) : bool = Float.abs m.b < 1e-9 && Float.abs m.c < 1e-9
(* by how much m scales lengths *)
let length_scale (m : Affine.t) : float = sqrt (Float.abs ((m.a *. m.d) -. (m.b *. m.c)))

let rectangle_corners (w : float) (h : float) : (float * float) list =
  let x = w /. 2. and y = h /. 2. in
  [ (-.x, y); (x, y); (x, -.y); (-.x, -.y) ]

let polygon (win : window) (m : Affine.t) (corners : (float * float) list) (src : Display.image) : unit =
  let ps = List.map (fun (p : float * float) -> pt (Affine.apply m p)) corners in
  if shown_points win ps 1 then Draw.fillpoly win.back ps src

(* an upright rectangle's pixels *)
let box (m : Affine.t) (w : float) (h : float) : Rectangle.t =
  (* its two corners: a fill, the device's fastest *)
  (* (no turn at all: an x is m.a times it, moved, the product with
   * m.c being 0; 4 products for 8) *)
  let (x0, y0), (x1, y1) =
    if !fast && m.b = 0. && m.c = 0. then
      let hw = w /. 2. and hh = h /. 2. in
      (((m.a *. -.hw) +. m.tx, (m.d *. hh) +. m.ty), ((m.a *. hw) +. m.tx, (m.d *. -.hh) +. m.ty))
    else (Affine.apply m (-.w /. 2., h /. 2.), Affine.apply m (w /. 2., -.h /. 2.)) in
  (* (the least of two rounded is the least rounded: whole numbers
   * compared, where Float.min is a function, of 360 instructions.
   * old: Rectangle.v (round (Float.min x0 x1)) (round (Float.min y0 y1)) (round (Float.max x0 x1)) (round (Float.max y0 y1))) *)
  let x0 = round x0 and y0 = round y0 and x1 = round x1 and y1 = round y1 in
  Rectangle.v (if x0 < x1 then x0 else x1) (if y0 < y1 then y0 else y1) (if x0 < x1 then x1 else x0) (if y0 < y1 then y1 else y0)

(* under this many pixels across, a rectangle is a line *)
let thin = 1.5

(* A rectangle thinner than a pixel and a half is a line one pixel wide,
 * along its middle: a program draws a line as a thin rectangle turned
 * to its angle (a letter's stroke by TinyOffice's Stroke_text, a
 * sixteenth of the letter's size across; Gui's Segment), and the
 * device fills a polygon where a pixel's middle is in it, nowhere for
 * most of one that thin: on mini-9pi "the first" read "lne li~st"
 * (docs/plans/bugs/ix.md). An upright one whose two sides round to the
 * same pixel was no pixel either (a t's bar): it is one pixel wide.
 * And a line is the device's shorter work: two points for a
 * polygon's four, no edges sorted to fill between.
 * old: if upright m then Draw.draw win.back (box m w h) src None Point.zero
 *      else polygon win m (rectangle_corners w h) src *)
let rectangle (win : window) (m : Affine.t) (w : float) (h : float) (src : Display.image) : unit =
  if upright m then begin
    let r = box m w h in
    let r = if r.max.x = r.min.x && w > 0. then Rectangle.v r.min.x r.min.y (r.min.x + 1) r.max.y else r in
    let r = if r.max.y = r.min.y && h > 0. then Rectangle.v r.min.x r.min.y r.max.x (r.min.y + 1) else r in
    if shown win r then Draw.draw win.back r src None Point.zero
  end
  else if (if w < h then w else h) *. length_scale m < thin then begin
    (* (the middles of its two short sides) *)
    let p0, p1 = if w >= h then ((-.w /. 2., 0.), (w /. 2., 0.)) else ((0., -.h /. 2.), (0., h /. 2.)) in
    let p0 = pt (Affine.apply m p0) and p1 = pt (Affine.apply m p1) in
    if shown_points win [ p0; p1 ] 1 then Draw.line win.back p0 p1 0 src
  end
  else polygon win m (rectangle_corners w h) src

let ellipse (win : window) (m : Affine.t) (rx : float) (ry : float) (src : Display.image) : unit =
  if upright m then begin
    let c = pt (Affine.apply m (0., 0.)) and a = round (Float.abs m.a *. rx) and b = round (Float.abs m.d *. ry) in
    if shown win (Rectangle.v (c.x - a - 1) (c.y - b - 1) (c.x + a + 2) (c.y + b + 2)) then Draw.fillellipse win.back c a b src
  end
  else begin
    (* turned: its outline as a polygon, as many sides as its size asks *)
    let segments = Circle.segments_for_radius (Float.max rx ry *. length_scale m) in
    polygon win m (Circle.ellipse_points ~rx ~ry ~segments) src
  end

(* Words: the font of strokes (Hershey), each stroke a line through its
 * points, as wide as the pen at this size *)
(* (a word at the place it was last drawn, a score or the frames a
 * second: its strokes' points are kept, where each was a letter's
 * strokes found and every point moved, each frame) *)
(* (and Plan 9's own letters, the default font's (Font: a bitmap, 9 by
 * 15 pixels a letter), for a word that is upright and whose size here
 * is about theirs: a bitmap is not scaled. The author, 2026-10-08, of
 * mini-drscheme on his Pi1: "the text is hard to read; would it be
 * possible to reuse the font from plan9 instead of hershey thing?". A
 * letter is then one message, where it was a line for each of its
 * strokes. On a screen of 1024 by 768 a program's square is 768 pixels:
 * mini-drscheme's letters are 12 there and its cell 8 by 15, the font's;
 * in a small window they are the strokes again ("I guess we need to
 * default to hershey if the word requested need scaling?": yes). And a
 * word of several letters only if the font's is no wider than the
 * strokes' by a tenth: a program gave it the room the strokes take (a
 * button's name, a status line), and Plan 9's letters, all 9 wide, are
 * often wider; a letter alone was given a cell by a program that lays
 * its text out itself. The flag font=hershey: the strokes always.) *)
let bitmap = ref true
let font : Font.t option ref = ref None
let smallest = 11. and largest = 16.

(* the font, when a word is drawn with it *)
let font_of (win : window) (m : Affine.t) (str : string) : Font.t option =
  let size = Playground.words_font_size *. length_scale m in
  let fits (f : Font.t) : bool =
    String.length str = 1
    || float (Font.width f str) <= 1.1 *. snd (Glyph_unicode.layout str) *. size /. Hershey.units_per_em in
  let f = if !bitmap && upright m && size >= smallest && size <= largest then
      Some (match !font with Some f -> f | None -> let f = Font.default win.back.display in font := Some f; f)
    else None in
  match f with Some f when fits f -> Some f | _ -> None

(* its pixels then: centred where the strokes are, on the shape's place *)
let font_box (f : Font.t) (m : Affine.t) (str : string) : Rectangle.t =
  let c = pt (Affine.apply m (0., 0.)) in
  let x = c.x - (Font.width f str / 2) and y = c.y - (Font.height f / 2) in
  Rectangle.v x y (x + Font.width f str) (y + Font.height f)

let words (win : window) (m : Affine.t) (str : string) (src : Display.image) : unit =
  match font_of win m str with
  | Some f ->
      let r = font_box f m str in
      if shown win r then ignore (Font.string win.back r.min src f str)
  | None ->
  let strokes, thick =
    match if !fast then Hashtbl.find_opt win.written str else None with
    | Some (m', strokes, thick) when m' = m -> (strokes, thick)
    | _ ->
        let at = m in
        let strokes, width = Glyph_unicode.layout str in
        let s = Playground.words_font_size /. Hershey.units_per_em in
        let m = Affine.compose m (Affine.compose (Affine.scale s (-.s)) (Affine.translate (-.width /. 2.) 0.)) in
        let pen = Hershey.units_per_em /. 12. *. length_scale m in
        let thick = max 0 (round ((pen -. 1.) /. 2.)) in
        let strokes = List.map (fun (stroke : (float * float) list) -> List.map (fun (p : float * float) -> pt (Affine.apply m p)) stroke) strokes in
        if Hashtbl.length win.written >= 64 then Hashtbl.reset win.written;
        Hashtbl.replace win.written str (at, strokes, thick);
        (strokes, thick) in
  List.iter (fun (stroke : Point.t list) -> if shown_points win stroke (thick + 1) then Draw.poly win.back stroke thick src) strokes

(* A shape not turned: m, then its move and its scale, written out
 * (the same numbers as the three products below give, a turn of 0
 * being 1s and 0s: 8 products for 36, and no sine); one neither moved
 * nor scaled, a group most often: m. *)
let placed (m : Affine.t) (s : Playground.shape) : Affine.t =
  if !fast && s.angle = 0. then
    if s.x = 0. && s.y = 0. && s.scale = 1. then m
    else
      let k = s.scale in
      { Affine.a = m.a *. k; b = m.b *. k; c = m.c *. k; d = m.d *. k;
        tx = (m.a *. s.x) +. (m.c *. s.y) +. m.tx; ty = (m.b *. s.x) +. (m.d *. s.y) +. m.ty }
  else Affine.compose m (shape_transform s)

(* A picture (docs/plans/done/plan_pdf.md, C2; plan_office.md, stage 7d).
 * The device copies an image, it neither scales nor turns one. So a
 * Bitmap's pixels are made here, at the size and the turn it is shown
 * (Shape_render_software's, in a Framebuffer the size of its box on
 * the window, whose bytes are the device's format), given to the
 * device once, and kept there: a frame is then one copy from one of
 * the kernel's images to another, wherever the picture is moved. The
 * last few are kept (a page of mini-page's is megabytes).
 *
 * Only a picture that fills its box, upright or turned by quarters; a
 * picture with transparent pixels is given with its opacities (below).
 *
 * The last few are kept, four at least, and more while they are small:
 * mini-maps' window is twenty tiles of 65,536 pixels, each given again at
 * each frame if only four stayed.
 * old: let kept_pictures = 4, whatever their size *)
let kept_pictures = 4
let kept_pixels = 3_000_000

let picture (win : window) (m : Affine.t) (w : float) (h : float) (img : Rgba_image.t) : Display.image option =
  let same (p : picture) : bool = p.pixels == img && p.a = m.a && p.b = m.b && p.c = m.c && p.d = m.d in
  match List.find_opt same win.pictures with
  | Some p -> p.image
  | None ->
      let near0 (v : float) : bool = Float.abs v < 1e-9 in
      let fills = (near0 m.b && near0 m.c) || (near0 m.a && near0 m.d) in
      let opaque = ref true in
      for i = 0 to (img.width * img.height) - 1 do
        if Bytes.get img.rgba ((4 * i) + 3) <> '\255' then opaque := false
      done;
      let image =
        if not fills then None
        else begin
          (* its box's size, whatever its place: the transform without it *)
          let (x0, y0), (x1, y1) = (Affine.apply m (-.w /. 2., h /. 2.), Affine.apply m (w /. 2., -.h /. 2.)) in
          let bw = max 1 (round (Float.abs (x1 -. x0))) and bh = max 1 (round (Float.abs (y1 -. y0))) in
          (* the picture's centre at the box's, over black *)
          let drawn (img : Rgba_image.t) : Framebuffer.t =
            let fb = Framebuffer.create ~width:bw ~height:bh in
            Framebuffer.clear fb ~rgb:0;
            Shape_render_software.draw_pixels fb { m with tx = float bw /. 2.; ty = float bh /. 2. } ~w ~h img ~alpha:1.;
            fb in
          let fb = drawn img in
          (* one with transparent pixels: its opacities given too, as
           * Plan 9's alpha (a8r8g8b8), and the device draws it over
           * what is there (src + dst (1 - alpha), Memdraw's); drawn
           * over black its colours are already times its opacity, as
           * the device's alpha wants, and the opacity itself is the
           * picture drawn white over black. old: a grey box, as an
           * Image's (a Wikipedia article's thumbnails, all of them) *)
          if not !opaque then begin
            let white = Bytes.copy img.rgba in
            for i = 0 to (img.width * img.height) - 1 do Bytes.fill white (4 * i) 3 '\255' done;
            let mask = drawn { img with rgba = white } in
            for i = 0 to (bw * bh) - 1 do Bytes.set fb.pixels ((4 * i) + 3) (Bytes.get mask.pixels (4 * i)) done
          end;
          let image = Display.alloc win.back.display (Rectangle.v 0 0 bw bh) (if !opaque then "x8r8g8b8" else "a8r8g8b8") ~repl:false Display.white in
          Display.load_sub image image.r fb.pixels 0 (4 * bw * bh);
          Some image
        end
      in
      let now = { pixels = img; a = m.a; b = m.b; c = m.c; d = m.d; image } :: win.pictures in
      let room = ref kept_pixels in
      let stays (i : int) (p : picture) : bool =
        room := !room - (p.pixels.width * p.pixels.height);
        i < kept_pictures || !room >= 0
      in
      let staying, gone = List.partition (fun ((i, p) : int * picture) -> stays i p) (List.mapi (fun (i : int) (p : picture) -> (i, p)) now) in
      List.iter (fun ((_, p) : int * picture) -> Option.iter Display.free p.image) gone;
      win.pictures <- List.map snd staying;
      image

(* ix: a Pixels' picture (docs/plans/done/plan_playground_framebuffer.md,
 * F2): the device's image of it in the screen's own format, made from
 * a table of the palette's 256 colours in that format, each pixel k by
 * k: one pass of table look-ups, one load, and a copy the device need
 * not convert (the window's back image is of the screen's format).
 * The image and its bytes are kept and loaded again each frame: a
 * game's picture is new at every frame. Only upright, at the largest
 * whole multiple of its size that fits its box (centred in it: no
 * blending), in a format of 2 or 4 bytes a pixel known here (r5g6b5,
 * x8r8g8b8); else None, and it is shown as a Bitmap.
 *
 * F5: the image at the picture's own size, and the device draws it k
 * times larger (Draw.scale, mini-9pi's 'z'): the program's part is a
 * 320 by 200's whatever k. The image's multiple k' and the device's
 * k'' (k = k' k''): 1 and k, or, when the device has no 'z' (PIXEL=c)
 * or with the flag kscale=off, k and 1 (old: always so). *)
let kernel_scaling = ref true

let pixels_image (win : window) (m : Affine.t) (w : float) (h : float) (p : Playground.pixels) : (Display.image * int) option =
  let near0 (v : float) : bool = Float.abs v < 1e-9 in
  (* (old: the box a whole multiple, k = its width / the picture's) *)
  let k = min (int_of_float ((m.a *. w) +. 0.5) / p.pwidth) (int_of_float ((-.m.d *. h) +. 0.5) / p.pheight) in
  let fmt = Display.format win.back.display in
  let size = match fmt with "r5g6b5" -> 2 | "x8r8g8b8" -> 4 | _ -> 0 in
  if not (near0 m.b && near0 m.c && k >= 1 && size > 0) then None
  else begin
    let made (bw : int) (bh : int) : Display.image * Bytes.t =
      match win.indexed with
      | Some (i, b) when Rectangle.dx i.r = bw && Rectangle.dy i.r = bh -> (i, b)
      | old ->
          Option.iter (fun ((i, _) : Display.image * Bytes.t) -> Display.free i) old;
          let i = Display.alloc win.back.display (Rectangle.v 0 0 bw bh) fmt ~repl:false Display.white in
          let b = Bytes.create (size * bw * bh) in
          win.indexed <- Some (i, b);
          (i, b)
    in
    let device =
      !kernel_scaling && k > 1
      &&
      match win.kernel_scale with
      | Some yes -> yes
      | None ->
          let yes = Draw.can_scale win.back (fst (made p.pwidth p.pheight)) in
          win.kernel_scale <- Some yes;
          yes
    in
    let k, scaled = if device then (1, k) else (k, 1) in
    let bw = k * p.pwidth and bh = k * p.pheight in
    let image, bytes = made bw bh in
    (* each colour in the format, little-endian, as the device's words *)
    let table = Bytes.create (4 * 256) in
    for c = 0 to 255 do
      let r = Char.code p.palette.[3 * c] and g = Char.code p.palette.[(3 * c) + 1] and b = Char.code p.palette.[(3 * c) + 2] in
      if size = 2 then begin
        let v = ((r lsr 3) lsl 11) lor ((g lsr 2) lsl 5) lor (b lsr 3) in
        Bytes.set table (4 * c) (Char.chr (v land 255));
        Bytes.set table ((4 * c) + 1) (Char.chr (v lsr 8))
      end
      else begin
        Bytes.set table (4 * c) (Char.chr b);
        Bytes.set table ((4 * c) + 1) (Char.chr g);
        Bytes.set table ((4 * c) + 2) (Char.chr r);
        Bytes.set table ((4 * c) + 3) '\255'
      end
    done;
    let row = size * bw and src = p.indices and pw = p.pwidth in
    for y = 0 to p.pheight - 1 do
      let o = ref (y * k * row) in
      for x = 0 to pw - 1 do
        let c = 4 * Char.code (Bytes.unsafe_get src ((y * pw) + x)) in
        for _n = 1 to k do
          let i = !o in
          Bytes.unsafe_set bytes i (Bytes.unsafe_get table c);
          Bytes.unsafe_set bytes (i + 1) (Bytes.unsafe_get table (c + 1));
          if size = 4 then begin
            Bytes.unsafe_set bytes (i + 2) (Bytes.unsafe_get table (c + 2));
            Bytes.unsafe_set bytes (i + 3) (Bytes.unsafe_get table (c + 3))
          end;
          o := i + size
        done
      done;
      for j = 1 to k - 1 do Bytes.blit bytes (y * k * row) bytes (((y * k) + j) * row) row done
    done;
    Display.load_sub image image.r bytes 0 (row * bh);
    Some (image, scaled)
  end

(* Letters: each letter's mask made by the software renderer, as on
 * Linux (Shape_render_software.mask_of), given to the device once, an
 * image of a byte a pixel (k8): how much of each pixel the strokes
 * cover, the letter's edges smoothed as Linux's; a letter drawn is
 * then one message, the colour through it, the device's way with a
 * character of a font (Memdraw's fast case for a mask of bytes).
 * XRender's glyph sets with the software renderer as FreeType
 * (docs/notes/notes_font.md). The place is a whole pixel.
 * old: a bit a pixel (k1), the letter's where its strokes cover a third
 * of it or more (a half lost a thin stroke's pixels): ragged at a
 * page's 13 pixels (the author: "mini-netscape fonts are not super
 * readable under mini-9pi"); smooth := false, the flag letters=bits.
 * old: each letter's strokes, Letter_strokes' thin rectangles, a line
 * or a polygon each (letters_kept := false, the flag letters=strokes) *)
let letters_kept = ref true
let smooth = ref true
let covered = 1. /. 3.

let letter_image (win : window) (m : Affine.t) (l : Playground.letters) (s : string) : (Display.image * Shape_render_software.mask) option =
  let key = (s, l.size, l.bold, l.italic, m.a, m.b, m.c, m.d) in
  match Hashtbl.find_opt win.letters key with
  | Some k -> k
  | None ->
      let k : Shape_render_software.mask = Shape_render_software.mask_of ~aa:true m l s ~qx:0 ~qy:0 in
      (* (a row's bytes, the draw protocol's: a byte a pixel, or their bits) *)
      let row = if !smooth then k.w else (k.w + 7) / 8 in
      let bits = Bytes.make (row * k.h) '\000' in
      let any = ref false in
      for j = 0 to k.h - 1 do
        for i = 0 to k.w - 1 do
          let c = k.cover.((j * k.w) + i) in
          if !smooth then begin
            let v = max 0 (min 255 (int_of_float ((c *. 255.) +. 0.5))) in
            if v > 0 then begin any := true; Bytes.set bits ((j * row) + i) (Char.chr v) end
          end
          else if c >= covered then begin
            any := true;
            let b = (j * row) + (i / 8) in
            (* (the leftmost pixel the byte's high bit, Plan 9's) *)
            Bytes.set bits b (Char.chr (Char.code (Bytes.get bits b) lor (0x80 lsr (i mod 8))))
          end
        done
      done;
      (* (a space: no image) *)
      let image =
        if not !any then None
        else begin
          let image = Display.alloc win.back.display (Rectangle.v 0 0 k.w k.h) (if !smooth then "k8" else "k1") ~repl:false Display.black in
          Display.load image image.r (Bytes.to_string bits);
          Some (image, k)
        end in
      (* (a page's letters at a few sizes are some hundreds; a zoom
       * makes others: the table emptied when larger than a page needs) *)
      if Hashtbl.length win.letters >= 2048 then begin
        Hashtbl.iter (fun (_ : letter) (i : (Display.image * Shape_render_software.mask) option) -> Option.iter (fun ((i : Display.image), _) -> Display.free i) i) win.letters;
        Hashtbl.reset win.letters
      end;
      Hashtbl.replace win.letters key image;
      image

let letters (win : window) (m : Affine.t) (l : Playground.letters) (src : Display.image) : unit =
  (* opti: a run of letters far from the box drawn again (show_boxes) is
   * passed over whole, its box (two sizes around its letters' places,
   * more than a letter takes) not touching it: each letter was looked
   * for in win.letters first, a hash of its string and six floats, then
   * found outside. A page scrolled in mini-netscape draws its few boxes
   * again (Redraw.moved), and the page's 2,000 letters looked up for
   * each box were most of the time.
   * old: every letter's image looked up, then its rectangle shown or not *)
  let near =
    match l.at with
    | [] -> false
    | (x, _) :: rest ->
        win.inside = None
        || begin
             let lo, hi = List.fold_left (fun ((lo, hi) : float * float) ((x, _) : float * string) -> ((if x < lo then x else lo), (if x > hi then x else hi))) (x, x) rest in
             let e = 2. *. l.size in
             shown_points win
               (List.map (fun (p : float * float) -> pt (Affine.apply m p))
                  [ (lo -. e, l.baseline -. e); (hi +. e, l.baseline -. e); (lo -. e, l.baseline +. e); (hi +. e, l.baseline +. e) ])
               1
           end in
  if near then
  List.iter
    (fun ((x, s) : float * string) ->
      match letter_image win m l s with
      | Some (image, k) ->
          let p = pt (Affine.apply m (x, l.baseline)) in
          let x0 = p.x - k.ox and y0 = p.y - k.oy in
          let r = Rectangle.v x0 y0 (x0 + k.w) (y0 + k.h) in
          if shown win r then begin
            Draw.draw_mask win.back r src Point.zero image Point.zero;
            incr m_letters
          end
      | None -> ())
    l.at

let rec shape (win : window) (m : Affine.t) (s : Playground.shape) : unit =
  let m = placed m s in
  let src (c : Color.t) : Display.image = ink win (rgb_of_color c) s.alpha in
  if s.alpha > 0. then
    match s.form with
    | Group shapes -> List.iter (shape win m) shapes
    | Rectangle (c, w, h) -> rectangle win m w h (src c)
    | Polygon (c, points) -> polygon win m points (src c)
    | Ngon (c, n, r) ->
        polygon win m
          (List.init n (fun (i : int) ->
               let a = (90. -. (360. *. float i /. float n)) *. Float.pi /. 180. in
               (r *. cos a, r *. sin a)))
          (src c)
    | Circle (c, r) -> ellipse win m r r (src c)
    | Oval (c, w, h) -> ellipse win m (w /. 2.) (h /. 2.) (src c)
    | Words (c, str) -> words win m str (src c)
    | Letters (c, l) when !letters_kept -> letters win m l (src c)
    | Letters (c, l) -> List.iter (shape win m) (List.map (fun (k : Playground.shape) -> { k with alpha = s.alpha }) (Letter_strokes.shapes c l))
    | Bitmap (w, h, img) -> (
        match if s.alpha < 1. then None else picture win m w h img with
        | Some image ->
            (* where its centre goes, less half its size *)
            let cx, cy = Affine.apply m (0., 0.) in
            let x0 = round (cx -. (float (Rectangle.dx image.r) /. 2.)) and y0 = round (cy -. (float (Rectangle.dy image.r) /. 2.)) in
            let r = Rectangle.v x0 y0 (x0 + Rectangle.dx image.r) (y0 + Rectangle.dy image.r) in
            if shown win r then Draw.draw win.back r image None (Point.v 0 0)
        | None -> rectangle win m w h (ink win (0xc0, 0xc0, 0xc0) s.alpha))
    | Pixels (w, h, p) -> (
        match if s.alpha < 1. then None else pixels_image win m w h p with
        | Some (image, k) ->
            let iw = k * Rectangle.dx image.r and ih = k * Rectangle.dy image.r in
            let cx, cy = Affine.apply m (0., 0.) in
            let x0 = round (cx -. (float iw /. 2.)) and y0 = round (cy -. (float ih /. 2.)) in
            let r = Rectangle.v x0 y0 (x0 + iw) (y0 + ih) in
            if shown win r then
              if k > 1 then Draw.scale win.back r image Point.zero k
              else Draw.draw win.back r image None Point.zero
        | None ->
            (* (turned, or at another size: as a Bitmap) *)
            let k = max 1 (int_of_float (Float.round (Float.abs m.a *. w /. float p.pwidth))) in
            shape win m { s with form = Bitmap (w, h, Shape_render_software.pixels_rgba p k) })
    (* (a picture's box) *)
    | Image (w, h, _) -> rectangle win m w h (ink win (0xc0, 0xc0, 0xc0) s.alpha)

(* the frames a second, written at the bottom; not with fps=off (a
 * recorded session waits for a screen that is still, and a program
 * that waits for a key is still but for that number) *)
let counter = ref true

(* A shape's box for Redraw: the pixels the software renderer would
 * paint, and a word's in Plan 9's font, which are not its strokes'
 * (a word of one letter, 9 pixels wide, is often wider) *)
let rec font_boxes (win : window) (m : Affine.t) (boxes : Rectangle.t list) (s : Playground.shape) : Rectangle.t list =
  let m = placed m s in
  match s.form with
  | Group shapes -> List.fold_left (font_boxes win m) boxes shapes
  | Words (_, str) -> (match font_of win m str with Some f -> font_box f m str :: boxes | None -> boxes)
  | _ -> boxes

let bounds (win : window) (m : Affine.t) (s : Playground.shape) : (int * int * int * int) option =
  let add (b : (int * int * int * int) option) (r : Rectangle.t) : (int * int * int * int) option =
    let x0 = max 0 (r.min.x - 1) and y0 = max 0 (r.min.y - 1) in
    let x1 = min win.width (r.max.x + 1) and y1 = min win.height (r.max.y + 1) in
    if x0 >= x1 || y0 >= y1 then b
    else
      match b with
      | None -> Some (x0, y0, x1, y1)
      | Some (a0, b0, a1, b1) -> Some (min a0 x0, min b0 y0, max a1 x1, max b1 y1) in
  List.fold_left add
    (Shape_render_software.pixel_bounds ~width:win.width ~height:win.height
       ~scale:win.scale [ s ])
    (font_boxes win m [] s)

(* OPTIMIZATION (docs/plans/plan_playground_speed.md, stage B): only
 * what changed drawn again, Redraw's boxes, as the other platforms.
 * Each box is made white and all the shapes are asked of the device
 * again, its clip on the box: a shape is computed from its whole
 * points, whatever the clip, so its pixels in the box are the ones a
 * whole frame has; and one outside the box is not sent at all
 * (shown). Then only the boxes are copied to the window. A link lit
 * by the mouse in a page of mini-netscape's is its few letters, where
 * it was the page's 450 and the picture copied whole.
 * (old, the flag redraw=all: each frame the whole picture, below) *)
let show_boxes (display : Display.t) (win : window) (m : Affine.t) (shapes : Playground.shape list) (boxes : (int * int * int * int) list)
    (moved : (int * int * int * int) list) : bool =
  let white = ink win (255, 255, 255) 1. in
  List.iter
    (fun ((x0, y0, x1, y1) : int * int * int * int) ->
      let r = Rectangle.v x0 y0 x1 y1 in
      win.inside <- Some r;
      Display.clip win.back r;
      Draw.draw win.back r white None Point.zero;
      List.iter (shape win m) shapes)
    boxes;
  win.inside <- None;
  Display.clip win.back win.back.r;
  part display 1;
  List.iter
    (fun ((x0, y0, x1, y1) : int * int * int * int) ->
      let r = Rectangle.add (Rectangle.v x0 y0 x1 y1) win.at.min in
      Draw.draw win.view r win.back None (Point.v x0 y0))
    (moved @ boxes);
  part display 2;
  Display.flush display;
  if !stats then meter (List.length shapes);
  boxes <> []

(* a frame: every shape asked of the device, on white, then shown; or
 * only where it changed (show_boxes). A frame whose shapes are the
 * last one's is not drawn again. *)
let show (display : Display.t) (win : window) (shapes : Playground.shape list) (fps : int) : bool =
  let shapes =
    (* (a negative number: no meter, Plan9_loop's idle=wait) *)
    if !counter && fps >= 0 then
      shapes @ [ Session.fps_counter ~width:win.width ~height:win.height ~scale:win.scale fps ]
    else shapes in
  (* opti: is this frame the last one? [x == y] before [x = y].
   *
   * [x = y] is the structural comparison: it goes into both shapes
   * and compares every field of every shape under them, to the last
   * float. [x == y] asks whether the two are the same block of
   * memory: one comparison of two pointers, whatever is under them.
   * When it says yes, [||] does not run [x = y] at all.
   *
   * It matters when a shape is a group of thousands that the program
   * keeps from a frame to the next: mini-office gives a page's
   * letters as one group of 8,000 shapes, the same value while the
   * document is the same (Office_view.glyphs_at). With [=] alone
   * those 8,000 were compared field by field at each frame only to
   * find that nothing had changed: 30 ms of each frame on mini-9pi
   * under QEMU, the mouse moving over a page nobody touched; with
   * [==] first, one comparison.
   *
   * It is right because a shape is immutable: the same block has the
   * same contents. (And a shape with a nan in it, which [=] says
   * differs from itself, is taken as the same: the frame drawn again
   * would have been the same pixels.) A program that makes its
   * shapes again each frame gains nothing here, and loses one
   * comparison a shape: [=] runs as before.
   *
   * old: if win.last = Some shapes then false *)
  let rec same (a : Playground.shape list) (b : Playground.shape list) : bool =
    match (a, b) with
    | [], [] -> true
    (* opti: [x == y], two pointers compared, before [x = y], which goes
     * through all that is under them: 8,000 shapes when x is a page's
     * letters, mini-office's group *)
    | x :: a, y :: b -> (x == y || x = y) && same a b
    | _ -> false in
  if (match win.last with Some last -> same last shapes | None -> false) then false
  else begin
    win.last <- Some shapes;
    if !stats then clock := !now ();
    (* the playground's units to the picture's pixels: up is less, the middle is (0, 0) *)
    let middle = Affine.translate (float win.width /. 2.) (float win.height /. 2.) in
    let m = Affine.compose (Affine.compose middle (Affine.scale 1. (-1.))) (Affine.scale win.scale win.scale) in
    match Redraw.changed win.redraw (bounds win m) shapes with
    | Some boxes -> show_boxes display win m shapes boxes []
    | None ->
    match Redraw.moved win.redraw (bounds win m) shapes with
    | Some ((x0, y0, x1, y1), dy, boxes) ->
        (* opti: a page scrolled, its pixels moved in the picture and
         * only the boxes drawn again (Redraw.moved): an arrow key in
         * mini-netscape on Wikipedia's OCaml article was the whole
         * window drawn again, some 54 million instructions on
         * mini-9pi (the page's letters, a pixel at a time).
         * old: all of the picture, below, as Redraw.changed says *)
        let dst = if dy < 0 then Rectangle.v x0 y0 x1 (y1 + dy) else Rectangle.v x0 (y0 + dy) x1 y1 in
        Draw.draw win.back dst win.back None (Point.v x0 (if dy < 0 then y0 - dy else y0));
        show_boxes display win m shapes boxes [ (x0, y0, x1, y1) ]
    | None ->
    (* OPTIMIZATION: the picture is not made white where the first
     * shapes cover it. A game's first shapes are its background, a
     * rectangle not turned, opaque, as wide as the picture
     * (TinyCameltry's one, TinyWolfenstein's ceiling and floor): they
     * are drawn first, their rows noted, and only the rows between
     * them are made white, none for those two. The white was the
     * picture written once more each frame, 460 KB of the 1.8 MB a
     * frame's four copies are (docs/plans/plan_playground_speed.md).
     * The same pixels: an opaque rectangle leaves nothing of what was
     * under it.
     * old: Draw.draw win.back win.back.r white None Point.zero;
     *      List.iter (shape win m) shapes *)
    let white = ink win (255, 255, 255) 1. in
    let all = win.back.r in
    let rec background (rows : (int * int) list) (shapes : Playground.shape list) : (int * int) list * Playground.shape list =
      match shapes with
      | s :: rest when !fast && s.alpha = 1. ->
          (match s.form with
           | Rectangle (c, w, h) when upright (placed m s) ->
               let r = box (placed m s) w h in
               if r.min.x <= all.min.x && r.max.x >= all.max.x then begin
                 Draw.draw win.back r (ink win (rgb_of_color c) 1.) None Point.zero;
                 background ((r.min.y, r.max.y) :: rows) rest
               end
               else (rows, shapes)
           | _ -> (rows, shapes))
      | _ -> (rows, shapes) in
    let rows, others = background [] shapes in
    (* the rows left, from the top: white *)
    let rec clear (y : int) (rows : (int * int) list) : unit =
      match rows with
      | (y0, y1) :: rest ->
          if y0 > y && y < all.max.y then Draw.draw win.back (Rectangle.v all.min.x y all.max.x (min y0 all.max.y)) white None Point.zero;
          clear (max y y1) rest
      | [] -> if y < all.max.y then Draw.draw win.back (Rectangle.v all.min.x y all.max.x all.max.y) white None Point.zero in
    clear all.min.y (List.sort (fun ((a : int), (_ : int)) ((b : int), (_ : int)) -> a - b) rows);
    part display 0;
    List.iter (shape win m) others;
    part display 1;
    Draw.draw win.view win.at win.back None Point.zero;
    part display 2;
    Display.flush display;
    if !stats then meter (List.length shapes);
    true
  end

let flags = Plan9_loop.flags

(* Plan9_loop's: a picture written to /dev/cursor *)
let set_cursor = Plan9_loop.set_cursor
let clipboard = Plan9_loop.clipboard
let set_clipboard = Plan9_loop.set_clipboard

let run_app (caps : < Cap.argv ; Cap.stdout ; Cap.stderr ; Cap.draw ; Cap.mouse ; Cap.keyboard ; Cap.fork ; Cap.open_out ;
    Cap.audio ; Cap.clock ; .. >) (flags : Playground.flags)
    (app : ('model, 'msg) Playground.app) : unit =
  stats := List.assoc_opt "stats" (Plan9_loop.flags caps) = Some "on";
  now := CapUnix.gettimeofday caps;
  counter := List.assoc_opt "fps" (Plan9_loop.flags caps) <> Some "off";
  bitmap := List.assoc_opt "font" (Plan9_loop.flags caps) <> Some "hershey";
  letters_kept := List.assoc_opt "letters" (Plan9_loop.flags caps) <> Some "strokes";
  smooth := List.assoc_opt "letters" (Plan9_loop.flags caps) <> Some "bits";
  Redraw.choose (List.assoc_opt "redraw" (Plan9_loop.flags caps));
  (* (the command line's size=, else the program's: mini-doom asks the
   * size of its picture, not to have it scaled) *)
  side := (match List.assoc_opt "size" (Plan9_loop.flags caps @ flags) with Some s -> (try int_of_string s with Failure _ -> 0) | None -> 0);
  follows := Session.window (Plan9_loop.flags caps @ flags) = Session.Follows None;
  sized := (match Session.window (Plan9_loop.flags caps @ flags) with Session.Follows s -> s | Session.Square -> None);
  follows := !follows || !sized <> None;
  kernel_scaling := List.assoc_opt "kscale" (Plan9_loop.flags caps) <> Some "off";
  Plan9_loop.run_app
    { Plan9_loop.make = window; at = (fun (w : window) -> w.at); show;
      units =
        (fun (w : window) -> if w.in_pixels then (w.width, w.height) else Plan9_loop.square);
      free = (fun (w : window) -> Hashtbl.iter (fun (_ : int) (i : Display.image) -> Display.free i) w.colors;
        List.iter (fun (p : picture) -> Option.iter Display.free p.image) w.pictures;
        Hashtbl.iter (fun (_ : letter) (i : (Display.image * Shape_render_software.mask) option) -> Option.iter (fun ((i : Display.image), _) -> Display.free i) i) w.letters;
        Display.free w.back) }
    caps flags app
