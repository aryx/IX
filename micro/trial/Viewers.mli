(* The viewers, as far as the trial's commands need them: a stand-in, a
 * list of viewers with no screen behind it, not the viewers of
 * stage 6. *)

type t

(* open_text sc name text: a new viewer of text, given the focus. *)
val open_text : Cap.screen -> string -> Texts.t -> t

(* The viewer with the focus, if any. *)
val focus : Cap.screen -> t option

val name : t -> string
val text : t -> Texts.t
val caret : t -> int
val set_caret : t -> int -> unit
