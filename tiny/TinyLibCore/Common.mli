(* Common: a subset of lib_core/commons/'s module (see Stdlib.mli) *)
val ( ||| ) : 'a option -> 'a -> 'a

(* bytes as a file holds them, not text (an object, an archive...) *)
type blob = string

(* Error is what a tool finds wrong in its input (a command, a file, a
 * query); the tool's command loop or main tells it to the person. A bug
 * is a Failure instead. *)
exception Error of string
val error : string -> 'a

(* String.split_on_char for a list (see lib_core's Common.mli) *)
module List_ : sig
  val split_on : 'a -> 'a list -> 'a list list
end
