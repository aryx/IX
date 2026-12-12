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
 * Files.contents when f is a Files.t), = < on ints, chars and bools the
 * machine's instruction instead of compare's call, and the annotations
 * removed.
 *
 * The errors are Lexer.Error's, at the line of the toplevel
 * definition. *)

(* A type: a variable, a constructor applied ("int", "list", "->",
 * "*", "Files.t"), or the i-th parameter of a toplevel's type. *)
type ty = Tvar of tvar | Tcon of string * ty list | Tgen of int
and tvar = { mutable tlink : ty option; tid : int }

type state

val create : unit -> state

(* The values checked so far, each by its qualified name ("Utils.ls"),
 * the latest first (Toplevel.names). *)
val values : state -> (string * ty) list

(* check_module st file name items: the items with their names
 * qualified. *)
val check_module : state -> string -> string -> Tree.item list -> Tree.item list

(* check_interface st file name items: the interface (X.mli) of the
 * module just checked, its items. Each val must be in the module, with
 * a type at least as general; then the next modules see only the
 * interface's values, with its types, and a type it leaves abstract
 * without its definition, constructors and fields. *)
val check_interface : state -> string -> string -> Tree.item list -> unit

(* check_phrase st name items: a phrase of the toplevel, the items of
 * the module name defining it, checked without the rule of signatures
 * (language.md); the type of it. *)
val check_phrase : state -> string -> Tree.item list -> Tree.item list * ty

(* t with its variables' bindings followed and its abbreviations
 * expanded, at its head; a type as written. *)
val head : state -> ty -> ty
val show_type : ty -> string
