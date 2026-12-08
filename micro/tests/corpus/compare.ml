(* Structural equality and order, on ints, strings, tuples, lists and
 * variants; physical equality. *)
type shape = Circle of int | Square of int | Dot

let sign (n : int) : string = if n < 0 then "<" else if n > 0 then ">" else "="

let () =
  print_string (sign (compare 1 2));
  print_string (sign (compare "b" "a"));
  print_string (sign (compare (1, "x") (1, "x")));
  print_string (sign (compare [ 1; 2 ] [ 1; 3 ]));
  print_string (sign (compare [ 1; 2 ] [ 1 ]));
  print_string (sign (compare (Circle 3) (Square 1)));
  print_string (sign (compare Dot (Circle 1)));
  print_string (sign (compare (Some 1) None));
  print_newline ();
  print_string (if [ (1, 'a') ] = [ (1, 'a') ] then "equal " else "not ");
  print_string (if Circle 2 <> Circle 2 then "differ " else "same ");
  let l = [ 1 ] in
  print_string (if l == l then "physical " else "no ");
  print_string (if max "pear" "apple" = "pear" then "max\n" else "no\n")
