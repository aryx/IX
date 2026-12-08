(* Patterns: nested, on chars, strings, lists, constants in
 * alternatives, guards, function. *)
type token = Int of int | Op of char | Name of string

let describe (t : token) : string =
  match t with
  | Op ('+' | '-') -> "additive"
  | Op ('*' | '/') -> "multiplicative"
  | Op _ -> "operator"
  | Int n when n < 0 -> "negative"
  | Int 0 -> "zero"
  | Int _ -> "positive"
  | Name "let" | Name "in" -> "keyword"
  | Name _ -> "name"

let rec pairs (l : 'a list) : ('a * 'a) list =
  match l with x :: y :: rest -> (x, y) :: pairs rest | [ _ ] | [] -> []

let first_two : int list -> int = function
  | [] -> 0
  | [ x ] -> x
  | x :: y :: _ -> x + y

let () =
  List.iter
    (fun t -> print_string (describe t ^ " "))
    [ Op '+'; Op '/'; Op '%'; Int (-3); Int 0; Int 9; Name "in"; Name "x" ];
  print_newline ();
  List.iter
    (fun (a, b) -> print_int (a * b); print_char ' ')
    (pairs [ 1; 2; 3; 4; 5 ]);
  print_newline ();
  print_int (first_two [] + first_two [ 5 ] + first_two [ 1; 2; 3 ]);
  print_newline ()
