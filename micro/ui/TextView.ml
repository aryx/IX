(*s: micro/ui/TextView.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * A text view: a text shown in a rectangle, from its origin, its
 * lines broken at '\n' and before a word that would pass the right
 * side; with a caret and a selection, both positions in the text. The
 * panes are made of them, a view for the toolbar and one for the body.
 *)

(*****************************************************************************)
(* The views *)
(*****************************************************************************)

(*s: type [[TextView.line]] *)
(* A line as it was drawn: its characters from from to til, til
 * excluded, its rows from top to bottom, and in key all that its pixels
 * come from (its characters, their styles, what is selected). *)
type line = { from : int; til : int; top : int; bottom : int; key : string }
(*e: type [[TextView.line]] *)

(*s: type [[TextView.ground]] *)
(* What a view is drawn on, whose colour is the look's (UI.look#). *)
type ground = Paper | Bar
(*e: type [[TextView.ground]] *)

(*s: type [[TextView.t]] *)
(* Oberon's TextFrames.Frame. *)
type t = {
  text : Texts.t;
  mutable rect : Graphics.rect;
  mutable org : int;  (* the first character shown *)
  mutable caret : int;  (* -1: none *)
  mutable sel : int * int;  (* from, to; empty when from = to *)
  ground : ground;
  (*s: [[TextView.t]] fields, on the screen *)
  mutable shown : line list;  (* its lines there; []: all is to draw *)
  (*e: [[TextView.t]] fields, on the screen *)
  (*s: [[TextView.t]] fields, colors of OCaml *)
  (* how a program is coloured, from its text (Syntax.styles); None for
   * a text that has its own styles *)
  mutable syntax : (string -> string) option;
  mutable colored : string * string;  (* a text, and its syntax's styles *)
  (*e: [[TextView.t]] fields, colors of OCaml *)
  (*s: [[TextView.t]] field, bar of the caret *)
  mutable bar : Graphics.rect option;  (* where it is drawn *)
  (*e: [[TextView.t]] field, bar of the caret *)
}
(*e: type [[TextView.t]] *)

(*s: constants [[TextView]] *)
let margin : int = 4
(*e: constants [[TextView]] *)

(*s: function [[TextView.create]] *)
let create (text : Texts.t) (ground : ground) : t =
  {
    text; rect = { left = 0; top = 0; right = 0; bottom = 0 }; org = 0;
    caret = -1; sel = (0, 0); ground;
    (*s: [[TextView.create()]] on the screen *)
    shown = [];
    (*e: [[TextView.create()]] on the screen *)
    (*s: [[TextView.create()]] colors of OCaml *)
    syntax = None; colored = ("", "");
    (*e: [[TextView.create()]] colors of OCaml *)
    (*s: [[TextView.create()]] bar of the caret *)
    bar = None;
    (*e: [[TextView.create()]] bar of the caret *)
  }
(*e: function [[TextView.create]] *)

(*s: constant [[TextView.selection]] *)
(* The view of the last selection, which commands act on wherever
 * they are clicked, as in Oberon. A left click makes one too, empty,
 * where the caret goes: Edit.insert puts its element there. *)
let selection : t option ref = ref None
(*e: constant [[TextView.selection]] *)

(*s: function [[TextView.size]] *)
(* The box of the character at: an element's, or the font's cell. *)
let size (v : t) (at : int) : int * int =
  match Texts.element v.text at with
  | Some e -> e.size
  | None -> (Font.width, Font.height)
(*e: function [[TextView.size]] *)

(*****************************************************************************)
(* The layout *)
(*****************************************************************************)

(*s: function [[TextView.ends_word]] *)
(* Whether c ends a word: a space, a line's end, an element. *)
let ends_word (c : char) : bool =
  c = ' ' || c = '\n' || c = Texts.element_char
(*e: function [[TextView.ends_word]] *)

(*s: function [[TextView.word]] *)
(* [word v i]: the width of the word from i, up to the line's width. *)
let word (v : t) (i : int) : int =
  let n = Texts.length v.text in
  let width = v.rect.right - v.rect.left - margin in
  let j = ref i in
  while !j < n && (!j - i) * Font.width < width
        && not (ends_word (Texts.get v.text !j)) do
    incr j
  done;
  (!j - i) * Font.width
(*e: function [[TextView.word]] *)

(*s: function [[TextView.layout]] *)
(* Each position from the origin, the text's end included, with the
 * place of its character, while it is within the view: each i x y. A
 * line is as tall as its tallest box, an element's or the font's; the
 * boxes stand on the line's top. *)
let layout (v : t) (each : int -> int -> int -> unit) : unit =
  let r = v.rect in
  let n = Texts.length v.text in
  let left = r.left + margin in
  (* the loop, the position i at x y, h the line's height so far; nested,
   * as the layout is most of a session's time: at the top level, given
   * v and each, a session ran 0.9% more instructions *)
  let rec go (i : int) (x : int) (y : int) (h : int) : unit =
    let w, hi = size v i in
    (* a word that does not fit starts the next line; measured only
     * when it starts in the last 24 columns: a longer one is broken at
     * the side *)
    let need =
      if x + (24 * Font.width) > r.right - margin && i > 0 && i < n
         && Texts.get v.text (i - 1) = ' ' then word v i
      else w in
    if y + hi <= r.bottom && i <= n then
      if x + need > r.right - margin && x > left then
        go i left (y + h) Font.height
      else begin
        each i x y;
        if i < n then
          if Texts.get v.text i = '\n' then
            go (i + 1) left (y + max h hi) Font.height
          else go (i + 1) (x + w) y (max h hi)
      end
  in
  go v.org left (r.top + margin) Font.height
(*e: function [[TextView.layout]] *)

(*****************************************************************************)
(* A character drawn *)
(*****************************************************************************)

(*s: function [[TextView.paper]] *)
let paper (v : t) : int =
  match v.ground with Paper -> UI.look.paper | Bar -> UI.look.bar
(*e: function [[TextView.paper]] *)

(*s: function [[TextView.ink]] *)
(* A style's colour, light and dark, and whether it is strong. A
 * program's are the author's editor's (efuns): its own on the dark
 * paper, made darker on the light one. *)
let ink (l : Texts.style) : int * bool =
  let pick (light : int * int * int) (dark : int * int * int)
      (strong : bool) : int * bool =
    let r, g, b = if UI.look.dark then dark else light in
    (Graphics.rgb r g b, strong)
  in
  match l with
  | Texts.Plain -> (UI.look.ink, false)
  | Texts.Strong -> (UI.look.ink, true)
  | Texts.Heading -> pick (0, 0, 160) (178, 223, 238) true
  | Texts.Emphasis -> pick (160, 0, 0) (250, 128, 114) false
  | Texts.Code -> pick (0, 96, 0) (152, 251, 152) false
  | Texts.Keyword -> pick (192, 96, 0) (255, 165, 0) false
  | Texts.Control -> pick (192, 32, 0) (255, 99, 71) false
  | Texts.Loop -> pick (160, 96, 64) (222, 150, 90) false
  | Texts.Exn -> pick (160, 32, 192) (218, 112, 214) false
  | Texts.Modular -> pick (128, 64, 0) (210, 105, 30) false
  | Texts.Defined -> pick (192, 128, 0) (238, 201, 0) true
  | Texts.Module -> pick (64, 96, 128) (154, 192, 205) false
  | Texts.Constructor -> pick (192, 64, 128) (255, 181, 197) false
  | Texts.Field -> pick (96, 64, 192) (171, 130, 255) false
  | Texts.Number -> pick (160, 160, 0) (205, 205, 0) false
  | Texts.Literal -> pick (32, 128, 64) (60, 179, 113) false
  | Texts.Comment -> pick (128, 128, 128) (190, 190, 190) false
  | Texts.Mark -> pick (192, 192, 192) (105, 105, 105) false
  | Texts.Punctuation -> pick (0, 128, 128) (0, 255, 255) false
  | Texts.Operator -> pick (0, 96, 192) (0, 154, 205) false
  | Texts.Param -> pick (0, 0, 192) (92, 172, 238) false
  | Texts.Local -> pick (0, 160, 224) (135, 206, 255) false
  | Texts.Type -> pick (64, 128, 0) (152, 251, 152) false
  | Texts.Hot -> pick (224, 0, 0) (255, 64, 64) true
  | Texts.Warm -> pick (208, 80, 0) (255, 140, 0) true
  | Texts.Error -> pick (224, 0, 0) (255, 64, 64) false
(*e: function [[TextView.ink]] *)

(*s: function [[TextView.glyph]] *)
(* The character i at x y, in the style l. A style shows by its colour;
 * strong is drawn twice, a pixel apart, a heading is strong and
 * underlined, and so is an error's line (Ide). *)
let glyph (b : Graphics.bitmap) (font : Font.t) (v : t) (i : int) (x : int)
    (y : int) (l : Texts.style) : unit =
  let r = v.rect in
  let c = String.make 1 (Texts.get v.text i) in
  let cell : Graphics.rect =
    { left = x; top = y; right = x + Font.width; bottom = y + Font.height }
  in
  let color, strong = ink l in
  Graphics.draw b r (Color color) (Text (font, (x, y), c));
  if strong then Graphics.draw b r (Color color) (Text (font, (x + 1, y), c));
  if l = Texts.Heading || l = Texts.Error then
    Graphics.draw b r (Color color)
      (Box { cell with top = y + Font.height - 1 })
(*e: function [[TextView.glyph]] *)

(*****************************************************************************)
(* The lines *)
(*****************************************************************************)

(*s: function [[TextView.line]] *)
(* [line v styles from til top bottom]: the line of the characters from
 * from to til, its key made of them, their styles, and where the
 * selection starts and ends in them. *)
let line (v : t) (styles : string) (from : int) (til : int) (top : int)
    (bottom : int) : line =
  (* an empty selection, a click's, is drawn as none: no line to draw *)
  let a, z = if fst v.sel < snd v.sel then v.sel else (0, 0) in
  let key =
    String.concat "\n"
      [ Texts.sub v.text from til;
        String.sub styles from (til - from);
        string_of_int (max from (min a til) - from);
        string_of_int (max from (min z til) - from) ]
  in
  { from; til; top; bottom; key }
(*e: function [[TextView.line]] *)

(*s: function [[TextView.lines]] *)
(* The lines from the origin that the view has room for, each from its
 * top to the next one's; the last goes down to the view's bottom. *)
let lines (v : t) (styles : string) : line list =
  let n = Texts.length v.text in
  (* the line being laid, from and top, and the ones before it *)
  let from = ref v.org and top = ref (v.rect.top + margin) in
  let last = ref (v.org - 1) and before = ref [] in
  layout v (fun i _ y ->
      if y > !top then begin
        before := line v styles !from i !top y :: !before;
        from := i;
        top := y
      end;
      last := i);
  let final = line v styles !from (min n (!last + 1)) !top v.rect.bottom in
  List.rev (final :: !before)
(*e: function [[TextView.lines]] *)

(*s: function [[TextView.draw_line]] *)
(* The line l drawn: the paper, the text, the selection inverted. *)
let draw_line (b : Graphics.bitmap) (font : Font.t) (v : t)
    (styles : string) (l : line) : unit =
  let r = v.rect in
  Graphics.draw b r (Color (paper v))
    (Box { r with top = l.top; bottom = l.bottom });
  let a, z = v.sel in
  let x = ref (r.left + margin) in
  for i = l.from to l.til - 1 do
    let w, h = size v i in
    let cell : Graphics.rect =
      { left = !x; top = l.top; right = !x + w; bottom = l.top + h }
    in
    (match Texts.element v.text i with
     | Some e -> e.paint b font cell
     | None ->
         if Texts.get v.text i <> '\n' then
           glyph b font v i !x l.top (Texts.of_byte styles.[i]));
    if i >= a && i < z then Graphics.draw b r Invert (Box cell);
    x := !x + w
  done
(*e: function [[TextView.draw_line]] *)

(*s: function [[TextView.top_of]] *)
(* The top of the line of l that starts at from; -1 if none does. *)
let top_of (from : int) (l : line list) : int =
  match List.filter (fun (k : line) -> k.from = from) l with
  | k :: _ -> k.top
  | [] -> -1
(*e: function [[TextView.top_of]] *)

(*s: function [[TextView.scroll_shown]] *)
(* The view scrolled since it was drawn, when its first line now was
 * shown lower, or the first line shown is now lower: the lines that
 * stay are moved on the screen. The last line is not one of them: the
 * pane's border is in its rows. *)
let scroll_shown (b : Graphics.bitmap) (v : t) (now : line list) : unit =
  match (v.shown, now) with
  | o :: _, l :: _ -> (
      let up = top_of l.from v.shown and down = top_of o.from now in
      let dy =
        if up >= 0 then l.top - up else if down >= 0 then down - o.top else 0
      in
      let stays (k : line) : bool =
        k.top + dy >= o.top && k.bottom + dy < v.rect.bottom
        && k.bottom < v.rect.bottom
      in
      if dy <> 0 then
        match List.filter stays v.shown with
        | [] -> v.shown <- []
        | k :: rest ->
            let l = k :: rest in
            let bottom = List.fold_left (fun _ k -> k.bottom) 0 l in
            let r = v.rect in
            Graphics.move b { r with top = k.top; bottom } dy;
            v.shown <-
              l |> List.map (fun k ->
                { k with top = k.top + dy; bottom = k.bottom + dy }
              ))
  | _ -> ()
(*e: function [[TextView.scroll_shown]] *)

(*s: function [[TextView.styles]] *)
(* The styles the view shows: its text's, or its syntax's for a program.
 * opti: the syntax's are kept while the text is the same string, which
 * each edit makes anew (Texts): they were 8 M of the 12 M instructions
 * of a line scrolled in Desktop.ml. *)
let styles (v : t) : string =
  let s = v.text.s in
  match v.syntax with
  | None -> v.text.styles
  | Some f ->
      if fst v.colored != s then v.colored <- (s, f s);
      snd v.colored
(*e: function [[TextView.styles]] *)

(*s: function [[TextView.same]] *)
(* Whether the line l is the line o on the screen: in the same place,
 * with the same pixels, which an element's line never is: an element
 * draws what it wants. *)
let same (l : line) (o : line) : bool =
  l.top = o.top && l.bottom = o.bottom && l.key = o.key
  && not (String.contains l.key Texts.element_char)
(*e: function [[TextView.same]] *)

(*****************************************************************************)
(* The caret *)
(*****************************************************************************)

(*s: function [[TextView.flip_bar]] *)
(* The caret's bar inverted, if shown: drawn, or hidden. *)
let flip_bar (b : Graphics.bitmap) (v : t) : unit =
  match v.bar with
  | Some bar -> Graphics.draw b v.rect Invert (Box bar)
  | None -> ()
(*e: function [[TextView.flip_bar]] *)

(*s: function [[TextView.hide_caret]] *)
let hide_caret (b : Graphics.bitmap) (v : t) : unit =
  flip_bar b v;
  v.bar <- None
(*e: function [[TextView.hide_caret]] *)

(*s: function [[TextView.show_caret]] *)
(* The view's last row is left out: the pane's border is drawn there,
 * over the bar, and inverting it again would not bring the paper
 * back. *)
let show_caret (b : Graphics.bitmap) (v : t) : unit =
  if v.caret >= 0 then
    layout v (fun i x y ->
        if i = v.caret then
          v.bar <-
            Some { left = x - 1; top = y; right = x + 1;
                   bottom = min (y + snd (size v i)) (v.rect.bottom - 1) });
  flip_bar b v
(*e: function [[TextView.show_caret]] *)

(*****************************************************************************)
(* The view drawn *)
(*****************************************************************************)

(*s: function [[TextView.forget]] *)
(* What the screen has of the view is no longer known: something else
 * was drawn there, or the view has another place. *)
let forget (v : t) : unit =
  v.shown <- [];
  v.bar <- None
(*e: function [[TextView.forget]] *)

(*s: function [[TextView.draw]] *)
(* [draw b font v]: the view's paper, its text, its selection inverted,
 * its caret a bar. opti: only the lines that are not on the screen
 * already are drawn, once those that only moved are moved; a key typed
 * or a line scrolled is 4 times faster than with the whole view drawn.
 * An element draws what it wants, so its line is always drawn. *)
let draw (b : Graphics.bitmap) (font : Font.t) (v : t) : unit =
  hide_caret b v;
  let styles = styles v in
  let now = lines v styles in
  scroll_shown b v now;
  (match v.shown with
   | [] -> Graphics.draw b v.rect (Color (paper v)) (Box v.rect)
   | _ -> ());
  now |> List.iter (fun l ->
    if not (List.exists (same l) v.shown) then draw_line b font v styles l
  );
  v.shown <- now;
  show_caret b v
(*e: function [[TextView.draw]] *)

(*****************************************************************************)
(* Positions and scrolling *)
(*****************************************************************************)

(*s: function [[TextView.locate]] *)
(* The last position of the line at y whose place is left of x, or the
 * line's first. *)
let locate (v : t) (x : int) (y : int) : int =
  let found = ref (-1) in
  layout v (fun i px py ->
      if y >= py && y < py + snd (size v i) && (px <= x || !found < 0) then
        found := i);
  if !found < 0 then Texts.length v.text else !found
(*e: function [[TextView.locate]] *)

(*s: function [[TextView.hit]] *)
(* The element at x y, if there is one, and its box. *)
let hit (v : t) (x : int) (y : int) : (UI.element * Graphics.rect) option =
  let found = ref None in
  layout v (fun i px py ->
      match Texts.element v.text i with
      | Some e ->
          let w, h = e.size in
          let box : Graphics.rect =
            { left = px; top = py; right = px + w; bottom = py + h }
          in
          if Graphics.inside box x y then
            found := Some (e, box)
      | None -> ());
  !found
(*e: function [[TextView.hit]] *)

(*s: function [[TextView.shows]] *)
(* Whether the view shows the position at, and where its second row
 * starts, -1 when it has one row. *)
let shows (v : t) (at : int) : bool * int =
  let shown = ref false and second = ref (-1) in
  layout v (fun (i : int) _ (y : int) ->
    if i = at then shown := true;
    if !second < 0 && y > v.rect.top + margin then second := i
  );
  (!shown, !second)
(*e: function [[TextView.shows]] *)

(*s: function [[TextView.reveal]] *)
(* [reveal v at]: the origin moved down, a row at a time, until at is
 * shown. Not a line at a time: a line can be longer than the view (the
 * list of all the files, in the Log), which would jump over it. *)
let rec reveal (v : t) (at : int) : unit =
  let shown, second = shows v at in
  if (not shown) && v.org < at then begin
    let next =
      if second >= 0 then second else snd (Texts.line v.text v.org) + 1 in
    v.org <- min next at;
    reveal v at
  end
(*e: function [[TextView.reveal]] *)

(*s: function [[TextView.scroll]] *)
(* [scroll v n]: the origin n lines ('\n') down, or up when n is
 * negative. *)
let rec scroll (v : t) (n : int) : unit =
  match n with
  | _ when n > 0 ->
      let _, e = Texts.line v.text v.org in
      if e < Texts.length v.text then begin
        v.org <- e + 1;
        scroll v (n - 1)
      end
  | _ when n < 0 && v.org > 0 ->
      v.org <- fst (Texts.line v.text (v.org - 1));
      scroll v (n + 1)
  | _ -> ()
(*e: function [[TextView.scroll]] *)
(*e: micro/ui/TextView.ml *)
