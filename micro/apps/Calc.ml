(*s: micro/apps/Calc.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The calculator: a pane of keys to click, or to type, on ints
 * (u-ML has no floats). It computes as t-IX's calc does: the
 * TinyAppCalculator.mli header tells its model, a pocket calculator's,
 * with an example, and its history.
 *
 *     Calc.view env
 *
 * An application is a module with a command that opens its pane
 * (Panes.open_app), given what draws it and what it does with a
 * click or a key: the whole interface between u-IX and an
 * application. element() makes that, so a calculator can also live in
 * a page (Markdown).
 *
 * dropped:
 * Against t-IX's calc (TinyAppCalculator): its check of overflow, so a
 * number past 30 bits wraps around, where calc shows "error" past nine
 * digits; an operator typed right after another, which calc takes in
 * its place, and which here applies the first to the number shown
 * (12 * + gives 144); and q to quit, a pane being closed from its
 * toolbar. What calc leaves out (a sign key, a memory, priorities) is left
 * out here too.
 *)

(*****************************************************************************)
(* The calculator *)
(*****************************************************************************)

(*s: type [[Calc.t]] *)
type t = {
  mutable shown : string;  (* a number, or "error" *)
  mutable kept : int;  (* the first operand of op *)
  mutable op : char option;
  mutable fresh : bool;  (* the next digit begins a new number *)
}
(*e: type [[Calc.t]] *)

(*s: function [[Calc.apply]] *)
let apply (a : int) (op : char option) (b : int) : int =
  match op with
  | Some '+' -> a + b
  | Some '-' -> a - b
  | Some '*' -> a * b
  | Some '/' -> a / b
  | _ -> b
(*e: function [[Calc.apply]] *)

(*s: function [[Calc.press]] *)
(* [press c k] presses the key k: '0'..'9', '+', '-', '*', '/', '=' or
 * 'C'. *)
let press (c : t) (k : char) : unit =
  match k with
  | _ when k >= '0' && k <= '9' ->
      let before = if c.fresh || c.shown = "0" then "" else c.shown in
      c.shown <- before ^ String.make 1 k;
      c.fresh <- false
  | 'C' -> c.shown <- "0"; c.kept <- 0; c.op <- None; c.fresh <- true
  | _ ->
      (try
         c.kept <- apply c.kept c.op (int_of_string c.shown);
         c.shown <- string_of_int c.kept
       with Division_by_zero | Failure _ ->
         c.kept <- 0;
         c.shown <- "error");
      c.op <- (if k = '=' then None else Some k);
      c.fresh <- true
(*e: function [[Calc.press]] *)

(*****************************************************************************)
(* Its pane *)
(*****************************************************************************)

(*s: constants [[Calc]] *)
let keys : string list = [ "789/"; "456*"; "123-"; "C0=+" ]
let side : int = 48  (* a key's side, and the space to the next one *)
let pad : int = 8
let light_grey : int = Graphics.rgb 224 224 224  (* around the keys *)
(*e: constants [[Calc]] *)

(*s: function [[Calc.key_rect]] *)
let key_rect (r : Graphics.rect) (row : int) (col : int) : Graphics.rect =
  let x = r.left + pad + (col * side) in
  let y = r.top + 40 + (row * side) in
  { left = x; top = y; right = x + side - 4; bottom = y + side - 4 }
(*e: function [[Calc.key_rect]] *)

(*s: function [[Calc.each_key]] *)
(* [each_key r f] calls f with each key's rectangle and character. *)
let each_key (r : Graphics.rect) (f : Graphics.rect -> char -> unit) : unit =
  keys |> List.iteri (fun row (line : string) ->
    for col = 0 to 3 do f (key_rect r row col) line.[col] done
  )
(*e: function [[Calc.each_key]] *)

(*s: function [[Calc.draw]] *)
let draw (c : t) (b : Graphics.bitmap) (font : Font.t) (r : Graphics.rect)
    : unit =
  Graphics.draw b r (Color light_grey) (Box r);
  let screen : Graphics.rect =
    { left = r.left + pad; top = r.top + pad;
      right = r.left + pad + (4 * side) - 4; bottom = r.top + pad + 24 }
  in
  Graphics.draw b r (Color Graphics.white) (Box screen);
  Graphics.draw b r (Color Graphics.black) (Frame screen);
  let x = screen.right - 4 - Graphics.text_width c.shown in
  Graphics.draw b r (Color Graphics.black)
    (Text (font, (x, screen.top + 4), c.shown));
  each_key r (fun (k : Graphics.rect) (key : char) ->
      Graphics.draw b r (Color Graphics.paper) (Box k);
      Graphics.draw b r (Color Graphics.black) (Frame k);
      Graphics.draw b r (Color Graphics.black)
        (Text (font, (k.left + 18, k.top + 12), String.make 1 key)))
(*e: function [[Calc.draw]] *)

(*s: function [[Calc.at]] *)
(* The key at x y, if there is one. *)
let at (r : Graphics.rect) (x : int) (y : int) : char option =
  let found = ref None in
  each_key r (fun (k : Graphics.rect) (key : char) ->
      if Graphics.inside k x y then found := Some key);
  !found
(*e: function [[Calc.at]] *)

(*s: function [[Calc.update]] *)
(* A click on a key presses it, and a key typed is the key of that
 * character, Enter the = and c the C. *)
let update (c : t) (e : UI.event) : bool =
  match e with
  | UI.Press (r, x, y) -> (
      match at r x y with Some k -> press c k; true | None -> false)
  | UI.Key '\n' -> press c '='; true
  | UI.Key 'c' -> press c 'C'; true
  | UI.Key k when String.contains "0123456789+-*/=" k -> press c k; true
  | UI.Key _ | UI.Release _ | UI.Drag _ | UI.Tick -> false
(*e: function [[Calc.update]] *)

(*s: functions [[Calc]] element and view *)
(* A calculator in a page: Edit.insert "Calc.element ()". *)
let element () : UI.element =
  let c = { shown = "0"; kept = 0; op = None; fresh = true } in
  { size = ((2 * pad) + (4 * side), 36 + (4 * side) + pad);
    paint = draw c; update = update c }

(* [view env] opens a calculator's pane. *)
let view (_ : Cap.t) : unit =
  ignore (Panes.open_app "Calc" (element ()) Panes.Left)
(*e: functions [[Calc]] element and view *)
(*e: micro/apps/Calc.ml *)
