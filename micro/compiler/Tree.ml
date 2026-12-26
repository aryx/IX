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

(*s: type [[Tree.ty]] *)
type ty =
  | Tyvar of string
  | Tycon of string * ty list  (* int, 'a list, Shape.t *)
  | Tyarrow of ty * ty
  | Tytuple of ty list
(*e: type [[Tree.ty]] *)

(*s: type [[Tree.pat]] *)
type pat =
  | Pany
  | Pvar of string
  | Pint of int
  | Pchar of int
  | Pstring of string
  | Pconstr of string * pat list  (* true, [], ::, Some, C (a, b) *)
  | Ptuple of pat list
  | Por of pat * pat
  | Ptyped of pat * ty
(*e: type [[Tree.pat]] *)

(*s: type [[Tree.expr]] *)
type expr =
  | Int of int
  | Char of int
  | String of string
  | Var of string
  | Constr of string * expr list
  | Apply of expr * expr list
  | Fun of string * ty option * expr
  | Let of (string * expr) list * expr
  | Letrec of string * expr * expr  (* f, a Fun, in *)
  | Match of expr * case list * int
  | Try of expr * case list * int
  | If of expr * expr * expr
  | Seq of expr * expr
  | Tuple of expr list
  | Record of (string * expr) list
  | With of expr * (string * expr) list
  | Field of expr * string
  | Setfield of expr * string * expr
  | While of expr * expr
  | For of string * expr * expr * expr  (* i, from, to, body *)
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
  | Variant of (string * ty list) list  (* C of a * b: two arguments *)
  | Recordty of (string * bool * ty) list  (* a field, mutable, its type *)

type tydef = { tname : string; tparams : string list; tkind : tydef_kind }
(*e: types [[Tree]] definition of a type *)

(*s: type [[Tree.item]] *)
type item =
  | Ilet of bool * (string * expr) list * int
  | Itype of tydef list
  | Iexn of string * ty list
  | Iext of string * ty * string
(*e: type [[Tree.item]] *)
(*e: micro/compiler/Tree.ml *)
