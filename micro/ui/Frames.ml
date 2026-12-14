(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * A text frame: a text shown in a rectangle, from its origin, its
 * lines broken at '\n' and where they reach the right side; with a
 * caret and a selection, both positions in the text. The viewers are
 * made of them, a frame for the menu and one for the body.
 *)

type t = {
  text : Texts.t;
  mutable rect : Graphics.rect;
  mutable org : int;  (* the first character shown *)
  mutable caret : int;  (* -1: none *)
  mutable sel : int * int;  (* from, to; empty when from = to *)
  paper : int;
  mutable ocaml : bool;  (* highlighted as OCaml (Syntax) *)
}

let margin : int = 4

let create (text : Texts.t) (paper : int) : t =
  { text; rect = { left = 0; top = 0; right = 0; bottom = 0 }; org = 0;
    caret = -1; sel = (0, 0); paper; ocaml = false }

(* The frame of the last selection, which commands act on wherever
 * they are clicked, as in Oberon. *)
let selection : t option ref = ref None

(* The box of the character at: an element's, or the font's cell. *)
let size (f : t) (at : int) : int * int =
  match Texts.element f.text at with
  | Some e -> e.size
  | None -> (Font.width, Font.height)

(* Each position from the origin, the text's end included, with the
 * place of its character, while it is within the frame: each i x y. A
 * line is as tall as its tallest box, an element's or the font's; the
 * boxes stand on the line's top. *)
let layout (f : t) (each : int -> int -> int -> unit) : unit =
  let r = f.rect in
  let n = Texts.length f.text in
  let left = r.left + margin in
  (* h: the line's height so far *)
  let rec go (i : int) (x : int) (y : int) (h : int) : unit =
    let w, hi = size f i in
    if y + hi <= r.bottom && i <= n then
      if x + w > r.right - margin && x > left then
        go i left (y + h) Font.height
      else begin
        each i x y;
        if i < n then
          if Texts.get f.text i = '\n' then
            go (i + 1) left (y + max h hi) Font.height
          else go (i + 1) (x + w) y (max h hi)
      end
  in
  go f.org left (r.top + margin) Font.height

let ink (l : Texts.look) : int =
  match l with
  | Texts.Heading -> Graphics.rgb 0 0 160
  | Texts.Emphasis -> Graphics.rgb 160 0 0
  | Texts.Code -> Graphics.rgb 0 96 0
  | _ -> Graphics.black

(* A class of Syntax's: its colour, and whether it is strong. *)
let syntax (k : char) : int * bool =
  match k with
  | 'k' -> (Graphics.rgb 0 0 160, true)
  | 'c' -> (Graphics.rgb 0 112 0, false)
  | 's' -> (Graphics.rgb 160 64 0, false)
  | 'u' -> (Graphics.rgb 128 0 128, false)
  | _ -> (Graphics.black, false)

(* The character i at x y, in its look, or in its class k of Syntax's
 * when the frame is OCaml's. *)
let glyph (b : Graphics.bitmap) (font : Font.t) (f : t) (i : int) (x : int)
    (y : int) (k : char) : unit =
  let r = f.rect in
  let l = Texts.look f.text i in
  let c = String.make 1 (Texts.get f.text i) in
  let cell : Graphics.rect =
    { left = x; top = y; right = x + Font.width; bottom = y + Font.height }
  in
  let color, strong =
    if f.ocaml then syntax k
    else (ink l, l = Texts.Strong || l = Texts.Heading)
  in
  Graphics.draw b r (Color color) (Text (font, x, y, c));
  if strong then Graphics.draw b r (Color color) (Text (font, x + 1, y, c));
  if l = Texts.Heading then
    Graphics.draw b r (Color (ink l))
      (Box { cell with top = y + Font.height - 1 })

(* flip b f: the caret's bar inverted, which shows it, or hides it when
 * it was shown. The frame's last row is left out: the viewer's border is
 * drawn there, over the bar, which a second flip would not restore. *)
let flip (b : Graphics.bitmap) (f : t) : unit =
  let r = f.rect in
  let within = { r with bottom = r.bottom - 1 } in
  if f.caret >= 0 then
    layout f (fun i x y ->
        if i = f.caret then
          let _, h = size f i in
          Graphics.draw b within Invert
            (Box { left = x - 1; top = y; right = x + 1; bottom = y + h }))

(* draw b font f: the frame's paper, its text, its selection inverted,
 * its caret a bar. A look shows by its colour; strong is drawn twice,
 * a pixel apart, a heading is strong and underlined. *)
let draw (b : Graphics.bitmap) (font : Font.t) (f : t) : unit =
  let r = f.rect in
  Graphics.draw b r (Color f.paper) (Box r);
  let a, z = f.sel in
  let n = Texts.length f.text in
  let classes = if f.ocaml then Syntax.classes (Texts.sub f.text 0 n) else "" in
  layout f (fun i x y ->
      let w, h = size f i in
      let cell : Graphics.rect =
        { left = x; top = y; right = x + w; bottom = y + h }
      in
      (match Texts.element f.text i with
       | Some e -> e.paint b font cell
       | None ->
           if i < n && Texts.get f.text i <> '\n' then
             glyph b font f i x y (if f.ocaml then classes.[i] else ' '));
      if i >= a && i < z then Graphics.draw b r Invert (Box cell));
  flip b f

(* The last position of the line at y whose place is left of x, or the
 * line's first. *)
let locate (f : t) (x : int) (y : int) : int =
  let found = ref (-1) in
  layout f (fun i px py ->
      if y >= py && y < py + snd (size f i) && (px <= x || !found < 0) then
        found := i);
  if !found < 0 then Texts.length f.text else !found

(* The element at x y, if there is one, and its box. *)
let hit (f : t) (x : int) (y : int) : (Texts.element * Graphics.rect) option =
  let found = ref None in
  layout f (fun i px py ->
      match Texts.element f.text i with
      | Some e ->
          let w, h = e.size in
          let box : Graphics.rect =
            { left = px; top = py; right = px + w; bottom = py + h }
          in
          if x >= px && x < box.right && y >= py && y < box.bottom then
            found := Some (e, box)
      | None -> ());
  !found

(* reveal f at: the origin moved down, a line at a time, until at is
 * shown. *)
let reveal (f : t) (at : int) : unit =
  let shown () : bool =
    let s = ref false in
    layout f (fun i _ _ -> if i = at then s := true);
    !s
  in
  while (not (shown ())) && f.org < at do
    let _, e = Texts.line f.text f.org in
    f.org <- min (e + 1) at
  done

(* scroll f n: the origin n lines ('\n') down, or up when n is
 * negative. *)
let rec scroll (f : t) (n : int) : unit =
  if n > 0 then begin
    let _, e = Texts.line f.text f.org in
    if e < Texts.length f.text then begin
      f.org <- e + 1;
      scroll f (n - 1)
    end
  end
  else if n < 0 && f.org > 0 then begin
    let b, _ = Texts.line f.text (f.org - 1) in
    f.org <- b;
    scroll f (n + 1)
  end
