(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The keys and the mouse, by the machine's device 4: what the user does,
 * one event at a time, waited for.
 *)

(* A key's byte (Return is '\n'); the mouse at x y with its buttons
 * (1 left, 2 middle, 4 right, added; a step of the wheel 8 up, 16 down,
 * and 32 for each step more in the same event); nothing in the time
 * waited; the input's end (the window closed, or a test's events all
 * given). *)
type event = Key of char | Mouse of int * int * int | Timeout | End

(* The arrows, which the machine gives as the keys 128 to 131. *)
type arrow = Up | Down | Left | Right

let arrow (c : char) : arrow option =
  match Char.code c with
  | 128 -> Some Up
  | 129 -> Some Down
  | 130 -> Some Left
  | 131 -> Some Right
  | _ -> None

(* wait i ms: the next event, waited for ms milliseconds at most (0:
 * as long as it takes), the other threads running meanwhile
 * (Thread.wait). *)
let wait (_ : Cap.input) (ms : int) : event =
  let kind = ref 0 in
  if not (Thread.wait (fun (t : int) -> kind := io_ 4 0 t 0; !kind <> 0) ms)
  then Timeout
  else
    match !kind with
    | 1 -> Key (Char.chr (io_ 4 1 0 0))
    | 2 -> Mouse (io_ 4 2 0 0, io_ 4 3 0 0, io_ 4 4 0 0)
    | _ -> End
