(* The document model: a text is its characters, edited in place, and
 * every text of u-IX is one: a file's, a viewer's menu, the log of the
 * commands, the tool of commands to click. Each character has a look,
 * as Oberon's Texts give each piece a font and a colour; u-IX has one
 * font, so a look is a kind, and Frames chooses how it shows
 * (plan_micro_ix.md, "Stage 7: the document model").
 *)

type look = Plain | Heading | Strong | Emphasis | Code

type t

(* A text of plain characters. *)
val create : string -> t
val contents : t -> string
val length : t -> int
val get : t -> int -> char

(* sub t from to: the characters from from to to, to excluded. *)
val sub : t -> int -> int -> string

val look : t -> int -> look

(* set_look t from to l: the characters from from to to, to excluded,
 * given the look l. *)
val set_look : t -> int -> int -> look -> unit

(* insert t at s: s inserted before the character at, with the look of
 * the character before it, as typing goes on in the same look. *)
val insert : t -> int -> string -> unit

(* delete t from to: the characters from from to to removed. *)
val delete : t -> int -> int -> unit

(* The line around at: from the character after the '\n' before it to
 * the '\n' after it, excluded. *)
val line : t -> int -> int * int
