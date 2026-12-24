(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The viewers, after Oberon's: the screen is cut in two tracks, the
 * user's on the left (two thirds) and the system's on the right, and a
 * track into viewers one above the other. A viewer shows a text: its
 * menu, a line with its name and commands, over its body. A new
 * viewer takes the lower half of the tallest viewer of its track; a
 * viewer closed gives its place to its neighbour.
 *
 *     +--------------------------+-------------+
 *     | notes | Edit.store       | Tool        |
 *     | ...                      | 1 + 2 ...   |
 *     +--------------------------+-------------+
 *     | hello.ml | ...           | Log         |
 *     | ...                      | - : int = 3 |
 *     +--------------------------+-------------+
 *
 * There is one screen, so the viewers are this module's state. The
 * current viewer is the one a command was run from, which the
 * commands act on (Edit.store stores its text).
 *
 * dropped:
 * Against t-IX's windows (TinyWindows): windows that overlap, swept,
 * moved and resized with the mouse, a viewer here taking its place in a
 * track; the window system as a program of its own, whose windows'
 * programs think they have the screen, a viewer here being the one
 * program's data; a window's image apart, composed back to front; and a
 * window system run in one of its windows.
 *)

(*****************************************************************************)
(* The viewers *)
(*****************************************************************************)

(* The user's track, on the left, and the system's, on the right. *)
type track = Left | Right

type viewer = {
  name : string;
  menu : Frames.t;
  body : Frames.t;  (* an application's: no text, its rect the area *)
  (* an application's: its body drawn, clicked, typed in and given the
   * time by an element as a page's, its size the viewer's *)
  handler : Texts.element option;
  enter : (string -> string) option;  (* a shell's: its line's answer *)
  track : track;
  mutable top : int;
  mutable bottom : int;
}

let width_ : int ref = ref 0
let height_ : int ref = ref 0
let viewers_ : viewer list ref = ref []
let current_ : viewer option ref = ref None
let moved_ : bool ref = ref true  (* a viewer opened or closed *)

let menu_height : int = Font.height + 8

(* [init w h]: the screen's size, no viewer. *)
let init (w : int) (h : int) : unit =
  width_ := w;
  height_ := h;
  viewers_ := [];
  current_ := None;
  moved_ := true

let current () : viewer option = !current_
let set_current (v : viewer) : unit = current_ := Some v

(* Whether a viewer was opened or closed since the last draw. *)
let moved () : bool = !moved_

(* Everything drawn again at the next draw: what covered the viewers
 * (System's menu) gone. *)
let repaint () : unit = moved_ := true

(*****************************************************************************)
(* Opening and closing *)
(*****************************************************************************)

(* The track's left and right. *)
let sides (k : track) : int * int =
  let split = !width_ * 2 / 3 in
  match k with Left -> (0, split) | Right -> (split, !width_)

(* The viewer's frames' rectangles, from its top and bottom. *)
let place (v : viewer) : unit =
  let l, r = sides v.track in
  let mid = v.top + menu_height in
  v.menu.rect <- { left = l; top = v.top; right = r; bottom = mid };
  v.body.rect <- { left = l; top = mid; right = r; bottom = v.bottom }

let tallest (a : viewer) (b : viewer) : viewer =
  if b.bottom - b.top > a.bottom - a.top then b else a

let open_with (name : string) (text : Texts.t) (h : Texts.element option)
    (enter : (string -> string) option) (k : track) : viewer =
  let top, bottom =
    match List.filter (fun v -> v.track = k) !viewers_ with
    | [] -> (0, !height_)
    | v :: rest ->
        (* the lower half of the tallest *)
        let v = List.fold_left tallest v rest in
        let mid = (v.top + v.bottom) / 2 in
        let b = v.bottom in
        v.bottom <- mid;
        place v;
        (mid, b)
  in
  let menu = Texts.create (name ^ " | Edit.store | Viewers.close") in
  let v =
    { name; menu = Frames.create menu Graphics.pale_blue;
      body = Frames.create text Graphics.paper; handler = h;
      enter; track = k; top; bottom }
  in
  place v;
  viewers_ := v :: !viewers_;
  current_ := Some v;
  moved_ := true;
  v

(* [open_text name text k]: a new viewer of text in the track k, made
 * current. *)
let open_text (name : string) (text : Texts.t) (k : track) : viewer =
  open_with name text None None k

(* [open_app name h k]: a new viewer of an application, made current. *)
let open_app (name : string) (h : Texts.element) (k : track) : viewer =
  open_with name (Texts.create "") (Some (Texts.guard h)) None k

(* [open_shell name text enter]: a new viewer of text in the user's
 * track, made current, whose Return at the end of its text gives its
 * last line to enter and appends the answer (System.typed; Shell). *)
let open_shell (name : string) (text : Texts.t) (enter : string -> string)
    : viewer =
  open_with name text None (Some enter) Left

(* [close env]: the current viewer closed, its room given to the viewer
 * above it, or else below. *)
let close (_ : Cap.t) : unit =
  match !current_ with
  | None -> ()
  | Some v -> (
      viewers_ := List.filter (fun w -> w != v) !viewers_;
      current_ := None;
      moved_ := true;
      let below (w : viewer) : bool = w.track = v.track && w.top = v.bottom in
      let above (w : viewer) : bool = w.track = v.track && w.bottom = v.top in
      match (List.filter above !viewers_, List.filter below !viewers_) with
      | w :: _, _ -> w.bottom <- v.bottom; place w
      | [], w :: _ -> w.top <- v.top; place w
      | [], [] -> ())

(*****************************************************************************)
(* Finding a viewer *)
(*****************************************************************************)

(* [find l x y]: the viewer of l, and its frame, at x y. *)
let rec find (l : viewer list) (x : int) (y : int)
    : (viewer * Frames.t) option =
  match l with
  | [] -> None
  | v :: _ when Graphics.inside v.menu.rect x y -> Some (v, v.menu)
  | v :: _ when Graphics.inside v.body.rect x y -> Some (v, v.body)
  | _ :: rest -> find rest x y

(* The viewer, and its frame, at x y. *)
let at (x : int) (y : int) : (viewer * Frames.t) option = find !viewers_ x y

(* The viewer the frame is in, if it is still open. *)
let of_frame (f : Frames.t) : viewer option =
  match List.filter (fun v -> v.menu == f || v.body == f) !viewers_ with
  | v :: _ -> Some v
  | [] -> None

(* The viewers given the time: the applications', and those whose text
 * holds elements. *)
let live () : viewer list =
  !viewers_ |> List.filter (fun v ->
    v.handler <> None || Texts.elements v.body.text <> []
  )

(*****************************************************************************)
(* Drawing *)
(*****************************************************************************)

let draw_viewer (b : Graphics.bitmap) (font : Font.t) (v : viewer) : unit =
  Frames.draw b font v.menu;
  (match v.handler with
   | Some h -> h.paint b font v.body.rect
   | None -> Frames.draw b font v.body);
  let l, r = sides v.track in
  Graphics.draw b (Graphics.whole b) (Color Graphics.black)
    (Frame { left = l; top = v.top; right = r; bottom = v.bottom })

(* [draw b font touched]: the viewers touched drawn again, or the tracks
 * and every viewer when one was opened or closed since the last draw. *)
let draw (b : Graphics.bitmap) (font : Font.t) (touched : viewer list) : unit =
  if !moved_ then begin
    let all = Graphics.whole b in
    Graphics.draw b all (Color Graphics.grey) (Box all);
    !viewers_ |> List.iter (fun v ->
      Frames.forget v.menu;
      Frames.forget v.body;
      draw_viewer b font v
    );
    moved_ := false
  end
  else
    !viewers_ |> List.iter (fun v ->
      if List.exists (fun w -> w == v) touched then draw_viewer b font v
    )
