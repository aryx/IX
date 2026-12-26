(*s: micro/kernel/devices/Input.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The keys and the mouse, by the machine's device 4: what the user does,
 * one event at a time, waited for.
 *
 * dropped:
 * Against tiny-kernel's (KDevices.mouse, KFiles' /dev/console and
 * /dev/mouse): the files a program reads, the mouse a box that the
 * kernel writes and the keys a tty's; here Desktop alone waits, for
 * the keys and the mouse together.
 *)

(*****************************************************************************)
(* The events *)
(*****************************************************************************)

(*s: type [[Input.event]] *)
(* A Key is a key typed, its byte (Return is '\n'), and comes again and
 * again while the key is held: a text wants nothing else. A Release is
 * the key let go: a game takes an arrow as held from its first Key to
 * its Release. Under t-IX a Release never comes, so a program must not
 * count on one. A Mouse is at x y with its buttons, added (below); the
 * Timeout is nothing in the time waited, and the End the input's (the
 * window closed, or a test's events all given). *)
type event =
  | Key of char
  | Release of char
  | Mouse of int * int * int
  | Timeout
  | End
(*e: type [[Input.event]] *)

(*s: constants [[Input]] buttons *)
(* The buttons, bits of a Mouse's: a step of the wheel up or down, and
 * 32 for each step more in the same event. *)
let left : int = 1
let middle : int = 2
let right : int = 4
let wheel_up : int = 8
let wheel_down : int = 16
(*e: constants [[Input]] buttons *)

(*s: functions [[Input]] arrows *)
(* The arrows, which the machine gives as the keys 128 to 131. *)
type arrow = Up | Down | Left | Right

let arrow (c : char) : arrow option =
  match Char.code c with
  | 128 -> Some Up
  | 129 -> Some Down
  | 130 -> Some Left
  | 131 -> Some Right
  | _ -> None
(*e: functions [[Input]] arrows *)

(*****************************************************************************)
(* Waiting *)
(*****************************************************************************)

(*s: function [[Input.wait]] *)
(* [wait i ms]: the next event, waited for ms milliseconds at most (0:
 * as long as it takes), the other threads running meanwhile
 * (Thread.wait). *)
let wait (_ : Cap.input) (ms : int) : event =
  let kind = ref 0 in
  if not (Thread.wait (fun (t : int) -> kind := io_ 4 0 t 0; !kind <> 0) ms)
  then Timeout
  else
    match !kind with
    | 1 -> Key (Char.chr (io_ 4 1 0 0))
    | 3 -> Release (Char.chr (io_ 4 1 0 0))
    | 2 -> Mouse (io_ 4 2 0 0, io_ 4 3 0 0, io_ 4 4 0 0)
    | _ -> End
(*e: function [[Input.wait]] *)
(*e: micro/kernel/devices/Input.ml *)
