(*s: micro/apps/Time.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The clock: a face with its hour, minute and second hands, the time
 * and the date under it, read from the machine's clock (Clock, UTC)
 * and drawn again each second.
 *
 *     Time.view env
 *     Time.at 10 10 30         a clock stopped at 10:10:30
 *
 * The hands' ends come from a table of sines, ints in thousandths
 * every 6 degrees, the angle between two minutes, since u-ML has no
 * floats: the end of a hand of length l at minute k is l sin(6k) to the
 * right of the middle, and l cos(6k) above it. A hand is a thin
 * triangle (Graphics' Polygon), the second's a line.
 *
 * dropped:
 * Against t-IX's clock in its windows' bar: nothing; u-IX's own are the
 * face and the clock that a page or a test can stop.
 *)

(*****************************************************************************)
(* The angles *)
(*****************************************************************************)

(*s: constant [[Time.quarter]] *)
(* sin (6k degrees) in thousandths, for k from 0 to 15 *)
let quarter : int array =
  Array.of_list
    [ 0; 105; 208; 309; 407; 500; 588; 669; 743; 809; 866; 914; 951; 978;
      995; 1000 ]
(*e: constant [[Time.quarter]] *)

(*s: function [[Time.sin60]] *)
(* sin and cos of the minute k, in thousandths *)
let sin60 (k : int) : int =
  let k = ((k mod 60) + 60) mod 60 in
  if k <= 15 then quarter.(k)
  else if k <= 30 then quarter.(30 - k)
  else if k <= 45 then - quarter.(k - 30)
  else - quarter.(60 - k)
(*e: function [[Time.sin60]] *)

(*s: function [[Time.cos60]] *)
let cos60 (k : int) : int = sin60 (k + 15)
(*e: function [[Time.cos60]] *)

(*s: function [[Time.at_minute]] *)
(* The point at the minute k, l pixels from x y. *)
let at_minute (x : int) (y : int) (k : int) (l : int)
    : Graphics.point =
  (x + (l * sin60 k / 1000), y - (l * cos60 k / 1000))
(*e: function [[Time.at_minute]] *)

(*****************************************************************************)
(* Its pane *)
(*****************************************************************************)

(*s: function [[Time.hand]] *)
(* A hand to the minute k, l long and w wide at the middle x y. *)
let hand (b : Graphics.bitmap) (r : Graphics.rect) (x : int) (y : int)
    (k : int) (l : int) (w : int) : unit =
  Graphics.draw b r (Color UI.look.ink)
    (Polygon [ at_minute x y k l; at_minute x y (k + 15) w;
               at_minute x y (k - 15) w ])
(*e: function [[Time.hand]] *)

(*s: function [[Time.draw]] *)
let draw (read : unit -> Clock.date) (b : Graphics.bitmap) (font : Font.t)
    (r : Graphics.rect) : unit =
  let d = read () in
  (* the face as large as the pane lets it, the date's line under it *)
  let radius =
    max 20 ((min (r.right - r.left) (r.bottom - r.top - 24) / 2) - 8)
  in
  let x = (r.left + r.right) / 2 and y = r.top + 8 + radius in
  Graphics.draw b r (Color UI.look.paper) (Box r);
  for k = 0 to 59 do
    let px, py = at_minute x y k (radius - 4) in
    let s = if k mod 5 = 0 then 2 else 1 in
    Graphics.draw b r (Color UI.look.ink)
      (Box { left = px - s; top = py - s; right = px + s; bottom = py + s })
  done;
  hand b r x y (((d.hour mod 12) * 5) + (d.minute / 12)) (radius / 2) 4;
  hand b r x y d.minute (radius * 4 / 5) 3;
  let second = at_minute x y d.second (radius * 9 / 10) in
  Graphics.draw b r (Color Graphics.red) (Graphics.Line ((x, y), second));
  let text = Clock.show d ^ " UTC" in
  Graphics.draw b r (Color UI.look.ink)
    (Text (font, (x - (Graphics.text_width text / 2), y + radius + 6), text))
(*e: function [[Time.draw]] *)

(*s: function [[Time.clock]] *)
(* The clock that read gives, drawn again when its second changes. *)
let clock (read : unit -> Clock.date) : UI.element =
  let last = ref (-1) in
  let update (e : UI.event) : bool =
    match e with
    | UI.Tick ->
        let s = (read ()).second in
        let changed = s <> !last in
        last := s;
        changed
    | UI.Key _ | UI.Release _ | UI.Press _ | UI.Drag _ -> false
  in
  { size = (200, 230); paint = draw read; update }
(*e: function [[Time.clock]] *)

(*s: functions [[Time]] element and view *)
(* The clock in a page is Edit.insert "Time.element ()". *)
let element (c : Cap.clock) () : UI.element =
  clock (fun () -> Clock.now c)

(* [at h m s]: a clock stopped at h:m:s, on the first day of 2000. *)
let at (h : int) (m : int) (s : int) : unit =
  let d : Clock.date =
    { year = 2000; month = 1; day = 1; hour = h; minute = m; second = s }
  in
  ignore (Panes.open_app "Time" (clock (fun () -> d)) Panes.Right)

(* [view env] opens the clock's pane. *)
let view (env : Cap.t) : unit =
  ignore (Panes.open_app "Time" (element env.clock ()) Panes.Right)
(*e: functions [[Time]] element and view *)
(*e: micro/apps/Time.ml *)
