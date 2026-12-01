(* ix: what OCaml's String lacks and programs keep writing by hand (the
 * underscore says that the module sits beside the library's module and
 * does not replace it, as Fpath_ does).
 *
 * [drop_prefix s n] is s without its first n characters, "" when s has
 * fewer: String.sub s n (String.length s - n), which a parser writes
 * for each prefix it has just matched, as in
 *
 *     int_of_string_opt (String_.drop_prefix "r12" 1)    (Some 12)
 *
 * The name and the order of the arguments are Jane Street's Base's. *)

val drop_prefix : string -> int -> string
