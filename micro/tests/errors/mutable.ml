(* A field written that is not mutable. *)
type r = { a : int }

let f (x : r) : unit = x.a <- 1
