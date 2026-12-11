(* The shell: a line of commands, as Unix's, translated to a phrase and
 * run by the toplevel. A command is a value of Utils, which the
 * toplevel knows with its type, so that help lists them, as ls /bin
 * does on Unix:
 *
 *     ls                       Utils.ls (its env given by the toplevel)
 *     cat notes                Utils.cat "notes"
 *     cat notes | head 5       Utils.head 5 (Utils.cat "notes")
 *     1 + 2                    1 + 2: not a command, a phrase
 *
 * A word is a string, a number an int, and a stage's value the next
 * one's last argument; a stage not a command is a function as typed:
 * ls | List.length. A command's answer is printed as a shell does: a
 * string as it is, a string list a line each (Toplevel.answer); a
 * phrase's as the toplevel does, with its type: - : int = 3. In a viewer
 * (open_), or on the console (Console), where each line is a command.
 * micro/docs/plans/plan_micro_ix.md, "The shell", says why.
 *)

(* The console's and the viewer's prompt. *)
val prompt : string

(* translate line: the phrase the line stands for. *)
val translate : string -> string

(* run line: its answer, or help's: help lists the commands, help M the
 * values of the module M. *)
val run : string -> string

(* open_ env: a viewer of the shell, in the user's track. *)
val open_ : Cap.t -> unit
