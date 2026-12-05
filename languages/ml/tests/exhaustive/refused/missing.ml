type shape = Dot | Line of int | Box of int * int

let area s =
  match s with Dot -> 0 | Line n -> n
