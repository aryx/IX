(* let*, OCaml's binding operator: let* p = e in b is ( let* ) e
 * (fun p -> b), whatever let* is where it is written *)

let ( let* ) = Option.bind

(* a number of each string, or None as soon as one is not *)
let sum3 a b c =
  let* x = int_of_string_opt a in
  let* y = int_of_string_opt b in
  let* z = int_of_string_opt c in
  Some (x + y + z)

let show o = match o with Some n -> string_of_int n | None -> "none"

(* a list's from here on (each pair of the two lists), and a pattern
 * bound *)
let ( let* ) l f = List.concat_map f l

let pairs xs ys =
  let* x = xs in
  let* y = ys in
  [ (x, y) ]

let sums xs ys =
  let* (x, y) = pairs xs ys in
  [ x + y ]

let () =
  print_endline (show (sum3 "1" "20" "300"));
  print_endline (show (sum3 "1" "x" "300"));
  print_endline (String.concat " " (List.map string_of_int (sums [ 1; 2 ] [ 10; 20 ])))
