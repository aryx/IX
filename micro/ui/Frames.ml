(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * A text frame: a text shown in a rectangle, from its origin, its
 * lines broken at '\n' and before a word that would pass the right
 * side; with a caret and a selection, both positions in the text. The
 * viewers are made of them, a frame for the menu and one for the body.
 *)

(*****************************************************************************)
(* The frames *)
(*****************************************************************************)

(* A line as it was drawn: its characters from from to til, til
 * excluded, its rows from top to bottom, and in key all that its pixels
 * come from (its characters, their looks, what is selected). *)
type line = { from : int; til : int; top : int; bottom : int; key : string }

type t = {
  text : Texts.t;
  mutable rect : Graphics.rect;
  mutable org : int;  (* the first character shown *)
  mutable caret : int;  (* -1: none *)
  mutable sel : int * int;  (* from, to; empty when from = to *)
  paper : int;
  mutable ocaml : bool;  (* highlighted as OCaml (Syntax) *)
  mutable colored : string * string;  (* a text, and its Syntax.classes *)
  (* what the screen has of it *)
  mutable shown : line list;  (* []: not known, all is to draw *)
  mutable bar : Graphics.rect option;  (* the caret's *)
}

let margin : int = 4
let brown : int = Graphics.rgb 160 64 0  (* strings and characters *)
let purple : int = Graphics.rgb 128 0 128  (* capitalized names *)

let create (text : Texts.t) (paper : int) : t =
  { text; rect = { left = 0; top = 0; right = 0; bottom = 0 }; org = 0;
    caret = -1; sel = (0, 0); paper; ocaml = false; colored = ("", "");
    shown = []; bar = None }

(* The frame of the last selection, which commands act on wherever
 * they are clicked, as in Oberon. *)
let selection : t option ref = ref None

(* The box of the character at: an element's, or the font's cell. *)
let size (f : t) (at : int) : int * int =
  match Texts.element f.text at with
  | Some e -> e.size
  | None -> (Font.width, Font.height)

(*****************************************************************************)
(* The layout *)
(*****************************************************************************)

(* Whether c ends a word: a space, a line's end, an element. *)
let ends_word (c : char) : bool =
  c = ' ' || c = '\n' || c = Texts.element_char

(* [word f i]: the width of the word from i, up to the line's width. *)
let word (f : t) (i : int) : int =
  let n = Texts.length f.text in
  let width = f.rect.right - f.rect.left - margin in
  let j = ref i in
  while !j < n && (!j - i) * Font.width < width
        && not (ends_word (Texts.get f.text !j)) do
    incr j
  done;
  (!j - i) * Font.width

(* Each position from the origin, the text's end included, with the
 * place of its character, while it is within the frame: each i x y. A
 * line is as tall as its tallest box, an element's or the font's; the
 * boxes stand on the line's top. *)
let layout (f : t) (each : int -> int -> int -> unit) : unit =
  let r = f.rect in
  let n = Texts.length f.text in
  let left = r.left + margin in
  (* the loop, the position i at x y, h the line's height so far; nested,
   * as the layout is most of a session's time: at the top level, given
   * f and each, a session ran 0.9% more instructions *)
  let rec go (i : int) (x : int) (y : int) (h : int) : unit =
    let w, hi = size f i in
    (* a word that does not fit starts the next line; measured only
     * when it starts in the last 24 columns: a longer one is broken at
     * the side *)
    let need =
      if x + (24 * Font.width) > r.right - margin && i > 0 && i < n
         && Texts.get f.text (i - 1) = ' ' then word f i
      else w in
    if y + hi <= r.bottom && i <= n then
      if x + need > r.right - margin && x > left then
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

(*****************************************************************************)
(* A character drawn *)
(*****************************************************************************)

let ink (l : Texts.look) : int =
  match l with
  | Texts.Heading -> Graphics.dark_blue
  | Texts.Emphasis -> Graphics.dark_red
  | Texts.Code -> Graphics.dark_green
  | _ -> Graphics.black

(* A class of Syntax's: its colour, and whether it is strong. *)
let syntax (k : char) : int * bool =
  match k with
  | 'k' -> (Graphics.dark_blue, true)
  | 'c' -> (Graphics.dark_green, false)
  | 's' -> (brown, false)
  | 'u' -> (purple, false)
  | _ -> (Graphics.black, false)

(* The character i at x y, in its look, or in its class k of Syntax's
 * when the frame is OCaml's. A look shows by its colour; strong is drawn
 * twice, a pixel apart, a heading is strong and underlined. *)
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

(*****************************************************************************)
(* The lines *)
(*****************************************************************************)

(* [line f classes from til top bottom]: the line of the characters from
 * from to til, its key made of them, their looks or classes, and where
 * the selection starts and ends in them. *)
let line (f : t) (classes : string) (from : int) (til : int) (top : int)
    (bottom : int) : line =
  let a, z = f.sel in
  let key =
    String.concat "\n"
      [ Texts.sub f.text from til;
        (if f.ocaml then String.sub classes from (til - from)
         else Texts.sub_looks f.text from til);
        string_of_int (max from (min a til) - from);
        string_of_int (max from (min z til) - from) ]
  in
  { from; til; top; bottom; key }

(* The lines from the origin that the frame has room for, each from its
 * top to the next one's; the last goes down to the frame's bottom. *)
let lines (f : t) (classes : string) : line list =
  let n = Texts.length f.text in
  (* the line being laid, from and top, and the ones before it *)
  let from = ref f.org and top = ref (f.rect.top + margin) in
  let last = ref (f.org - 1) and before = ref [] in
  layout f (fun i _ y ->
      if y > !top then begin
        before := line f classes !from i !top y :: !before;
        from := i;
        top := y
      end;
      last := i);
  let final = line f classes !from (min n (!last + 1)) !top f.rect.bottom in
  List.rev (final :: !before)

(* The line l drawn: the paper, the text, the selection inverted. *)
let draw_line (b : Graphics.bitmap) (font : Font.t) (f : t)
    (classes : string) (l : line) : unit =
  let r = f.rect in
  Graphics.draw b r (Color f.paper)
    (Box { r with top = l.top; bottom = l.bottom });
  let a, z = f.sel in
  let x = ref (r.left + margin) in
  for i = l.from to l.til - 1 do
    let w, h = size f i in
    let cell : Graphics.rect =
      { left = !x; top = l.top; right = !x + w; bottom = l.top + h }
    in
    (match Texts.element f.text i with
     | Some e -> e.paint b font cell
     | None ->
         if Texts.get f.text i <> '\n' then
           glyph b font f i !x l.top (if f.ocaml then classes.[i] else ' '));
    if i >= a && i < z then Graphics.draw b r Invert (Box cell);
    x := !x + w
  done

(* The top of the line of l that starts at from; -1 if none does. *)
let top_of (from : int) (l : line list) : int =
  match List.filter (fun (k : line) -> k.from = from) l with
  | k :: _ -> k.top
  | [] -> -1

(* The frame scrolled since it was drawn, when its first line now was
 * shown lower, or the first line shown is now lower: the lines that
 * stay are moved on the screen. The last line is not one of them: the
 * viewer's border is in its rows. *)
let scroll_shown (b : Graphics.bitmap) (f : t) (now : line list) : unit =
  match (f.shown, now) with
  | o :: _, l :: _ -> (
      let up = top_of l.from f.shown and down = top_of o.from now in
      let dy =
        if up >= 0 then l.top - up else if down >= 0 then down - o.top else 0
      in
      let stays (k : line) : bool =
        k.top + dy >= o.top && k.bottom + dy < f.rect.bottom
        && k.bottom < f.rect.bottom
      in
      if dy <> 0 then
        match List.filter stays f.shown with
        | [] -> f.shown <- []
        | k :: rest ->
            let l = k :: rest in
            let bottom = List.fold_left (fun _ k -> k.bottom) 0 l in
            let r = f.rect in
            Graphics.move b { r with top = k.top; bottom } dy;
            f.shown <-
              l |> List.map (fun k ->
                { k with top = k.top + dy; bottom = k.bottom + dy }
              ))
  | _ -> ()

(* The classes of f's characters. opti: kept while the text is the same
 * string, which each edit makes anew (Texts): they were 8 M of the 12 M
 * instructions of a line scrolled in System.ml. *)
let classes (f : t) : string =
  let s = f.text.s in
  if f.ocaml && fst f.colored != s then f.colored <- (s, Syntax.classes s);
  if f.ocaml then snd f.colored else ""

(* Whether the line l is the line o on the screen: in the same place,
 * with the same pixels, which an element's line never is: an element
 * draws what it wants. *)
let same (l : line) (o : line) : bool =
  l.top = o.top && l.bottom = o.bottom && l.key = o.key
  && not (String.contains l.key Texts.element_char)

(*****************************************************************************)
(* The caret *)
(*****************************************************************************)

(* The caret's bar inverted, if shown: drawn, or hidden. *)
let flip_bar (b : Graphics.bitmap) (f : t) : unit =
  match f.bar with
  | Some bar -> Graphics.draw b f.rect Invert (Box bar)
  | None -> ()

let hide_caret (b : Graphics.bitmap) (f : t) : unit =
  flip_bar b f;
  f.bar <- None

(* The frame's last row is left out: the viewer's border is drawn there,
 * over the bar, and inverting it again would not bring the paper
 * back. *)
let show_caret (b : Graphics.bitmap) (f : t) : unit =
  if f.caret >= 0 then
    layout f (fun i x y ->
        if i = f.caret then
          f.bar <-
            Some { left = x - 1; top = y; right = x + 1;
                   bottom = min (y + snd (size f i)) (f.rect.bottom - 1) });
  flip_bar b f

(*****************************************************************************)
(* The frame drawn *)
(*****************************************************************************)

(* What the screen has of the frame is no longer known: something else
 * was drawn there, or the frame has another place. *)
let forget (f : t) : unit =
  f.shown <- [];
  f.bar <- None

(* [draw b font f]: the frame's paper, its text, its selection inverted,
 * its caret a bar. opti: only the lines that are not on the screen
 * already are drawn, once those that only moved are moved; a key typed
 * or a line scrolled is 4 times faster than with the whole frame drawn.
 * An element draws what it wants, so its line is always drawn. *)
let draw (b : Graphics.bitmap) (font : Font.t) (f : t) : unit =
  hide_caret b f;
  let classes = classes f in
  let now = lines f classes in
  scroll_shown b f now;
  (match f.shown with
   | [] -> Graphics.draw b f.rect (Color f.paper) (Box f.rect)
   | _ -> ());
  now |> List.iter (fun l ->
    if not (List.exists (same l) f.shown) then draw_line b font f classes l
  );
  f.shown <- now;
  show_caret b f

(*****************************************************************************)
(* Positions and scrolling *)
(*****************************************************************************)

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
          if Graphics.inside box x y then
            found := Some (e, box)
      | None -> ());
  !found

(* Whether the frame shows the position at. *)
let shows (f : t) (at : int) : bool =
  let s = ref false in
  layout f (fun i _ _ -> if i = at then s := true);
  !s

(* [reveal f at]: the origin moved down, a line at a time, until at is
 * shown. *)
let reveal (f : t) (at : int) : unit =
  while (not (shows f at)) && f.org < at do
    let _, e = Texts.line f.text f.org in
    f.org <- min (e + 1) at
  done

(* [scroll f n]: the origin n lines ('\n') down, or up when n is
 * negative. *)
let rec scroll (f : t) (n : int) : unit =
  match n with
  | _ when n > 0 ->
      let _, e = Texts.line f.text f.org in
      if e < Texts.length f.text then begin
        f.org <- e + 1;
        scroll f (n - 1)
      end
  | _ when n < 0 && f.org > 0 ->
      f.org <- fst (Texts.line f.text (f.org - 1));
      scroll f (n + 1)
  | _ -> ()
