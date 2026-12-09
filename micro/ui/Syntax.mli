(* OCaml's highlighting, as basic as can be: the class of each
 * character of a text, scanned anew at each draw, so it is right while
 * the text is typed in and nothing of it is stored with the file. The
 * classes, a byte a character: 'k' a keyword, 'c' a comment (nested),
 * 's' a string or a character, 'u' a capitalized name (a module or a
 * constructor), ' ' the rest. Not OCaml's lexer: a quote is a
 * character's only when it closes two or three characters on (so 'a
 * is a type variable), and a string's escapes are \ and the next.
 *)

val classes : string -> string

(* Whether the file's name ends in .ml or .mli. *)
val is_ocaml : string -> bool
