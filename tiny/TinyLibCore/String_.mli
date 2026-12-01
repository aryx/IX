(* String_: a subset of lib_core/commons/'s module (see Stdlib.mli).
 * [drop_prefix s n] is s without its first n characters, "" when s has
 * fewer, for a prefix a parser has just matched:
 *
 *     int_of_string_opt (String_.drop_prefix "r12" 1)    (Some 12) *)

val drop_prefix : string -> int -> string
