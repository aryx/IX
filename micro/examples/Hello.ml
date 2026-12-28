(*s: micro/examples/Hello.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The first of the examples: the smallest thing that u-IX can show in a
 * pane. It is drawn, and does nothing with the events.
 *
 *     Hello.view
 *
 * To try a change: Edit.view "micro/examples/Hello.ml", edit the text,
 * click Edit.load, and then Hello.view again.
 *)

(*s: function [[Hello.draw]] *)
let draw (b : Graphics.bitmap) (font : Font.t) (r : Graphics.rect) : unit =
  Graphics.draw b r (Color Graphics.paper) (Box r);
  Graphics.draw b r (Color Graphics.black)
    (Text (font, r.left + 20, r.top + 20, "Hello, world!"))
(*e: function [[Hello.draw]] *)

(*s: functions [[Hello]] element and view *)
(* An element is a size, how to draw it, and what it does with an event,
 * whose result says whether to draw it again (UI). *)
let element () : UI.element =
  { size = (200, 60); paint = draw; update = (fun (_ : UI.event) -> false) }

(* A phrase that is only the name of a function is given a capability:
 * this is why Hello.view runs it. *)
let view (_ : Cap.t) : unit =
  ignore (Panes.open_app "Hello" (element ()) Panes.Left)
(*e: functions [[Hello]] element and view *)
(*e: micro/examples/Hello.ml *)
