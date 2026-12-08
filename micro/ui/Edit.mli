(* The editor's commands, as one clicks them in any text (the trial's
 * Edit): a command takes the capabilities first, env, which the
 * toplevel binds (Toplevel.mli). It prints nothing; it returns a
 * value, which the toplevel prints with its type in the log.
 *
 *     Edit.open_ env "notes"      - : unit = ()
 *     Edit.store env              - : int = 1834
 *)

(* open_ env file: a viewer of the file, empty when there is none. *)
val open_ : Cap.t -> string -> unit

(* store env: the current viewer's text written to its file; the bytes
 * written. *)
val store : Cap.t -> int
