(* A module with a variant and a record, used from Main by their
 * qualified names. *)
type shape = Circle of int | Rect of int * int

type named = { name : string; shape : shape }

let area (s : shape) : int =
  match s with Circle r -> 3 * r * r | Rect (w, h) -> w * h

let counter : int ref = ref 0
