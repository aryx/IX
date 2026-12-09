(* The editor's commands, as one clicks them in any text: a command
 * takes the capabilities first, env, which the
 * toplevel binds (Toplevel.mli). It prints nothing; it returns a
 * value, which the toplevel prints with its type in the log.
 *
 *     Edit.open_ env "notes"      - : unit = ()
 *     Edit.store env              - : int = 1834
 *)

(* open_ env file: a viewer of the file, empty when there is none; a
 * document (Doc) when its name ends in .md. *)
val open_ : Cap.t -> string -> unit

(* look l: the last selection given the look l, wherever it is:
 *     Edit.look Texts.Strong *)
val look : Texts.look -> unit

(* store env: the current viewer's text written to its file; the bytes
 * written. *)
val store : Cap.t -> int

(* insert phrase: the element the phrase makes put at the last
 * selection's start, and kept as the phrase in its document:
 * Edit.insert "Calc.element ()". *)
val insert : string -> unit
