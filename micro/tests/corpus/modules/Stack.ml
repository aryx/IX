(* A stack of ints. *)
type t = { mutable items : int list; mutable size : int }

exception Empty

let create () : t = { items = []; size = 0 }

let push (s : t) (x : int) : unit =
  s.items <- x :: s.items;
  s.size <- s.size + 1

let pop (s : t) : int =
  match s.items with
  | [] -> raise Empty
  | x :: rest ->
      s.items <- rest;
      s.size <- s.size - 1;
      x

let size (s : t) : int = s.size
