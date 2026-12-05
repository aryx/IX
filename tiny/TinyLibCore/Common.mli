(* Common: a subset of lib_core/commons/'s module (see Stdlib.mli) *)
val ( ||| ) : 'a option -> 'a -> 'a

(* Options in sequence: Option.bind, as a binding operator *)
val ( let* ) : 'a option -> ('a -> 'b option) -> 'b option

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

(* [drop_prefix s n] is s without its first n characters, "" when s has
 * fewer, for a prefix a parser has just matched; [cut c s] is s cut at
 * its first c, the text before and the text after, None when s has no
 * c (see lib_core's Common.mli):
 *
 *     int_of_string_opt (String_.drop_prefix "r12" 1)    (Some 12)
 *     String_.cut '=' "CC=tiny-cc"              Some ("CC", "tiny-cc") *)
module String_ : sig
  val drop_prefix : string -> int -> string
  val cut : char -> string -> (string * string) option
end
