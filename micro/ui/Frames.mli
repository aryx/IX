(* A text frame: a text shown in a rectangle, from its origin, its
 * lines broken at '\n' and where they reach the right side; with a
 * caret and a selection, both positions in the text. The viewers are
 * made of them, a frame for the menu and one for the body.
 *)

type t = {
  text : Texts.t;
  mutable rect : Graphics.rect;
  mutable org : int;  (* the first character shown *)
  mutable caret : int;  (* -1: none *)
  mutable sel : int * int;  (* from, to; empty when from = to *)
  paper : int;
  mutable ocaml : bool;  (* highlighted as OCaml (Syntax) *)
}

val create : Texts.t -> int -> t

(* The frame of the last selection, which commands act on wherever
 * they are clicked, as in Oberon. *)
val selection : t option ref

(* draw b font f: the frame's paper, its text, its selection inverted,
 * its caret a bar. A look shows by its colour; strong is drawn twice,
 * a pixel apart, a heading is strong and underlined. *)
val draw : Graphics.bitmap -> Font.t -> t -> unit

(* The position of the character at x y, or the text's end. *)
val locate : t -> int -> int -> int

(* The element at x y, if there is one, and its box. *)
val hit : t -> int -> int -> (Texts.element * Graphics.rect) option

(* reveal f at: the origin moved down, a line at a time, until at is
 * shown. *)
val reveal : t -> int -> unit

(* scroll f n: the origin n lines ('\n') down, or up when n is
 * negative. *)
val scroll : t -> int -> unit
