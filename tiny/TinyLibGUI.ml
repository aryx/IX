(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyLibGUI.mli *)

module D = TinyLibDraw
module TSys = TinyLibSystem
module P = TinyLibPlayground

(* a text; a text in a box, at its right; a field typed in, and the
 * message of another text; a button and the message it sends; widgets
 * side by side, the same width each; widgets one under the other *)
type 'msg widget =
  | Label of string
  | Field of string
  | Input of string * (string -> 'msg)
  | Button of string * 'msg
  | Row of 'msg widget list
  | Col of 'msg widget list

(* a program: its first model, the model as widgets, the model after a
 * message, a key's messages *)
type ('m, 'msg) gui = {
  init : 'm;
  view : 'm -> 'msg widget;
  update : 'msg -> 'm -> 'm;
  key : P.key -> 'msg list;
}

(* a box: x, y, width, height, in pixels *)
type box = int * int * int * int

(* what a box does with the mouse or the keys: a button's message; a
 * field's text, and the message of another one *)
type 'msg action = Send of 'msg | Edit of string * (string -> 'msg)

(* the boxes that answer the mouse or the keys, each with its action *)
type 'msg boxes = (box * 'msg action) list

(* a point in the window, in pixels *)
type point = int * int

(* what is kept under the model: where the mouse's button went down
 * (None: it is up), where the mouse is, where its button last went
 * down (the field there has the keys; None: no field has them). *)
type mouse = { m_down : point option; m_at : point; m_focus : point option }

let up = { m_down = None; m_at = (-1, -1); m_focus = None }

(*****************************************************************************)
(* The layout *)
(*****************************************************************************)

(* between two widgets, and around them all; the greys *)
let gap = 4
let edge = 8
let face = P.grey 12
let light = P.grey 15
let dark = P.grey 6
let selected = 3          (* the palette's blue: an open menu, its item *)

(* The size a widget asks for, from its leaves up: a text's (8 by 16 a
 * character) and its margins, a field typed in ten characters at
 * least; a row as many times its widest widget; a column its widest
 * widget, the heights added *)
let rec size widget =
  match widget with
  | Label s -> (8 * String.length s) + 8, 24
  | Field s -> (8 * String.length s) + 8, 24
  | Input (s, _) -> (8 * max 10 (String.length s + 1)) + 8, 24
  | Button (s, _) -> (8 * String.length s) + 24, 28
  | Row l -> let (w, h) = widest l in (List.length l * (w + gap)) - gap, h
  | Col l ->
      fst (widest l),
      List.fold_left (fun h c -> h + snd (size c) + gap) (-gap) l

and widest l =
  List.fold_left (fun (w, h) c ->
    let (cw, ch) = size c in
    max w cw, max h ch) (0, 0) l

let inside x y ((x0, y0, w, h) : box) =
  x >= x0 && y >= y0 && x < x0 + w && y < y0 + h

(* a point, when there is one, in a box *)
let inside_at (p : point option) box =
  match p with Some (x, y) -> inside x y box | None -> false

(* whether the field in this box has the keys *)
let focused (m : mouse) box = inside_at m.m_focus box

(* a text in a white box, tx from its left *)
let boxed x y w h tx s =
  P.Move (x, y, P.Group [
    P.Rect (dark, w, h);
    P.Move (1, 1, P.Rect (light, w - 2, h - 2));
    P.Move (tx, 4, P.Words (P.black, s)) ])

(* The place a widget is given, from the root down: a shape for each
 * text, field and button there (its first rectangle is all its box),
 * and the boxes that answer the mouse or the keys, each with what it
 * does. A row shares its width, a column gives all of it and each
 * widget the height it asked for. A button has two edges lit and two
 * in the shade. The mouse is not asked: [over] has what it changes. *)
let rec place x y w h widget =
  match widget with
  | Label s ->
      [ P.Move (x, y,
        P.Group [ P.Rect (face, w, h); P.Move (4, 4, P.Words (P.black, s)) ])
      ], []
  | Field s -> [ boxed x y w h (w - 4 - (8 * String.length s)) s ], []
  | Input (s, f) -> [ boxed x y w h 4 s ], [ (x, y, w, h), Edit (s, f) ]
  | Button (s, msg) ->
      let words =
        P.Move ((w - (8 * String.length s)) / 2, (h - 16) / 2,
          P.Words (P.black, s))
      in
      [ P.Move (x, y, P.Group [
          P.Rect (dark, w, h);
          P.Rect (light, w - 2, h - 2);
          P.Move (2, 2, P.Rect (face, w - 4, h - 4));
          words ]) ],
      [ (x, y, w, h), Send msg ]
  | Row l ->
      let cw = (w + gap) / List.length l in
      each (fun _ -> cw - gap, h) (fun (cw, _) -> cw + gap, 0) x y l
  | Col l -> each (fun c -> w, snd (size c)) (fun (_, ch) -> 0, ch + gap) x y l

(* a list's widgets one after the other: the size each is given, how
 * far the next one is *)
and each given next x y l =
  match l with
  | [] -> [], []
  | c :: rest ->
      let (w, h) = given c in
      let (shapes, boxes) = place x y w h c in
      let (dx, dy) = next (w, h) in
      let (shapes', boxes') = each given next (x + dx) (y + dy) rest in
      shapes @ shapes', boxes @ boxes'

(* a model's widgets, at the size they ask for *)
let laid (g : ('m, 'msg) gui) model =
  let v = g.view model in
  let (w, h) = size v in
  place edge edge w h v

(* What the mouse alone changes, drawn over the widgets, each with the
 * box it is in: the button held (the mouse went down in it and is
 * still in it), its edges the other way round; the caret of the field
 * that has the keys, after its text *)
let over (boxes : 'msg boxes) m =
  List.concat (List.map (fun ((x, y, w, h), action) ->
    let box = x, y, w, h in
    match action with
    | Send _ ->
        if inside_at m.m_down box && inside_at (Some m.m_at) box then
          [ box, P.Move (x, y, P.Group [
              P.Rect (dark, w - 2, 2);
              P.Rect (dark, 2, h - 2);
              P.Move (0, h - 2, P.Rect (light, w, 2));
              P.Move (w - 2, 0, P.Rect (light, 2, h)) ]) ]
        else []
    | Edit (s, _) ->
        if focused m box then
          [ box,
            P.Move (x + 4 + (8 * String.length s), y + 4,
              P.Rect (P.black, 2, 16)) ]
        else []) boxes)

(*****************************************************************************)
(* The picture *)
(*****************************************************************************)

(* The shapes of two lists that are not, at their place, in the other:
 * those of the first, those of the second (one pass: a comparison of
 * two shapes that are equal is the dear one, some 2,500 instructions) *)
let rec differ shown now =
  match shown, now with
  | was :: a, s :: b ->
      let (olds, news) = differ a b in
      if was = s then olds, news else was :: olds, s :: news
  | olds, news -> olds, news

(* On the window, what is to draw after the shapes shown and what was
 * over them: a shape that had something over it counts as gone; the
 * boxes of those that are no longer are given back to the ground,
 * then the new ones drawn, then what is over them now. A button
 * pressed is its four edges, whatever the widgets. Every shape drawn
 * at each picture would be some eighty messages a click, and a click
 * shorter than them would be lost. *)
let redraw caps shown was now is =
  let at (x, y, w, h) s =
    match s with
    | P.Move (sx, sy, P.Group (P.Rect (_, sw, sh) :: _)) ->
        sx = x && sy = y && sw = w && sh = h
    | _ -> false
  in
  let shown =
    List.map (fun s ->
      if List.exists (fun (box, _) -> at box s) was then P.Group [] else s)
        shown
  in
  let blank s =
    match s with
    | P.Move (x, y, P.Group (P.Rect (_, w, h) :: _)) ->
      P.Move (x, y, P.Rect (face, w, h))
    | s -> s
  in
  let (olds, news) = differ shown now in
  List.iter (fun s -> P.draw 0 0 0 (blank s)) olds;
  List.iter (P.draw 0 0 0) news;
  List.iter (fun (_, s) -> P.draw 0 0 0 s) is;
  P.flush caps

(*****************************************************************************)
(* The mouse, the keys *)
(*****************************************************************************)

(* The mouse at (x, y), its buttons b, over these boxes: the model and
 * the mouse after. The left button down: where it went down is kept.
 * Up again: the button it went down in, if the mouse is still in it,
 * sends its message (so a press is taken back by leaving the button).
 * A mouse that moves with its button up is the same mouse, the same
 * value. *)
let mouse (update : 'msg -> 'm -> 'm) (boxes : 'msg boxes) model (m : mouse) x y b =
  if b land 1 = 1 then
    model,
    (match m.m_down with
     | None -> { m_down = Some (x, y); m_at = (x, y); m_focus = Some (x, y) }
     | Some _ -> { m with m_at = (x, y) })
  else
    match m.m_down with
    | None -> model, m
    | Some _ ->
        List.fold_left (fun model (box, action) ->
          match action with
          | Send msg when inside_at m.m_down box && inside x y box ->
              update msg model
          | _ -> model) model boxes,
        { m with m_down = None; m_at = (x, y) }

(* the fields that have the keys (one, or none): where the mouse's
 * button last went down *)
let editing boxes m =
  List.filter (fun (box, action) ->
    match action with
    | Edit _ -> focused m box
    | Send _ -> false) boxes

(* A key: the field that has the keys sends its text with the
 * character more, or one less at a backspace; with no such field, the
 * program's messages for the key, one after the other *)
let key (update : 'msg -> 'm -> 'm) (keys : P.key -> 'msg list) (boxes : 'msg boxes) model m
    (k : P.key) =
  match editing boxes m, k with
  | (_, Edit (s, f)) :: _, P.Backspace ->
      if s = "" then model
      else update (f (String.sub s 0 (String.length s - 1))) model
  | (_, Edit (s, f)) :: _, P.Char c when c >= ' ' && c < '\127' ->
      update (f (s ^ String.make 1 c)) model
  | (_, Edit _) :: _, _ -> model
  | _ -> List.fold_left (fun model msg -> update msg model) model (keys k)

(*****************************************************************************)
(* The loop *)
(*****************************************************************************)

(* what a loop waits on (TSys.ready's descriptors): the keys and the
 * mouse *)
let keys_and_mouse caps = [ TSys.fd_stdin caps; TSys.fd_mouse caps ]

(* The program, until an Escape, a q that no field takes, or the keys'
 * end: what changed drawn (the widgets when the model's are other
 * ones, what is over them when the mouse changed it), then the keys or
 * the mouse waited for, whichever is first. The widgets are made and
 * placed when the model is another one, and after each key that makes
 * it so: the next key is the new field's. *)
let run caps (g : ('m, 'msg) gui) =
  let fds = keys_and_mouse caps in
  let rec loop model m view shown was =
    let (now, boxes) = view in
    let is = over boxes m in
    if now != shown || is <> was then redraw caps shown was now is;
    if TSys.ready fds None = Some (TSys.fd_stdin caps) then begin
      let s = TSys.read (TSys.fd_stdin caps) 16 in
      let rec typed i model view =
        if i >= String.length s then loop model m view now is
        else
          let no_field =
            match editing (snd view) m with [] -> true | _ -> false in
          if s.[i] = '\027' || (s.[i] = 'q' && no_field) then Exit.OK
          else
            let model' = key g.update g.key (snd view) model m (P.key_of_byte s.[i]) in
            typed (i + 1) model'
              (if model' != model then laid g model' else view)
      in
      if s = "" then Exit.OK else typed 0 model view
    end
    else
      match D.mouse_event (TSys.read (TSys.fd_mouse caps) 12) with
      | None -> Exit.OK
      | Some e ->
          let (model', m') = mouse g.update boxes model m e.mo_x e.mo_y e.mo_buttons in
          let view' = if model' != model then laid g model' else view in
          loop model' m' view' now is
  in
  P.draw 0 0 0 (P.Rect (face, D.screen_w, D.screen_h));
  loop g.init up (laid g g.init) [] []

(*****************************************************************************)
(* Pull-down menus *)
(*****************************************************************************)

(* A bar of menus is a list, each menu a title and its items, each item
 * a text and the message it sends. What is kept under the model, as
 * for the mouse of the widgets: the menu open, the item under the mouse
 * in it, the buttons as last seen. *)
type menu_state = {
  mutable opened : int option;
  mutable item : int option;
  mutable held : int;
}
type 'msg menu_answer = Ignored | Taken | Picked of 'msg
type 'msg menus = (string * (string * 'msg) list) list

let menu_closed () = { opened = None; item = None; held = 0 }
let bar_height = 18

let title_width t = (8 * String.length t) + 16
let rec title_x menus i =
  match menus with
  | (t, _) :: rest -> if i = 0 then 0 else title_width t + title_x rest (i - 1)
  | [] -> 0
let rec title_at menus x i at : int option =
  match menus with
  | (t, _) :: rest ->
      if x >= at && x < at + title_width t then Some i
      else title_at rest x (i + 1) (at + title_width t)
  | [] -> None
let list_width items =
  16 + (8 * List.fold_left (fun m (s, _) -> max m (String.length s)) 0 items)

(* the item of the open menu under (x, y) *)
let item_at menus st x y : int option =
  match st.opened with
  | None -> None
  | Some opened ->
      let (_, items) = List.nth menus opened
      and x0 = title_x menus opened in
      let n = List.length items in
      if x >= x0 && x < x0 + list_width items
         && y >= bar_height && y < bar_height + (16 * n) + 4
      then Some (min (n - 1) ((y - bar_height - 2) / 16))
      else None

(* The mouse at (x, y), its buttons b: whether the menus take it, and
 * the message of an item chosen. A press on a title opens its menu;
 * the button held, the mouse goes along the titles and down the
 * items; let go on an item, it is chosen. Let go on the title, the
 * menu stays open, for a click on an item (a click elsewhere closes
 * it). The mouse is a place, not its history (a press and a let go far
 * apart may be all that is seen), so what counts is where the mouse
 * is when the button goes up. *)
let menu_mouse menus st x y b =
  let pressed = b land 1 <> 0 && st.held land 1 = 0
  and released = b land 1 = 0 && st.held land 1 <> 0 in
  st.held <- b;
  let title = if y < bar_height then title_at menus x 0 0 else None
  and item = item_at menus st x y in
  match st.opened, title, item with
  | None, _, _ ->
      if pressed && y < bar_height then
        (st.opened <- title; st.item <- None; Taken)
      else Ignored
  | Some _, Some _, _ when b land 1 <> 0 ->
      (if pressed && title = st.opened then st.opened <- None
       else if title <> st.opened then (st.opened <- title; st.item <- None));
      Taken
  | Some opened, _, Some i when released ->
      let (_, items) = List.nth menus opened in
      st.opened <- None; st.item <- None;
      Picked (snd (List.nth items i))
  | Some _, _, _
    when (released && y >= bar_height) || (pressed && item = None) ->
      st.opened <- None; st.item <- None; Taken
  | Some _, _, _ -> st.item <- item; Taken

(* The bar, the width of the window, and the open menu under its title,
 * the item under the mouse in white on blue; two groups, so that a
 * menu opening does not redraw the bar *)
let menu_view width menus st =
  let rec titles l i x =
    match l with
    | (t, _) :: rest ->
        (if st.opened = Some i then
           [ P.Move (x, 0, P.Rect (selected, title_width t, bar_height - 1));
             P.Move (x + 8, 1, P.Words (light, t)) ]
         else [ P.Move (x + 8, 1, P.Words (P.black, t)) ])
        @ titles rest (i + 1) (x + title_width t)
    | [] -> [] in
  let rec rows l k w =
    match l with
    | (s, _) :: rest ->
        (if st.item = Some k then
           [ P.Move (1, 2 + (16 * k), P.Rect (selected, w - 2, 16));
             P.Move (8, 2 + (16 * k), P.Words (light, s)) ]
         else [ P.Move (8, 2 + (16 * k), P.Words (P.black, s)) ])
        @ rows rest (k + 1) w
    | [] -> [] in
  let opened =
    match st.opened with
    | None -> []
    | Some opened ->
        let (_, items) = List.nth menus opened in
        let w = list_width items and h = (16 * List.length items) + 4 in
        [ P.Move (title_x menus opened, bar_height,
            P.Group (P.Rect (P.black, w, h)
                   :: P.Move (1, 1, P.Rect (light, w - 2, h - 2))
                   :: rows items 0 w)) ] in
  [ P.Group (P.Rect (face, width, bar_height - 1)
           :: P.Move (0, bar_height - 1, P.Rect (dark, width, 1))
           :: titles menus 0 0);
    P.Group opened ]

(*****************************************************************************)
(* A program that draws its whole window *)
(*****************************************************************************)

(* Below the widgets: a program that makes its picture itself (emacs,
 * the office). Its first model, given its window's size; its picture,
 * as shapes; a key, and the next model, or None to end; the mouse at
 * (x, y) with its buttons, and the next model, or None; the model for
 * its window given another size *)
type 'm canvas = {
  first : int -> int -> 'm;
  sized : int -> int -> 'm -> 'm;
  picture : 'm -> P.shape list;
  typed : P.key -> 'm -> 'm option;
  moved : int -> int -> int -> 'm -> 'm option;
}

(* The window's size in pixels: an ENQ printed (ASCII's enquiry, 5),
 * which tiny-windows answers in the window's mouse box as a mouse at
 * (width, height) with the buttons -1; on the console no one answers in
 * half a second, and the window is the screen *)
let window_size caps =
  TSys.write (TSys.fd_stdout caps) "\005";
  let until = TSys.millis caps + 500 in
  let rec answer () =
    if TSys.ready [ TSys.fd_mouse caps ] (Some until) = None then
      D.screen_w, D.screen_h
    else
      match D.mouse_event (TSys.read (TSys.fd_mouse caps) 12) with
      | Some e when e.mo_buttons = -1 -> e.mo_x, e.mo_y
      | _ -> answer () in
  answer ()

(* a shape's leaves, each a rectangle, a polygon, an ellipse or words at its place in the
 * window, in their order, on acc *)
let rec leaves x y s acc =
  match s with
  | P.Move (dx, dy, s) -> leaves (x + dx) (y + dy) s acc
  | P.Group l -> List.fold_right (fun s acc -> leaves x y s acc) l acc
  | leaf -> (x, y, leaf) :: acc

(* a rectangle by its corners, x0, y0 in it, x1, y1 just out: what is
 * erased and what it meets (a box, above, is x, y, width, height) *)
type area = int * int * int * int

(* the area a leaf covers *)
let area_of (x, y, leaf) : area =
  match leaf with
  | P.Rect (_, w, h) -> x, y, x + w, y + h
  | P.Polygon (_, []) -> x, y, x, y
  | P.Polygon (_, (px, py) :: points) ->
      (* its corners' box *)
      List.fold_left (fun (x0, y0, x1, y1) (px, py) ->
        min x0 (x + px), min y0 (y + py), max x1 (x + px), max y1 (y + py))
        (x + px, y + py, x + px, y + py) points
  | P.Ellipse (_, w, h) -> x, y, x + w, y + h
  | P.Disc (_, w, h) -> x, y, x + w, y + h
  | P.Words (c, s) ->
      x, y, x + (P.char_width c * String.length s) + P.overhang c,
        y + P.char_height c
  | _ -> x, y, x, y

let meets ((x0, y0, x1, y1) : area) ((a0, b0, a1, b1) : area) =
  x0 < a1 && a0 < x1 && y0 < b1 && b0 < y1

(* what of a new leaf is to be drawn: all of it; nothing (unless an
 * erasing uncovers it); its words from the p-th character up to the
 * q-th. *)
type drawn = Whole | Untouched | Chars of int * int

(* the characters two texts begin with *)
let rec common a b i =
  if i < String.length a && i < String.length b && a.[i] = b.[i] then
    common a b (i + 1)
  else i

(* a rectangle to erase, once (a cursor's cell and its character are
 * two leaves at one place) *)
let once r erased = if List.mem r erased then erased else r :: erased

(* the characters two texts of the same length end with, from i down *)
let rec common_end a b i =
  if i > 0 && a.[i - 1] = b.[i - 1] then common_end a b (i - 1) else i

(* Two shapes' leaves compared at each place: the areas where an old
 * leaf is to be erased, on erased; each new leaf with what of it is to
 * be drawn, on marked. Of words of the same colour at the same place, only the
 * characters between what they begin with and, of the same length,
 * what they end with: typing at a line's end draws a character, and a
 * mode line's column number one or two (emacs.ml's comparison, before) *)
let rec compare_leaves olds news erased marked =
  match olds, news with
  | o :: os, n :: ns ->
      let erased, mark =
        if o = n then erased, Untouched
        else
          match o, n with
          | (x, y, P.Words (c, s)), (x', y', P.Words (c', s'))
            when x = x' && y = y' && c = c' && c < 256 ->
              let p = common s s' 0
              and m = String.length s
              and m' = String.length s' in
              let q = if m = m' then common_end s s' m else max m m' in
              (if min q m > p then
                 once (x + (8 * p), y, x + (8 * min q m), y + 16) erased
               else erased),
              (if min q m' > p then Chars (p, min q m') else Untouched)
          | _ -> once (area_of o) erased, Whole in
      compare_leaves os ns erased ((n, mark) :: marked)
  | o :: os, [] -> compare_leaves os [] (once (area_of o) erased) marked
  | [], n :: ns -> compare_leaves [] ns erased ((n, Whole) :: marked)
  | [], [] -> erased, marked

(* spans of characters, (from, up to), as few: those that meet made one *)
let spans (l : (int * int) list) : (int * int) list =
  let add acc (i, j) =
    let meet = List.filter (fun (a, b) -> a <= j && i <= b) acc
    and apart = List.filter (fun (a, b) -> not (a <= j && i <= b)) acc in
    List.fold_left (fun (i, j) (a, b) -> min i a, max j b) (i, j) meet
    :: apart in
  List.filter (fun (i, j) -> j > i) (List.fold_left add [] l)

(* a leaf drawn: all of it, or its words from the p-th character up to
 * the q-th; and where an erasing uncovered it, there only: a rectangle
 * (the ground meets every erasing, and drawn whole it would wipe what
 * is on it), the characters in the columns it met *)
let paint (erased : area list) (l, (mark : drawn)) =
  let (x, y, leaf) = l in
  if mark = Whole then P.draw 0 x y leaf
  else
    match leaf with
    | P.Rect (c, _, _) ->
        let (x0, y0, x1, y1) = area_of l in
        List.iter (fun r ->
          let (a0, b0, a1, b1) = r in
          if meets (x0, y0, x1, y1) r then
            P.draw 0 (max x0 a0) (max y0 b0)
              (P.Rect (c, min x1 a1 - max x0 a0, min y1 b1 - max y0 b0))) erased
    | P.Words (c, _) when c >= 256 ->
        (* a styled text (a character of another size, a slant over the
         * next): all of it, where it changed or was uncovered *)
        if mark <> Untouched || List.exists (meets (area_of l)) erased then
          P.draw 0 x y leaf
    | P.Polygon _ | P.Ellipse _ | P.Disc _ ->
        (* all of it too, when an erasing uncovered some of it: a slanted
         * edge or a curve cannot be cut to a rectangle as a [Rect] is *)
        if List.exists (meets (area_of l)) erased then P.draw 0 x y leaf
    | P.Words (c, s) ->
        (* its characters that changed, and those an erasing uncovered
         * (the columns it met: a cursor that moved, one character),
         * each span drawn once *)
        let (x0, y0, x1, y1) = area_of l in
        let uncovered = List.concat (List.map (fun r ->
          let (a0, _, a1, _) = r in
          if meets (x0, y0, x1, y1) r then
            [ (max x0 a0 - x) / 8,
              min (String.length s) ((min x1 a1 - x + 7) / 8) ]
          else []) erased) in
        List.iter (fun (i, j) ->
          P.draw 0 (x + (8 * i)) y (P.Words (c, String.sub s i (j - i))))
          (spans
             ((match mark with Chars (p, q) -> [ p, q ] | _ -> []) @ uncovered))
    | _ -> ()

(* What changed between two pictures, drawn: each shape's leaves
 * compared with the old shape's at its place (a key in a box of the
 * office changes a line of it, not the page), the old ones erased by
 * what is under them, the new ones drawn, in the picture's order. The
 * first shape is the ground, under all. A picture is kept with its
 * leaves: a shape that is the very same as the old one at its place (a
 * program that kept it: the editor keeps a line's) is not looked into
 * again *)
(* a picture's shape as it is compared: changed, its leaves each with
 * what of it is to be drawn; the same, its leaves and their box (looked
 * into only when an erasing meets the box) *)
type part =
  | Changed of ((int * int * P.shape) * drawn) list
  | Same of (int * int * P.shape) list * area

let repaint_leaves caps shown now =
  let rec pairs olds news erased parts =
    match olds, news with
    | (o, _, _) :: os, (n, nl, b) :: ns when o == n ->
        pairs os ns erased (Same (nl, b) :: parts)
    | (_, ol, _) :: os, (_, nl, _) :: ns ->
        let e, m = compare_leaves ol nl erased [] in
        pairs os ns e (Changed (List.rev m) :: parts)
    | (_, ol, _) :: os, [] ->
        let e, _ = compare_leaves ol [] erased [] in
        pairs os [] e parts
    | [], (_, nl, _) :: ns ->
        let e, m = compare_leaves [] nl erased [] in
        pairs [] ns e (Changed (List.rev m) :: parts)
    | [], [] -> erased, parts in
  let erased, parts = pairs shown now [] [] in
  let drawn (_, mark) = mark <> Untouched in
  if erased <> []
     || List.exists (fun part ->
          match part with
          | Changed m -> List.exists drawn m
          | Same _ -> false) parts
  then begin
    List.iter (fun part ->
      match part with
      | Changed m -> List.iter (paint erased) m
      | Same (l, b) ->
          if List.exists (meets b) erased then
            List.iter (fun leaf -> paint erased (leaf, Untouched)) l)
      (List.rev parts);
    P.flush caps
  end

(* a shape with its leaves and their box: the old ones when it is the
 * very same *)
let fresh n =
  let l = leaves 0 0 n [] in
  let b =
    List.fold_left (fun (x0, y0, x1, y1) leaf ->
      let (a0, b0, a1, b1) = area_of leaf in
      min x0 a0, min y0 b0, max x1 a1, max y1 b1)
      (max_int, max_int, min_int, min_int) l in
  (n, l, b)

let rec with_leaves olds news =
  match olds, news with
  | (o, ol, ob) :: os, n :: ns ->
      (if o == n then (n, ol, ob) else fresh n) :: with_leaves os ns
  | [], n :: ns -> fresh n :: with_leaves [] ns
  | _, [] -> []

(* run_canvas does it itself, keeping the leaves for the next change *)
let repaint caps shown now =
  let olds = with_leaves [] shown in
  repaint_leaves caps olds (with_leaves olds now)
[@@for_testing]

(* The program, until its typed says None or the keys end: its picture
 * drawn where it changed, then the keys or the mouse waited for. The
 * console is raw meanwhile (rawcons): its ^C is a key, not the kill of
 * every process (emacs's C-x C-c). At the end the window is white. *)
let run_canvas caps (c : 'm canvas) =
  let size = window_size caps in
  TSys.raw_console caps true;
  let fds = keys_and_mouse caps in
  let rec loop size model shown =
    let now = with_leaves shown (c.picture model) in
    repaint_leaves caps shown now;
    if TSys.ready fds None = Some (TSys.fd_stdin caps) then begin
      let s = TSys.read (TSys.fd_stdin caps) 16 in
      let rec typed i model =
        if i >= String.length s then loop size model now
        else
          match c.typed (P.key_of_byte s.[i]) model with
          | Some m -> typed (i + 1) m
          | None -> () in
      if s <> "" then typed 0 model
    end
    else begin
      match D.mouse_event (TSys.read (TSys.fd_mouse caps) 16) with
      | Some e ->
          (* the window given another size, which its mouse says *)
          let size', model =
            match e.mo_size with
            | Some s when s <> size -> s, c.sized (fst s) (snd s) model
            | _ -> size, model in
          (* (an ENQ's answer, the buttons -1, is not the program's) *)
          if e.mo_buttons < 0 then loop size' model now
          else
            (match c.moved e.mo_x e.mo_y e.mo_buttons model with
             | Some m -> loop size' m now
             | None -> ())
      | None -> ()
    end in
  loop size (c.first (fst size) (snd size)) [];
  P.draw 0 0 0 (P.Rect (P.white, D.screen_w, D.screen_h));
  P.flush caps;
  TSys.raw_console caps false
