(* mini-analyze -exn on [@@no_raise]: a function that says no exception
 * leaves it, reported when one may, with where it is raised *)

exception Empty

let first (l : int list) : int = match l with x :: _ -> x | [] -> raise Empty

(* keeps its promise: Empty caught *)
let first_or_zero (l : int list) : int = try first l with Empty -> 0
[@@no_raise]

(* breaks it: Empty from first, Not_found from List.assoc *)
let lookup (l : int list) (k : string) : int =
  first l + List.assoc k [ ("a", 1) ]
[@@no_raise]

let () =
  print_int (first_or_zero []);
  print_int (try lookup [ 1 ] "a" with _ -> 0)
