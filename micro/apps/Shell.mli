(* The shell: a line of commands, as Unix's, translated to a phrase and
 * run by the toplevel. A command is a value of Utils, which the
 * toplevel knows with its type:
 *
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
 *
 * The files' names make directories ("micro/ui/Help.md": micro/, then
 * ui/), though Files has none: ls lists the current directory, cd and
 * pwd change and print it, and a disk command's words (its type starts
 * with Cap.t: cat, cp, rm) are files from it; a filter's (grep, head)
 * are not. Two directories are made of the toplevel's values, as Plan
 * 9's /proc is of its processes: /bin, Utils', the commands, and
 * /mod/M, the module M's, each with its type.
 * micro/docs/plans/plan_micro_ix.md, "The shell", says why.
 *)

(* The console's and the viewer's prompt. *)
val prompt : string

(* run env line: its answer; help lists the commands, help M the values
 * of the module M. *)
val run : Cap.t -> string -> string

(* open_ env: a viewer of the shell, in the user's track. *)
val open_ : Cap.t -> unit
