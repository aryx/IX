(* A stack of ints, its type abstract. *)
type t

exception Empty

val create : unit -> t
val push : t -> int -> unit
val pop : t -> int
val size : t -> int
