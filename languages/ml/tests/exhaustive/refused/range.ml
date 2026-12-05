(* the case after the ranges is never used *)
let f c =
  match c with
  | '\000' .. 'm' -> 0
  | 'n' .. '\255' -> 1
  | 'x' -> 2
