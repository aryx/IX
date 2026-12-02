(* a module inside a unit, named from the unit's own comments by its
 * short name: Sub.f() is Inner.Sub.f, Sub.g() is not there, reported;
 * Inner.Sub.f() from outside *)
module Sub : sig
  val f : int -> int
end
