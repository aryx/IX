(*s: micro/debugger/Watch.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * A phrase's value, live: Watch.view "phrase" opens a pane that runs
 * the phrase five times a second and shows its value; when the value is
 * an int, also its curve over the last half minute. Any expression is a
 * gauge: the heap (Usage.used ()), a game's score, a global of the
 * module being written, loaded again by Edit.load as it changes.
 *
 *     Watch.view "Usage.used ()"
 *     Edit.insert "Watch.element \"List.length Files.list\""
 *
 *     +--------------------------------+
 *     | Usage.used () = 4212736        |
 *     |      /|      /|      /         |  the curve, scaled between
 *     |   __/ |   __/ |   __/          |  its lowest and highest
 *     +--------------------------------+
 *
 * An int phrase is compiled once, as a function (fun () -> phrase),
 * which each reading calls; another is run again by the toplevel at
 * each reading, so it is compiled each time, five times a second.
 *
 * dropped:
 * t-IX has no such program, its programs' values being in their own
 * address spaces.
 *)

(*s: constants [[Watch]] *)
let samples : int = 120
let each : int = 4  (* the ticks between two readings: 5 a second *)
let width : int = 2 * samples
let graph_h : int = 60
(*e: constants [[Watch]] *)

(*s: type [[Watch.t]] *)
type t = {
  phrase : string;
  number : (unit -> int) option;  (* the phrase compiled, when an int *)
  mutable shown : string;  (* the value, as the last reading saw it *)
  values : int array;  (* the last readings, a ring *)
  mutable next : int;  (* the oldest, the next to be replaced *)
  mutable count : int;  (* the readings, up to samples *)
  mutable ticks : int;
}
(*e: type [[Watch.t]] *)

(*s: function [[Watch.read]] *)
(* A reading: the phrase run again, its value kept. *)
let read (t : t) : unit =
  match t.number with
  | Some f -> (
      match (try Some (f ()) with _ -> None) with
      | Some v ->
          t.values.(t.next) <- v;
          t.next <- (t.next + 1) mod samples;
          t.count <- min samples (t.count + 1);
          t.shown <- string_of_int v
      | None -> t.shown <- "an exception")
  | None -> t.shown <- (try Command.answer t.phrase with _ -> "an error")
(*e: function [[Watch.read]] *)

(*s: function [[Watch.draw_curve]] *)
(* The readings from the oldest, joined by lines, between the lowest
 * and the highest, which are written beside it. *)
let draw_curve (fill : int -> Graphics.shape -> unit) (font : Font.t)
    (t : t) (x : int) (y : int) : unit =
  let n = t.count in
  let at (i : int) : int = t.values.((t.next - n + i + samples) mod samples) in
  let lo = ref (at 0) and hi = ref (at 0) in
  for i = 1 to n - 1 do
    lo := min !lo (at i);
    hi := max !hi (at i)
  done;
  let step = ((!hi - !lo) / (graph_h - 1)) + 1 in
  let high (v : int) : int = y + graph_h - 1 - ((v - !lo) / step) in
  for i = 1 to n - 1 do
    fill Graphics.blue
      (Graphics.Line
         ((x + (2 * (i - 1)), high (at (i - 1))), (x + (2 * i), high (at i))))
  done;
  let ink = UI.look.ink in
  fill ink (Graphics.Text (font, (x + width + 8, y), string_of_int !hi));
  let low = string_of_int !lo in
  fill ink (Graphics.Text (font, (x + width + 8, y + graph_h - 16), low))
(*e: function [[Watch.draw_curve]] *)

(*s: function [[Watch.draw]] *)
let draw (t : t) (b : Graphics.bitmap) (font : Font.t) (r : Graphics.rect)
    : unit =
  let fill (c : int) (s : Graphics.shape) : unit =
    Graphics.draw b r (Color c) s
  in
  fill UI.look.paper (Graphics.Box r);
  fill UI.look.ink (Graphics.Frame r);
  let line = t.phrase ^ " = " ^ t.shown in
  fill UI.look.ink (Graphics.Text (font, (r.left + 8, r.top + 4), line));
  if t.count > 1 then draw_curve fill font t (r.left + 8) (r.top + 28)
(*e: function [[Watch.draw]] *)

(*s: function [[Watch.update]] *)
let update (t : t) (e : UI.event) : bool =
  match e with
  | UI.Tick ->
      t.ticks <- t.ticks + 1;
      let now = t.ticks mod each = 0 in
      if now then read t;
      now
  | UI.Key _ | UI.Release _ | UI.Press _ | UI.Drag _ -> false
(*e: function [[Watch.update]] *)

(*s: functions [[Watch]] element and view *)
(* [element phrase]: the phrase's gauge, for a page (Edit.insert). *)
let element (phrase : string) : UI.element =
  let number : (unit -> int) option =
    let f = "fun () -> (" ^ phrase ^ " : int)" in
    try Some (Command.value f "unit -> int") with _ -> None
  in
  let t =
    { phrase = phrase; number = number; shown = "";
      values = Array.make samples 0; next = 0; count = 0; ticks = 0 }
  in
  read t;
  let h = match number with None -> 24 | Some _ -> 36 + graph_h in
  { size = (width + 80, h); paint = draw t; update = update t }

(* [view env phrase] opens the phrase's gauge in a pane. *)
let view (_ : Cap.t) (phrase : string) : unit =
  ignore (Panes.open_app "Watch" (element phrase) Panes.Left)
(*e: functions [[Watch]] element and view *)
(*e: micro/debugger/Watch.ml *)
