(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The calculator: a viewer of keys to click, or to type, on ints
 * (u-ML has no floats), as a pocket calculator computes: each operator
 * applies the one before it, left to right, = the last.
 *
 *     Calc.view env
 *
 * An application is a module with a command that opens its viewer
 * (Viewers.open_app), given what draws it and what it does with a
 * click or a key: the whole interface between u-IX and an
 * application.
 *
 * dropped:
 * Against t-IX's calc (TinyAppCalculator): its check of overflow, so a
 * number past 30 bits wraps around, where calc shows "error" past nine
 * digits; and q to quit, a viewer being closed from its menu. What calc
 * leaves out (a sign key, a memory, priorities) is left out here too.
 *)

type t = {
  mutable shown : string;
  mutable acc : int;  (* the value before the operator *)
  mutable op : char;  (* ' ': none yet *)
  mutable fresh : bool;  (* the next digit starts a number *)
}

let create () : t = { shown = "0"; acc = 0; op = ' '; fresh = true }

(* What the display shows. *)
let shown (c : t) : string = c.shown

let apply (a : int) (op : char) (b : int) : int =
  match op with
  | '+' -> a + b
  | '-' -> a - b
  | '*' -> a * b
  | '/' -> a / b
  | _ -> b

(* press c k: the key k pressed, '0'..'9', '+', '-', '*', '/', '=',
 * 'C'. *)
let press (c : t) (k : char) : unit =
  if k >= '0' && k <= '9' then begin
    let before = if c.fresh || c.shown = "0" then "" else c.shown in
    c.shown <- before ^ String.make 1 k;
    c.fresh <- false
  end
  else if k = 'C' then begin
    c.shown <- "0"; c.acc <- 0; c.op <- ' '; c.fresh <- true
  end
  else begin
    (try
       c.acc <- apply c.acc c.op (int_of_string c.shown);
       c.shown <- string_of_int c.acc
     with Division_by_zero | Failure _ ->
       c.acc <- 0;
       c.shown <- "error");
    c.op <- (if k = '=' then ' ' else k);
    c.fresh <- true
  end

(*****************************************************************************)
(* Its viewer *)
(*****************************************************************************)

let keys : string list = [ "789/"; "456*"; "123-"; "C0=+" ]
let side : int = 48  (* a key's *)
let pad : int = 8

let key_rect (r : Graphics.rect) (row : int) (col : int) : Graphics.rect =
  let x = r.left + pad + (col * side) in
  let y = r.top + 40 + (row * side) in
  { left = x; top = y; right = x + side - 4; bottom = y + side - 4 }

(* f on each key's rect and character. *)
let each_key (r : Graphics.rect) (f : Graphics.rect -> char -> unit) : unit =
  List.iteri
    (fun row (line : string) ->
      for col = 0 to 3 do f (key_rect r row col) line.[col] done)
    keys

let draw (c : t) (b : Graphics.bitmap) (font : Font.t) (r : Graphics.rect)
    : unit =
  Graphics.draw b r (Color (Graphics.rgb 224 224 224)) (Box r);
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
      Graphics.draw b r (Color (Graphics.rgb 255 255 234)) (Box k);
      Graphics.draw b r (Color Graphics.black) (Frame k);
      Graphics.draw b r (Color Graphics.black)
        (Text (font, k.left + 18, k.top + 12, String.make 1 key)))

(* The key at x y, if any. *)
let at (r : Graphics.rect) (x : int) (y : int) : char option =
  let found = ref None in
  each_key r (fun (k : Graphics.rect) (key : char) ->
      if Graphics.inside k x y then found := Some key);
  !found

let typed (c : t) (k : char) : unit =
  if k = '\n' then press c '='
  else if k = 'c' then press c 'C'
  else if String.contains "0123456789+-*/=" k then press c k

let click (c : t) (r : Graphics.rect) (x : int) (y : int) : unit =
  match at r x y with Some k -> press c k | None -> ()

(* A calculator in a page: Edit.insert "Calc.element ()". *)
let element () : Texts.element =
  let c = create () in
  { size = ((2 * pad) + (4 * side), 36 + (4 * side) + pad);
    paint = draw c; press = click c; on_key = typed c;
    on_tick = (fun () -> false) }

(* view env: a calculator's viewer. *)
let view (_ : Cap.t) : unit = ignore (Viewers.open_app "Calc" (element ()) 0)
