(* The lexer of u-ML: a file's text to its tokens, each with its line.
 * The keywords and symbols are those of micro/docs/language.md's
 * grammar; a keyword is a Kw, as a symbol is ("let", "->").
 *)

type token =
  | Int of int
  | Char of int
  | String of string
  | Lid of string  (* x, x', M.x *)
  | Uid of string  (* X, M.X *)
  | Tvar of string  (* 'a, without its quote *)
  | Kw of string
  | Eof

type t = { tok : token; tline : int }

(* An error: the file, its line, what is wrong. *)
exception Error of string * int * string

(* tokens file text *)
val tokens : string -> string -> t array

val show : token -> string
