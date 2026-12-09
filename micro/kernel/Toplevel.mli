(* The toplevel, which is u-IX's shell: a phrase, an expression of u-ML
 * selected or clicked in any text, compiled against every module
 * loaded, run, and its value printed with its type, as OCaml's
 * toplevel prints it:
 *
 *     Files.list env.disk       - : string list = ["init"; ...]
 *     1 + 2                     - : int = 3
 *
 * A phrase is a module of its own, Phrase1, Phrase2..., whose one
 * value is it = fun (env : Cap.t) -> phrase: env is how a command gets
 * the capabilities, and what it may touch is in its type (the trial's
 * Env). A function whose first parameter is a capability is given it
 * from env when the phrase does not (Types.var), as Oberon's commands
 * take no argument: Edit.store is Edit.store env, Files.list is
 * Files.list env.disk. The value is printed by walking it with its type: ints,
 * strings, chars, bools, lists, tuples and options; a function is
 * <fun>, any other value <abstr>.
 *
 * The toplevel is the image's, since only the image's loader knows the
 * loaded modules; they call it through Command, for which serve()
 * leaves it at the kernel's entry.
 *)

type t

(* create l env: the toplevel of the loader l, its phrases given env. *)
val create : Load.t -> Cap.t -> t

(* eval t phrase: what it printed, or the error or the exception. *)
val eval : t -> string -> string

(* serve t: eval t at the kernel's entry, for Command.run(). *)
val serve : t -> unit
