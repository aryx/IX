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
 *   and keeps the names' values in a cell, the clause's guard inside,
 *   and the body taking them from the cell, since a guard cannot give
 *   its names to the body.
 *   For example, tiny-as reads a register (TinyAssembler.reg()) with
 *
 *       | [ Word [%s "r" ^ (n : int)] ] when n >= 0 && n < 16 -> n
 *
 *   where it took four lines before:
 *
 *       | [ Word w ] when String.length w >= 2 && w.[0] = 'r' ->
 *           (match int_of_string_opt (String_.drop_prefix w 1) with
 *            | Some n when n >= 0 && n < 16 -> n
 *            | _ -> M.error ("not a register: " ^ w))
 * - [%view f p], anywhere in a clause's pattern: the value given to f,
 *   f's result matched by p, the next clause tried when it does not
 *   match; p is written as an expression, f's last argument. As [%s],
 *   f called once, in the guard.
 *
 * An extension anywhere else (a let's pattern, a function's parameter)
 * is left in the tree, and the type checker refuses it.
 *
 * dropped:
 * - Attributes: the lexer skips them, so [@@deriving show] derives
 *   nothing. A file that wants a printer for -debug defines its own
 *   show_x before the type (TinyShell's show_cmd prints "NO DERIVING"),
 *   and under mini-ml the derived one replaces it.
 * - mini-ml's [%bits] and its type classes ([@@class], [%using: t]):
 *   tiny/ uses none of them.
 * - Writing the result as OCaml text, as mini-ml -pp does: the rewrite
 *   happens on the tokens and trees inside tiny-ml. That is why dune
 *   builds tiny/ by OCaml through mini-ml -pp. *)

(* the tokens, each type t = [%mli] given t's right side in the .mli,
 * whose tokens the function gives (read only if one is asked for) *)
val mli :
  (Lexer.token * int) array -> (unit -> (Lexer.token * int) array) ->
  (Lexer.token * int) array

(* the items, each clause's [%s] rewritten *)
val items : (Tree.item * int) list -> (Tree.item * int) list
