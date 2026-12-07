(* constructors, by their type. color: Red matched and built; Blue
 * built and never told apart (the match's _ takes it): never matched;
 * Black matched, never built (a constant one: never_built's fields
 * cannot see it); Yellow only in a list, a table looked up by position
 * or equality: told apart. mode: On compared (m = On), and so Off too,
 * a value of the type compared to another. shape: Circle and Square,
 * with arguments, as Red; Dot built in a dead function only. paint's
 * Red is its own, never built. *)
type color = Red | Blue | Black | Yellow
type mode = On | Off
type paint = Red | White
type shape = Circle of int | Square of int | Dot

let name (c : color) : string =
  match c with Red -> "red" | Black -> "black" | _ -> "other"

let area (s : shape) : int =
  match s with Circle r -> 3 * r * r | Square a -> a * a | Dot -> 0

let unused () : shape = Dot

let () =
  let c : color = Red and b : color = Blue in
  List.iter (fun (c : color) -> print_string (name c)) [ Yellow ];
  print_string (name c ^ name b);
  let m : mode = if Array.length Sys.argv > 1 then On else Off in
  if m = On then print_string "on";
  let p : paint = White in
  (match p with White -> print_string "white" | Red -> ());
  print_int (area (Circle 2) + area (Square 3))
