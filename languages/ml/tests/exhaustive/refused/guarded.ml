(* a case with a guard covers nothing *)
let f n =
  match n with
  | Some n when n > 0 -> n
  | None -> 0
