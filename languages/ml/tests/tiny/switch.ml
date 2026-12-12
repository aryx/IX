(* matches that tiny-ml -Oswitch compiles as a jump through a table:
 * constant constructors only, blocks only, both; guards that fail and
 * fall through, or-patterns, a catch-all between clauses *)
type op = Halt | Push | Pop | Add | Sub | Mul | Jump
type shape = Dot of int | Line of int * int | Box of int * int | Disc of int
type t = A | B | C of int | D | E of string | F of int * int | G

let op_name o =
  match o with
  | Halt -> "halt"
  | Push -> "push"
  | Pop -> "pop"
  | Add | Sub -> "add/sub"
  | Mul -> "mul"
  | Jump -> "jump"

let area s =
  match s with
  | Dot _ -> 0
  | Line (a, _) when a > 100 -> -1
  | Box (w, h) -> w * h
  | Disc r -> 3 * r * r
  | Line (a, b) -> a + b

let describe x =
  match x with
  | C n when n < 0 -> "negative C"
  | A | D -> "A or D"
  | E s -> "E " ^ s
  | C 0 -> "C zero"
  | other ->
      (match other with
       | C n -> "C " ^ string_of_int n
       | F (a, b) -> "F " ^ string_of_int (a + b)
       | B -> "B"
       | G -> "G"
       | _ -> "?")

let () =
  List.iter (fun o -> print_string (op_name o); print_char ' ')
    [ Halt; Push; Pop; Add; Sub; Mul; Jump ];
  print_newline ();
  List.iter (fun s -> print_int (area s); print_char ' ')
    [ Dot 5; Line (1, 2); Line (200, 3); Box (3, 4); Disc 2 ];
  print_newline ();
  List.iter (fun x -> print_string (describe x); print_string ", ")
    [ A; B; C (-3); C 0; C 9; D; E "e"; F (1, 2); G ];
  print_newline ()
