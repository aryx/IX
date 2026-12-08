(* The parser of u-ML: a file's tokens to its items, following
 * micro/docs/language.md's grammar. It is recursive descent with
 * backtracking, a PEG written by hand: the helpers at the top (accept,
 * expect, sep_by, items) are the PEG's primitives, and each rule of the
 * grammar is a function. u-ML has no operators of its own, so a
 * library of combinators would read worse than these functions
 * (notes/notes_language_choice.md). The sugar the parser removes is
 * listed in Tree. Errors raise Lexer.Error. *)

(* parse file text *)
val parse : string -> string -> Tree.item list
