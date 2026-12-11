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

(* value t phrase ty: the phrase's value, its type ty as printed
 * ("Texts.element"); Failure when it is another, the error or the
 * exception raised when there is one. *)
val value : t -> string -> string -> 'a

(* answer t phrase: as eval, the value printed as a shell prints it, a
 * string as it is, a string list a line each, unit as nothing, any
 * other value as eval does, without its type (Shell). *)
val answer : t -> string -> string

(* names t prefix: the values loaded whose name starts with prefix,
 * "Utils." say, without it, sorted, each with its type as printed. *)
val names : t -> string -> (string * string) list

(* serve t: eval t, value t, answer t and names t at the kernel's entry,
 * for Command. *)
val serve : t -> unit
