(* the unit Kinds' comments name *)

val exists : int -> int
val value : int

type t = { a : int }
type opaque

module Sub : sig
  val inner : int -> int
end
