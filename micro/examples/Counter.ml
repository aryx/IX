(*s: micro/examples/Counter.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The second example: a button that counts its clicks, the first task
 * of 7GUIs (https://eugenkiss.github.io/7guis/). After Hello, it has a
 * state, and an update that changes it.
 *
 *     Counter.view
 *)

(*s: function [[Counter.button]] *)
(* The button, in the element's box r: draw and update both ask for it,
 * so a click is on the button just when it is on its picture. *)
let button (r : Graphics.rect) : Graphics.rect =
  { left = r.left + 20; top = r.top + 20; right = r.left + 100;
    bottom = r.top + 48 }
(*e: function [[Counter.button]] *)

(*s: function [[Counter.draw]] *)
let draw (count : int ref) (b : Graphics.bitmap) (font : Font.t)
    (r : Graphics.rect) : unit =
  let q = button r in
  let write (x : int) (s : string) : unit =
    Graphics.draw b r (Color Graphics.black) (Text (font, x, q.top + 6, s))
  in
  Graphics.draw b r (Color Graphics.paper) (Box r);
  Graphics.draw b r (Color Graphics.black) (Frame q);
  write (q.left + 20) "Count";
  write (q.right + 20) (string_of_int !count)
(*e: function [[Counter.draw]] *)

(*s: function [[Counter.update]] *)
let update (count : int ref) (e : UI.event) : bool =
  match e with
  | UI.Press (r, x, y) when Graphics.inside (button r) x y -> incr count; true
  | _ -> false
(*e: function [[Counter.update]] *)

(*s: functions [[Counter]] element and view *)
(* The state is made here, so two counters count apart. *)
let element () : UI.element =
  let count = ref 0 in
  { size = (200, 70); paint = draw count; update = update count }

let view (_ : Cap.t) : unit =
  ignore (Panes.open_app "Counter" (element ()) Panes.Left)
(*e: functions [[Counter]] element and view *)
(*e: micro/examples/Counter.ml *)
