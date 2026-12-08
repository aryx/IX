(* A pattern of another type than the value matched. *)
let f (x : int) : int = match x with Some y -> y | None -> 0
