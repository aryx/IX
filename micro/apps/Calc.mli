(* The calculator: a viewer of keys to click, or to type, on ints
 * (u-ML has no floats), as a pocket calculator computes: each operator
 * applies the one before it, left to right, = the last.
 *
 *     Calc.open_ env
 *
 * An application is a module with a command that opens its viewer
 * (Viewers.open_app), given what draws it and what it does with a
 * click or a key: the whole interface between u-IX and an
 * application.
 *)

type t

(* press c k: the key k pressed, '0'..'9', '+', '-', '*', '/', '=',
 * 'C'. *)
val press : t -> char -> unit

(* What the display shows. *)
val shown : t -> string

val create : unit -> t

(* open_ env: a calculator's viewer. *)
val open_ : Cap.t -> unit

(* A calculator in a page: Edit.insert "Calc.element ()". *)
val element : unit -> Texts.element
