(* The keys and the mouse, by the machine's device 4: what the user does,
 * one event at a time, waited for. *)

(* A key's byte (Return is '\n'); the mouse at x y with its buttons
 * (1 left, 2 middle, 4 right, added; a step of the wheel 8 up, 16 down); nothing in the time waited; the
 * input's end (the window closed, or a test's events all given). *)
type event = Key of char | Mouse of int * int * int | Timeout | End

(* wait i ms: the next event, waited for ms milliseconds at most (0:
 * as long as it takes). *)
val wait : Cap.input -> int -> event
