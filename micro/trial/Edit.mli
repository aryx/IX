(* The editor's commands, as one types or clicks them in any text:
 *
 *     Edit.open_ env "notes"
 *     Edit.search env "word"          - : int option = Some 42
 *     Edit.store env                  - : int = 1834
 *
 * A command is a function whose first argument is the environment
 * (Env.mli says why). It prints nothing: it returns a value, and the
 * toplevel prints it with its type, as OCaml's does. A failure is an
 * exception, which the toplevel catches and prints; the system goes on.
 *)

val open_ : Env.t -> string -> unit

(* search env word: from the caret of the viewer with the focus, the
 * position of word, the caret then after it. *)
val search : Env.t -> string -> int option

(* store env: the focused viewer's text written to its file; the bytes
 * written. *)
val store : Env.t -> int
