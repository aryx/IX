(* the one unit the program's analyze.dl allows an external of raw
 * memory *)
external peek : int -> int = "peek"

let first () : int = peek 0
let () = ignore (first () + Before.first ())
