(* An or-pattern that binds a name (language.md). *)
let f (x : int * int) : int = match x with (y, 0) | (0, y) -> y | _ -> 0
