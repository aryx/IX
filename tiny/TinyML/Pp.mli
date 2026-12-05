(* tiny-ml's extensions, rewritten into the ML the passes after know,
 * as mlpp does in mini-ml: the same constructs, the same meaning, so
 * that a file reads the same under both compilers (and under OCaml, by
 * mini-ml -pp). The lexer and the parser know only
 * the general form, [% and a name, then an expression; what each name
 * means is here:
 *
 *     tokens --mli--> tokens --Parser--> items --items--> items --Types-->
 *
 * - type t = [%mli]: t's right side is its declaration's in the .mli.
 *   On the tokens, before the parse, since the parser records a type's
 *   constructors as it reads them.
 * - [%s "prefix" ^ rest], anywhere in a clause's pattern: the string
 *   cut by literals and names, (n : int) a number. On the tree: a
 *   variable in the pattern, a guard that cuts it (Mlinternal.cut())
 *   with the clause's guard inside, and the cut again for the body,
 *   since a guard cannot give its names to the body.
 *
 * An extension anywhere else (a let's pattern, a function's parameter)
 * is left in the tree, and the type checker refuses it. *)

(* the tokens, each type t = [%mli] given t's right side in the .mli,
 * whose tokens the function gives (read only if one is asked for) *)
val mli :
  (Lexer.token * int) array -> (unit -> (Lexer.token * int) array) ->
  (Lexer.token * int) array

(* the items, each clause's [%s] rewritten *)
val items : (Tree.item * int) list -> (Tree.item * int) list
