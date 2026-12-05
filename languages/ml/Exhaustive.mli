(* The check of a match's cases, after the types: a match that misses
 * a case is an error, and so is a case that is never used (OCaml's
 * warnings 8 and 11, which dune makes errors). It is the check ML's
 * patterns are worth most for: a constructor added to a type finds
 * each match to change. tiny-ml has had it from the start (its
 * Types.check_cases()); here it is the same algorithm on Scope's tree.
 *
 * The algorithm is Luc Maranget's usefulness ("Warnings for pattern
 * matching", JFP 2007), the one of OCaml's warnings: a row of patterns
 * is useful after some rows when a value matches it and none of them.
 * A match misses a case when a row of _ is useful after its cases; a
 * case is never used when it is not useful after those before it. A
 * case with a guard may not match, so it covers nothing for the cases
 * after it. A try's cases are not checked: the exceptions they do not
 * name go on up. A let whose pattern can fail is an error too. A
 * binding marked [@@warning "-8"] or "-11" is not checked, as in OCaml.
 *
 * Scope's constructors carry what the check needs: their kind (a
 * constant's number, a block's tag, an exception) and how many
 * constant and block constructors their type has, so that a column is
 * complete when it names them all. An exception's constructors never
 * are, nor literals; a character range is the characters in it.
 *
 * others:
 * OCaml reports an example of a value no case matches; this says only
 * the line, as tiny-ml does. Typing.checks() runs it, for mini-ml's
 * compile; mini-analyze, which reads its toys through Typing, does not. *)

exception Error of int * string

(* the unit's matches, functions and lets checked *)
val unit_ : Scope.item list -> unit
