(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *)

(* The machine's words in its memory, which each host reads its own
 * way: this Word.ml with OCaml's primitives, ../tiny/Word.ml byte by byte
 * for tiny-ml, whose ints have 31 bits and which has none.
 *
 * A word is 31 bits, sign-extended, so that it is an int of every host;
 * in memory, its 4 bytes, little-endian, the top bit a copy of bit 30. *)

(* word w: w kept to 31 bits *)
val word : int -> int

(* load mem a: the word at a; store mem a w: w's low 32 bits at a.
 * Neither checks a: the machine does. *)
val load : bytes -> int -> int
val store : bytes -> int -> int -> unit
