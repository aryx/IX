(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * What the interface asks of an application: to be an element, a thing
 * drawn in a box of the screen and told of the events there (other
 * toolkits call it a widget). This module only defines that contract.
 * The rest of ui/ shows the elements, in one of two places:
 *
 *     Texts     a character of a text can stand for an element, and
 *     TextView  a view draws it in the line, a calculator in a page;
 *     Panes     a pane can have an element in place of its text, a
 *               game that fills the pane.
 *
 * Desktop.loop() gives the events to the elements. An application
 * (Calc, Snake, Paint) makes an element and does not know in which of
 * the two places it is.
 *)

(*****************************************************************************)
(* The types *)
(*****************************************************************************)

(* What happens to an element. Desktop makes these from the devices'
 * Input.event#. A click comes with r, the box where the element is
 * now, since the same element can be drawn at another place later. *)
type event =
  | Press of Graphics.rect * int * int  (* the left button at x y, in r *)
  | Drag of Graphics.rect * int * int  (* moved there, the button held *)
  | Key of char  (* typed, after a click on it *)
  | Release of char  (* let go; not under t-IX (Input.event#) *)
  | Tick  (* a twentieth of a second passed (Desktop) *)

(* An element is told of what happens to it by one function, update, as
 * an Elm program is: what it does with each event is then one match. *)
type element = {
  size : int * int;  (* its box's width and height *)
  paint : Graphics.bitmap -> Font.t -> Graphics.rect -> unit;
  update : event -> bool;  (* draw it again? *)
}

(*****************************************************************************)
(* The guard *)
(*****************************************************************************)

(* An element, and the exception it raised, "" while none. *)
type guard = { inner : element; mutable raised : string }

let fail (g : guard) (x : exn) : unit = g.raised <- "exception " ^ exn_name x

(* [guarded_paint g b font r]: g's element drawn in r; once it raised,
 * its exception said there instead. *)
let guarded_paint (g : guard) (b : Graphics.bitmap) (font : Font.t)
    (r : Graphics.rect) : unit =
  if g.raised = "" then
    (try Trap.limited (fun () -> g.inner.paint b font r) with x -> fail g x);
  if g.raised <> "" then begin
    Graphics.draw b r (Color Graphics.white) (Box r);
    Graphics.draw b r (Color Graphics.red)
      (Text (font, r.left + 4, r.top + 4, g.raised))
  end

let guarded_update (g : guard) (ev : event) : bool =
  g.raised = ""
  && (try Trap.limited (fun () -> g.inner.update ev) with x -> fail g x; true)

(* [guard e]: e, given no event and not drawn any more once it raised,
 * its exception said in its box: so that a wrong click in one pane
 * does not end the loop of all (Desktop's). *)
let guard (e : element) : element =
  let g = { inner = e; raised = "" } in
  { size = e.size; paint = guarded_paint g; update = guarded_update g }
