(* Option: a subset of OCaml's module (see Stdlib.mli) *)
val get : 'a option -> 'a
val bind : 'a option -> ('a -> 'b option) -> 'b option
val iter : ('a -> unit) -> 'a option -> unit
val map : ('a -> 'b) -> 'a option -> 'b option
val to_list : 'a option -> 'a list
