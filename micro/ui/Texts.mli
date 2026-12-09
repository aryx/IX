(* The document model: a text is its characters, edited in place, and
 * every text of u-IX is one: a file's, a viewer's menu, the log of the
 * commands, the tool of commands to click. Each character has a look,
 * as Oberon's Texts give each piece a font and a colour; u-IX has one
 * font, so a look is a kind, and Frames chooses how it shows
 * (plan_micro_ix.md, "Stage 7: the document model").
 *)

type look = Plain | Heading | Strong | Emphasis | Code

(* An element (Oberon's, after Szyperski's Write): a character, '\001',
 * that stands for an object drawn in its box of the line, and clicked
 * there: a calculator in a page. The text keeps with it the phrase
 * that made it, which a document stores, to make it again when read
 * (Doc): closures cannot be written. *)
type element = {
  size : int * int;  (* its box's width and height *)
  paint : Graphics.bitmap -> Font.t -> Graphics.rect -> unit;
  press : Graphics.rect -> int -> int -> unit;  (* the left button at x y *)
  on_key : char -> unit;  (* a key, after a click on it *)
  on_tick : unit -> bool;  (* a tenth of a second passed: draw again? *)
}

type t

(* A text of plain characters. *)
val create : string -> t

(* The characters, without the elements'. *)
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

(* delete t from to: the characters from from to to removed, the
 * elements among them too. *)
val delete : t -> int -> int -> unit

(* insert_element t at phrase e: e's character inserted before at, e
 * made by phrase ("Calc.element ()"). *)
val insert_element : t -> int -> string -> element -> unit

(* The element the character at stands for, if it is one. *)
val element : t -> int -> element option

(* The phrase that made the element at; Not_found if none is there. *)
val phrase : t -> int -> string

val elements : t -> element list

(* The line around at: from the character after the '\n' before it to
 * the '\n' after it, excluded. *)
val line : t -> int -> int * int
