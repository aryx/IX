(* expected: File "strings_guard.ml", line 6, characters 32-33 *)
(* a type error in the guard of a [%s] clause, which the rewrite
 * puts inside a match: OCaml names the source's line and columns *)

let f = function
  | Some [%s "x=" ^ x] when x > 0 && x + 1 > 2 -> x
  | _ -> ""
