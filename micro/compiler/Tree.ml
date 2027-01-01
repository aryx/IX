(*s: micro/compiler/Tree.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *)

(* u-ML's abstract syntax, what Parser makes of a module and what Types
 * and Compile read. The parser removes some of the grammar's sugar:
 * fun a b -> e is two Funs, a parameter that is a pattern is a match
 * of the parameter, [a; b] is a :: (b :: []), a && b an If, a .( i ) a
 * call of Array.get. A name is its path as written ("x", "List.map",
 * "Some", "Shape.Circle"). A line is kept where an error or
 * Match_failure needs one.
 *
 * dropped:
 * Against tiny-ml's tree (TinyML's Tree): the patterns of records and
 * the as-patterns, and the tables of constructors and fields, which are
 * Types' and Emit's here. *)

(*****************************************************************************)
(* Types, patterns and expressions *)
(*****************************************************************************)

(*s: types [[Tree]] names and lines *)
type id = string  (* a name, with its path if it has one: x, List.map *)
type loc = int  (* a line of the source *)
(*e: types [[Tree]] names and lines *)

(*s: type [[Tree.ty]] *)
type ty =
  | Tyvar of id
  | Tycon of id * ty list  (* int, 'a list, Shape.t *)
  | Tyarrow of ty * ty
  | Tytuple of ty list
(*e: type [[Tree.ty]] *)

(*s: type [[Tree.pat]] *)
type pat =
  | Pany
  | Pvar of id
  | Pint of int
  | Pchar of int
  | Pstring of string
  | Pconstr of id * pat list  (* true, [], ::, Some, C (a, b) *)
  | Ptuple of pat list
  | Por of pat * pat
  | Ptyped of pat * ty
(*e: type [[Tree.pat]] *)

(*s: type [[Tree.expr]] *)
type expr =
  | Int of int
  | Char of int
  | String of string
  | Id of id  (* x, List.map, or an operator, + *)
  | Constr of id * expr list
  | Apply of expr * expr list
  | Fun of id * ty option * expr
  | Let of (id * expr) list * expr
  | Letrec of id * expr * expr  (* f, a Fun, in *)
  | Match of expr * case list * loc  (* its line, for Match_failure *)
  | Try of expr * case list
  | If of expr * expr * expr
  | Seq of expr * expr
  | Tuple of expr list
  | Record of (id * expr) list
  | With of expr * (id * expr) list
  | Field of expr * id
  | Setfield of expr * id * expr
  | While of expr * expr
  | For of id * expr * expr * expr  (* i, from, to, body *)
  | Annot of expr * ty
(*e: type [[Tree.expr]] *)

(*s: type [[Tree.case]] *)
and case = { cpat : pat; cguard : expr option; cbody : expr }
(*e: type [[Tree.case]] *)

(*****************************************************************************)
(* Items *)
(*****************************************************************************)

(*s: types [[Tree]] definition of a type *)
type tydef_kind =
  | Alias of ty
  | Variant of (id * ty list) list  (* C of a * b: two arguments *)
  | Recordty of (id * bool * ty) list  (* a field, mutable, its type *)

type tydef = { tname : id; tparams : id list; tkind : tydef_kind }
(*e: types [[Tree]] definition of a type *)

(*s: type [[Tree.item]] *)
type item =
  | Ilet of bool * (id * expr) list * loc
  | Itype of tydef list
  | Iexn of id * ty list
  | Iext of id * ty * string  (* its name, its type, the primitive *)
(*e: type [[Tree.item]] *)
(*e: micro/compiler/Tree.ml *)
