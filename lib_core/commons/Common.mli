(* What nearly every file wants when it opens this module. Because every
 * file opens it, it holds very little.
 *
 *   Hashtbl.find_opt t x ||| 0      the value, or 0 when there is none
 *   let* x = find a in              None when there is no x, else what follows
 *   let* y = find x in Some (x, y)  (OCaml's binding operators) *)

(* The value of an option, or a default. It is Option.value without its
 * label. *)
val ( ||| ) : 'a option -> 'a -> 'a

(* Options in sequence: Option.bind, as a binding operator *)
val ( let* ) : 'a option -> ('a -> 'b option) -> 'b option

(* Bytes as a file holds them, not text: an object, an archive, an
 * image, what Marshal.to_string gives and In_channel.input_all reads
 * (git's and SQL's word). OCaml's bytes is the mutable buffer, so this
 * is a string by another name, which says what it holds and is not
 * checked. *)
type blob = string

(* What a tool finds wrong in its input (a command, a file, a query).
 * The tool's command loop or main tells it to the person. A bug raises
 * a Failure instead. *)
exception Error of string
val error : string -> 'a

(* Extensions of the stdlib's List, as xix's Common has them. [split_on
 * sep xs] is String.split_on_char for a list: the elements between each
 * sep, and [] for [] (not [[]]):
 *
 *     split_on 0 [ 1; 2; 0; 3 ]     [ [ 1; 2 ]; [ 3 ] ] *)
module List_ : sig
  val split_on : 'a -> 'a list -> 'a list list
end

(* What OCaml's String lacks and programs keep writing by hand (the
 * underscore says that the module sits beside the stdlib's module and
 * does not replace it, as Fpath_ does).
 *
 * [drop_prefix s n] is s without its first n characters, "" when s has
 * fewer: String.sub s n (String.length s - n), which a parser writes
 * for each prefix it has just matched, as in
 *
 *     int_of_string_opt (String_.drop_prefix "r12" 1)    (Some 12)
 *
 * The name and the order of the arguments are Jane Street's Base's.
 *
 * [cut c s] is s cut at its first c: the text before it and the text
 * after it, None when s has no c. A parser finds a separator, then
 * takes the two sides, String.sub twice with the index's arithmetic:
 *
 *     String_.cut '=' "CC=tiny-cc"     Some ("CC", "tiny-cc")
 *     String_.cut '%' "%.o"            Some ("", ".o")
 *     String_.cut ':' "all"            None
 *
 * The name is Astring's (String.cut ~sep); Base has lsplit2, and
 * Python's str.partition is the same idea. *)
module String_ : sig
  val drop_prefix : string -> int -> string
  val cut : char -> string -> (string * string) option
end
