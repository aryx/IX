(* Hash tables: OCaml's Hashtbl, the functions u-IX uses. A key is
 * hashed by its contents: an int, a string, a block by its first
 * field. *)
type ('a, 'b) t

val hash : 'a -> int
val create : int -> ('a, 'b) t
val add : ('a, 'b) t -> 'a -> 'b -> unit
val find : ('a, 'b) t -> 'a -> 'b
val mem : ('a, 'b) t -> 'a -> bool
val replace : ('a, 'b) t -> 'a -> 'b -> unit
