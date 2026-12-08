(* The document model: a text is its characters, edited in place, and
 * every text of u-IX is one: a file's, a viewer's menu, the log of the
 * commands, the tool of commands to click. Oberon's Texts are pieces
 * with fonts and colours; these are plain characters for now, the
 * attributes coming with the word processor (stage 7).
 *)

type t

val create : string -> t
val contents : t -> string
val length : t -> int
val get : t -> int -> char

(* sub t from to: the characters from from to to, to excluded. *)
val sub : t -> int -> int -> string

(* insert t at s: s inserted before the character at. *)
val insert : t -> int -> string -> unit

(* delete t from to: the characters from from to to removed. *)
val delete : t -> int -> int -> unit

(* The line around at: from the character after the '\n' before it to
 * the '\n' after it, excluded. *)
val line : t -> int -> int * int
