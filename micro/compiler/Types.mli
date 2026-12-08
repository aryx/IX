(* The type checker: Hindley-Milner, as OCaml's without its modules,
 * objects and labels. Every toplevel definition says its type (its
 * parameters' and its result's, language.md), so a toplevel is checked
 * against its signature and is the only one generalized: a local let
 * is monomorphic, as in the corpus. A module's .mli, when it has one,
 * is checked against it after, and is what the next modules see
 * (check_interface()).
 *
 * It also rewrites the tree so that Compile needs no types: every
 * global name qualified (map in List is List.map, Some is
 * Stdlib.Some), each field by its record's type (f.contents is
 * Files.contents when f is a Files.t), and = < on ints, chars and
 * bools the machine's instruction instead of compare's call.
 *
 * The errors are Lexer.Error's, at the line of the toplevel
 * definition. *)

type state

val create : unit -> state

(* check_module st file name items: the items with their names
 * qualified. *)
val check_module : state -> string -> string -> Tree.item list -> Tree.item list

(* check_interface st file name items: the interface (X.mli) of the
 * module just checked, its items. Each val must be in the module, with
 * a type at least as general; then the next modules see only the
 * interface's values, with its types, and a type it leaves abstract
 * without its definition, constructors and fields. *)
val check_interface : state -> string -> string -> Tree.item list -> unit
