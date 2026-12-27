(* The facts of an index: where each name of a program's toplevel is
 * defined, and where it is used (mini-analyze -index):
 *
 *     let limit = 10            defined_at('Toy.limit', 'Constant', 'Toy.ml', 1).
 *     type t = A | B of int     defined_at('Toy.t', 'Type', 'Toy.ml', 2).
 *                               defined_at('Toy.t.A', 'Constructor', 'Toy.ml', 2).
 *                               defined_at('Toy.t.B', 'Constructor', 'Toy.ml', 2).
 *     let f x = B (x + limit)   defined_at('Toy.f', 'Function', 'Toy.ml', 3).
 *                               used_at('Toy.t.B', 'Toy.ml', 3).
 *                               used_at('Toy.limit', 'Toy.ml', 3).
 *                               used_at('Stdlib.+', 'Toy.ml', 3).
 *
 * index.dl joins the two, and Index_report prints the answer as syncweb
 * reads it. The other analyses do not need these facts, which are many,
 * so they are made for -index alone.
 *
 * design:
 * Two trees are read, for each has what the other lacks. The parser's
 * (Ast) says where a definition is. The scoped one (Scope), once typed,
 * says what a name stands for, whatever was opened, aliased or
 * shadowed. In that second tree three things have lost their place or
 * their name, and the tokens of the text give them back:
 * - a pattern has no line, so its constructors and its fields are looked
 *   for just before the clause's body;
 * - a type's constructors and fields are looked for after the type's name;
 * - an external is only its primitive ("%addint"), so its name is read
 *   where it is used. One that comes from an open is said to be the
 *   unit's own, and so is not found.
 * A type's uses are not said: the scoped tree has no line for a type.
 * Neither are the printers of [@@deriving show], which no one wrote.
 *
 * others:
 * The oldest such index is ctags (Ken Arnold, in BSD), which knows the
 * definitions only and finds them by the look of a line. cscope (Joe
 * Steffen, Bell Labs) has the uses too. In a literate program it is
 * as old as WEB: Knuth's weave prints the index of a program's
 * identifiers, those of their definitions underlined. *)

type fact = string -> Closure_facts.arg list -> unit

(* a unit's .mli: its file, its text and its tree *)
type interface = { ifile : string; itext : string; itree : Ast.signature }

(* a unit's definitions, by its file, its name, its text and its tree.
 * The kinds are syncweb's: Function, Constant, Global (a ref), Type,
 * Constructor, Field, Exception (Toy.exn.Bad). holes are the lines of
 * the types written type t = [%mli]: a reader finds such a type, its
 * constructors and its fields in the interface, so they are said to be
 * defined there. *)
val definitions :
  fact -> string -> string -> string -> Ast.structure ->
  holes:int list -> interface option -> unit

(* a unit's uses, of its own names and of the other units' *)
val uses :
  fact -> string -> string -> string -> Ast.structure -> Scope.item list -> unit
