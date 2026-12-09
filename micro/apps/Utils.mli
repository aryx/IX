(* The utilities, as functions to apply at the toplevel: t-IX's
 * tiny-utils (cat, ls, wc, grep...) without the programs. A filter is
 * a function from a string to a value, and a pipe is an application:
 *
 *     t-IX:  grep let Edit.ml | wc -l
 *     u-IX:  List.length (Utils.grep "let" (Utils.cat env "Edit.ml"))
 *
 * What is lost is the stream: the whole text is in memory before the
 * first function starts, where cat prints each piece as it is read. What
 * is won: a result keeps its type (wc's three ints, grep's lines, a
 * list to give List.length), not text that each program parses again.
 * Patterns are substrings, not regular expressions.
 *)

(* The files, in the order of the directory. *)
val ls : Cap.t -> string list

val cat : Cap.t -> string -> string

(* cp env from to *)
val cp : Cap.t -> string -> string -> unit

val rm : Cap.t -> string -> unit

(* The text's lines; a last newline ends a line, not starts one. *)
val lines : string -> string list

(* Lines, words, bytes. *)
val wc : string -> int * int * int

(* grep pattern text: the lines where pattern is. *)
val grep : string -> string -> string list

(* head n text: its first n lines. *)
val head : int -> string -> string list

(* The lines, sorted. *)
val sort : string -> string list
