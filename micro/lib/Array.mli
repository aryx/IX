(* Arrays: OCaml's Array, the functions u-IX uses. get and set check
 * their bounds (a.(i) is Array.get a i). *)
val length : 'a array -> int
val get : 'a array -> int -> 'a
val set : 'a array -> int -> 'a -> unit
val make : int -> 'a -> 'a array
val init : int -> (int -> 'a) -> 'a array
val iter : ('a -> unit) -> 'a array -> unit
val map : ('a -> 'b) -> 'a array -> 'b array
val of_list : 'a list -> 'a array
val to_list : 'a array -> 'a list
