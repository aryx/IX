(* A field of a record that has none of that name. *)
type r = { a : int }

let f (x : r) : int = x.b
