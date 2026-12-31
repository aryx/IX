(*s: micro/ui/Panes.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The panes, after Oberon's viewers: the screen is cut in two columns,
 * the user's on the left (two thirds) and the system's on the right,
 * and a column into panes one above the other. A pane shows a text: its
 * toolbar, a line with its name and commands, over its body. A new
 * pane takes the lower half of the tallest pane of its column; a pane
 * closed gives its place to its neighbour.
 *
 *     +--------------------------+-------------+
 *     | notes | Edit.save        | Launcher    |
 *     | ...                      | 1 + 2 ...   |
 *     +--------------------------+-------------+
 *     | hello.ml | ...           | Log         |
 *     | ...                      | - : int = 3 |
 *     +--------------------------+-------------+
 *
 * There is one screen, so the panes are this module's state. The
 * current pane is the one a command was run from, which the
 * commands act on (Edit.save writes its text).
 *
 * dropped:
 * Against t-IX's windows (TinyWindows): windows that overlap, swept,
 * moved and resized with the mouse, a pane here taking its place in a
 * column; the window system as a program of its own, whose windows'
 * programs think they have the screen, a pane here being the one
 * program's data; a window's image apart, composed back to front; and a
 * window system run in one of its windows.
 *)

(*****************************************************************************)
(* The panes *)
(*****************************************************************************)

(*s: type [[Panes.column]] *)
(* The user's column, on the left, and the system's, on the right:
 * Oberon's tracks. *)
type column = Left | Right
(*e: type [[Panes.column]] *)

(*s: type [[Panes.pane]] *)
(* Oberon's Viewer. *)
type pane = {
  name : string;
  toolbar : TextView.t;  (* Oberon's menu frame *)
  body : TextView.t;  (* an application's: no text, its rect the area *)
  (* an application's: its body drawn, clicked, typed in and given the
   * time by an element as a page's, its size the pane's *)
  app : UI.element option;
  enter : (string -> string) option;  (* a shell's: its line's answer *)
  column : column;
  mutable top : int;
  mutable bottom : int;
}
(*e: type [[Panes.pane]] *)

(*s: variables [[Panes]] *)
let width_ : int ref = ref 0
let height_ : int ref = ref 0
let panes_ : pane list ref = ref []
let current_ : pane option ref = ref None
let moved_ : bool ref = ref true  (* a pane opened or closed *)

let toolbar_height : int = Font.height + 8
(*e: variables [[Panes]] *)

(*s: function [[Panes.init]] *)
(* [init w h]: the screen's size, no pane. *)
let init (w : int) (h : int) : unit =
  width_ := w;
  height_ := h;
  panes_ := [];
  current_ := None;
  moved_ := true
(*e: function [[Panes.init]] *)

(*s: functions [[Panes]] current and moved *)
let current () : pane option = !current_
let set_current (p : pane) : unit = current_ := Some p

(* Whether a pane was opened or closed since the last draw. *)
let moved () : bool = !moved_

(* Everything drawn again at the next draw: what covered the panes
 * (Desktop's menu) gone. *)
let repaint () : unit = moved_ := true
(*e: functions [[Panes]] current and moved *)

(*s: function [[Panes.dark]] *)
(* [dark on]: the desktop in the dark look, or light again (UI.look#):
 * every pane drawn anew. A command, also in the system's menu. *)
let dark (on : bool) : unit =
  UI.set_look on;
  repaint ()
(*e: function [[Panes.dark]] *)

(*****************************************************************************)
(* Opening and closing *)
(*****************************************************************************)

(*s: function [[Panes.sides]] *)
(* The column's left and right. *)
let sides (k : column) : int * int =
  let split = !width_ * 2 / 3 in
  match k with Left -> (0, split) | Right -> (split, !width_)
(*e: function [[Panes.sides]] *)

(*s: function [[Panes.place]] *)
(* The pane's views' rectangles, from its top and bottom. The toolbar
 * has a line more for each that its text wraps to, as acme's tag, so
 * that a command typed in it is not hidden, up to half the pane. *)
let place (p : pane) : unit =
  let l, r = sides p.column in
  p.toolbar.rect <- { left = l; top = p.top; right = r; bottom = p.bottom };
  let last = ref (p.top + TextView.margin) in
  TextView.layout p.toolbar (fun _ _ (y : int) -> last := max !last y);
  let mid =
    min (p.top + toolbar_height + !last - (p.top + TextView.margin))
      (max (p.top + toolbar_height) ((p.top + p.bottom) / 2)) in
  p.toolbar.rect <- { left = l; top = p.top; right = r; bottom = mid };
  p.body.rect <- { left = l; top = mid; right = r; bottom = p.bottom }
(*e: function [[Panes.place]] *)

(*s: function [[Panes.tallest]] *)
let tallest (a : pane) (b : pane) : pane =
  if b.bottom - b.top > a.bottom - a.top then b else a
(*e: function [[Panes.tallest]] *)

(*s: function [[Panes.open_with]] *)
let open_with (name : string) (text : Texts.t) (app : UI.element option)
    (enter : (string -> string) option) (k : column) : pane =
  let top, bottom =
    match List.filter (fun p -> p.column = k) !panes_ with
    | [] -> (0, !height_)
    | p :: rest ->
        (* the lower half of the tallest *)
        let p = List.fold_left tallest p rest in
        let mid = (p.top + p.bottom) / 2 in
        let b = p.bottom in
        p.bottom <- mid;
        place p;
        (mid, b)
  in
  let toolbar = Texts.create (name ^ " | Edit.save | Panes.close") in
  let p =
    { name; toolbar = TextView.create toolbar TextView.Bar;
      body = TextView.create text TextView.Paper; app;
      enter; column = k; top; bottom }
  in
  place p;
  panes_ := p :: !panes_;
  current_ := Some p;
  moved_ := true;
  p
(*e: function [[Panes.open_with]] *)

(*s: function [[Panes.open_text]] *)
(* [open_text name text k]: a new pane of text in the column k, made
 * current. *)
let open_text (name : string) (text : Texts.t) (k : column) : pane =
  open_with name text None None k
(*e: function [[Panes.open_text]] *)

(*s: function [[Panes.open_app]] *)
(* [open_app name app k]: a new pane of an application, made current. *)
let open_app (name : string) (app : UI.element) (k : column) : pane =
  open_with name (Texts.create "") (Some (UI.guard app)) None k
(*e: function [[Panes.open_app]] *)

(*s: function [[Panes.open_shell]] *)
(* [open_shell name text enter]: a new pane of text in the user's
 * column, made current, whose Return at the end of its text gives its
 * last line to enter and appends the answer (Desktop.typed; Shell). *)
let open_shell (name : string) (text : Texts.t) (enter : string -> string)
    : pane =
  open_with name text None (Some enter) Left
(*e: function [[Panes.open_shell]] *)

(*s: function [[Panes.close]] *)
(* [close env]: the current pane closed, its room given to the pane
 * above it, or else below. *)
let close (_ : Cap.t) : unit =
  match !current_ with
  | None -> ()
  | Some p -> (
      panes_ := List.filter (fun w -> w != p) !panes_;
      current_ := None;
      moved_ := true;
      let below (w : pane) : bool = w.column = p.column && w.top = p.bottom in
      let above (w : pane) : bool = w.column = p.column && w.bottom = p.top in
      match (List.filter above !panes_, List.filter below !panes_) with
      | w :: _, _ -> w.bottom <- p.bottom; place w
      | [], w :: _ -> w.top <- p.top; place w
      | [], [] -> ())
(*e: function [[Panes.close]] *)

(*****************************************************************************)
(* Finding a pane *)
(*****************************************************************************)

(*s: function [[Panes.at]] *)
(* The pane, and its view, at x y. *)
let at (x : int) (y : int) : (pane * TextView.t) option =
  let inside (v : TextView.t) : bool = Graphics.inside v.rect x y in
  match List.filter (fun p -> inside p.toolbar || inside p.body) !panes_ with
  | p :: _ -> Some (p, (if inside p.toolbar then p.toolbar else p.body))
  | [] -> None
(*e: function [[Panes.at]] *)

(*s: function [[Panes.of_view]] *)
(* The pane the view is in, if it is still open. *)
let of_view (v : TextView.t) : pane option =
  match List.filter (fun p -> p.toolbar == v || p.body == v) !panes_ with
  | p :: _ -> Some p
  | [] -> None
(*e: function [[Panes.of_view]] *)

(*s: function [[Panes.named]] *)
(* A pane of the file name, if one is open. *)
let named (name : string) : pane option =
  match List.filter (fun p -> p.name = name) !panes_ with
  | p :: _ -> Some p
  | [] -> None
(*e: function [[Panes.named]] *)

(*s: function [[Panes.live]] *)
(* The panes given the time: the applications', and those whose text
 * holds elements. *)
let live () : pane list =
  !panes_ |> List.filter (fun p ->
    p.app <> None || Texts.elements p.body.text <> []
  )
(*e: function [[Panes.live]] *)

(*****************************************************************************)
(* Drawing *)
(*****************************************************************************)

(*s: function [[Panes.draw_pane]] *)
(* The pane placed again first: its toolbar's text may now wrap to more
 * lines, or to fewer, and then both views are drawn whole. *)
let draw_pane (b : Graphics.bitmap) (font : Font.t) (p : pane) : unit =
  let before = p.toolbar.rect.bottom in
  place p;
  if p.toolbar.rect.bottom <> before then begin
    TextView.forget p.toolbar;
    TextView.forget p.body
  end;
  TextView.draw b font p.toolbar;
  (match p.app with
   | Some app -> app.paint b font p.body.rect
   | None -> TextView.draw b font p.body);
  let l, r = sides p.column in
  Graphics.draw b (Graphics.whole b) (Color Graphics.black)
    (Frame { left = l; top = p.top; right = r; bottom = p.bottom })
(*e: function [[Panes.draw_pane]] *)

(*s: function [[Panes.draw]] *)
(* [draw b font touched]: the panes touched drawn again, or the columns
 * and every pane when one was opened or closed since the last draw. *)
let draw (b : Graphics.bitmap) (font : Font.t) (touched : pane list) : unit =
  if !moved_ then begin
    let all = Graphics.whole b in
    Graphics.draw b all (Color Graphics.grey) (Box all);
    !panes_ |> List.iter (fun p ->
      TextView.forget p.toolbar;
      TextView.forget p.body;
      draw_pane b font p
    );
    moved_ := false
  end
  else
    !panes_ |> List.iter (fun p ->
      if List.exists (fun w -> w == p) touched then draw_pane b font p
    )
(*e: function [[Panes.draw]] *)
(*e: micro/ui/Panes.ml *)
