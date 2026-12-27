type color = Red | Green

(* the fields, a line each *)
type point = {
  x : int;
  y : int;
  color : color;
}

val origin : point
