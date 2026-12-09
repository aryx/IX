(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Frames.mli
 *)

type t = {
  text : Texts.t;
  mutable rect : Graphics.rect;
  mutable org : int;
  mutable caret : int;
  mutable sel : int * int;
  paper : int;
}

let margin : int = 4

let create (text : Texts.t) (paper : int) : t =
  { text; rect = { left = 0; top = 0; right = 0; bottom = 0 }; org = 0;
    caret = -1; sel = (0, 0); paper }

let selection : t option ref = ref None

(* Each position from the origin, the text's end included, with the
 * place of its character, while it is within the frame: each i x y. *)
let layout (f : t) (each : int -> int -> int -> unit) : unit =
  let r = f.rect in
  let n = Texts.length f.text in
  let left = r.left + margin in
  let rec go (i : int) (x : int) (y : int) : unit =
    if y + Font.height <= r.bottom && i <= n then
      if x + Font.width > r.right - margin then go i left (y + Font.height)
      else begin
        each i x y;
        if i < n then
          if Texts.get f.text i = '\n' then go (i + 1) left (y + Font.height)
          else go (i + 1) (x + Font.width) y
      end
  in
  go f.org (r.left + margin) (r.top + margin)

let ink (l : Texts.look) : int =
  match l with
  | Texts.Heading -> Graphics.rgb 0 0 160
  | Texts.Emphasis -> Graphics.rgb 160 0 0
  | Texts.Code -> Graphics.rgb 0 96 0
  | _ -> Graphics.black

(* The character i at x y, in its look. *)
let glyph (b : Graphics.bitmap) (font : Font.t) (f : t) (i : int) (x : int)
    (y : int) : unit =
  let r = f.rect in
  let l = Texts.look f.text i in
  let c = String.make 1 (Texts.get f.text i) in
  let cell : Graphics.rect =
    { left = x; top = y; right = x + Font.width; bottom = y + Font.height }
  in
  Graphics.draw b r (Color (ink l)) (Text (font, x, y, c));
  if l = Texts.Strong || l = Texts.Heading then
    Graphics.draw b r (Color (ink l)) (Text (font, x + 1, y, c));
  if l = Texts.Heading then
    Graphics.draw b r (Color (ink l))
      (Box { cell with top = y + Font.height - 1 })

let draw (b : Graphics.bitmap) (font : Font.t) (f : t) : unit =
  let r = f.rect in
  Graphics.draw b r (Color f.paper) (Box r);
  let a, z = f.sel in
  let n = Texts.length f.text in
  layout f (fun i x y ->
      if i < n && Texts.get f.text i <> '\n' then glyph b font f i x y;
      let cell : Graphics.rect =
        { left = x; top = y; right = x + Font.width; bottom = y + Font.height }
      in
      if i >= a && i < z then Graphics.draw b r Invert (Box cell);
      if i = f.caret then
        Graphics.draw b r Invert
          (Box { cell with left = x - 1; right = x + 1 }))

(* The last position of the line at y whose place is left of x, or the
 * line's first. *)
let locate (f : t) (x : int) (y : int) : int =
  let found = ref (-1) in
  layout f (fun i px py ->
      if y >= py && y < py + Font.height && (px <= x || !found < 0) then
        found := i);
  if !found < 0 then Texts.length f.text else !found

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
