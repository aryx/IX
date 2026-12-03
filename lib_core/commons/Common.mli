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

(* String_, as String_.mli: tiny/'s programs open Common and find it
 * there, TinyLibCore's String_ being in its Common *)
module String_ : sig
  val drop_prefix : string -> int -> string
end
