(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The calculator: a viewer of keys to click, or to type, on ints
 * (u-ML has no floats). It computes as t-IX's calc does: the
 * TinyAppCalculator.mli header tells its model, a pocket calculator's,
 * with an example, and its history.
 *
 *     Calc.view env
 *
 * An application is a module with a command that opens its viewer
 * (Viewers.open_app), given what draws it and what it does with a
 * click or a key: the whole interface between u-IX and an
 * application. element() makes that, so a calculator can also live in
 * a page (Doc).
 *
 * dropped:
 * Against t-IX's calc (TinyAppCalculator): its check of overflow, so a
 * number past 30 bits wraps around, where calc shows "error" past nine
 * digits; an operator typed right after another, which calc takes in
 * its place, and which here applies the first to the number shown
 * (12 * + gives 144); and q to quit, a viewer being closed from its
 * menu. What calc leaves out (a sign key, a memory, priorities) is left
 * out here too.
 *)

(*****************************************************************************)
(* The calculator *)
(*****************************************************************************)

type t = {
  mutable shown : string;  (* a number, or "error" *)
  mutable kept : int;  (* the first operand of op *)
  mutable op : char option;
  mutable fresh : bool;  (* the next digit begins a new number *)
}

let apply (a : int) (op : char option) (b : int) : int =
  match op with
  | Some '+' -> a + b
  | Some '-' -> a - b
  | Some '*' -> a * b
  | Some '/' -> a / b
  | _ -> b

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

(*****************************************************************************)
(* Its viewer *)
(*****************************************************************************)

let keys : string list = [ "789/"; "456*"; "123-"; "C0=+" ]
let side : int = 48  (* a key's side, and the space to the next one *)
let pad : int = 8
let light_grey : int = Graphics.rgb 224 224 224  (* around the keys *)

let key_rect (r : Graphics.rect) (row : int) (col : int) : Graphics.rect =
  let x = r.left + pad + (col * side) in
  let y = r.top + 40 + (row * side) in
  { left = x; top = y; right = x + side - 4; bottom = y + side - 4 }

(* [each_key r f] calls f with each key's rectangle and character. *)
let each_key (r : Graphics.rect) (f : Graphics.rect -> char -> unit) : unit =
  keys |> List.iteri (fun row (line : string) ->
    for col = 0 to 3 do f (key_rect r row col) line.[col] done
  )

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
    (Text (font, x, screen.top + 4, c.shown));
  each_key r (fun (k : Graphics.rect) (key : char) ->
      Graphics.draw b r (Color Graphics.paper) (Box k);
      Graphics.draw b r (Color Graphics.black) (Frame k);
      Graphics.draw b r (Color Graphics.black)
        (Text (font, k.left + 18, k.top + 12, String.make 1 key)))

(* The key at x y, if there is one. *)
let at (r : Graphics.rect) (x : int) (y : int) : char option =
  let found = ref None in
  each_key r (fun (k : Graphics.rect) (key : char) ->
      if Graphics.inside k x y then found := Some key);
  !found

(* A click on a key presses it, and a key typed is the key of that
 * character, Enter the = and c the C. *)
let update (c : t) (e : Texts.event) : bool =
  match e with
  | Texts.Press (r, x, y) -> (
      match at r x y with Some k -> press c k; true | None -> false)
  | Texts.Key '\n' -> press c '='; true
  | Texts.Key 'c' -> press c 'C'; true
  | Texts.Key k when String.contains "0123456789+-*/=" k -> press c k; true
  | Texts.Key _ | Texts.Release _ | Texts.Drag _ | Texts.Tick -> false

(* A calculator in a page: Edit.insert "Calc.element ()". *)
let element () : Texts.element =
  let c = { shown = "0"; kept = 0; op = None; fresh = true } in
  { size = ((2 * pad) + (4 * side), 36 + (4 * side) + pad);
    paint = draw c; update = update c }

(* [view env] opens a calculator's viewer. *)
let view (_ : Cap.t) : unit =
  ignore (Viewers.open_app "Calc" (element ()) Viewers.Left)
