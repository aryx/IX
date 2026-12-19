(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *)

(* opti: a word in one load or store, as ../unix/Word.ml with OCaml's
 * primitives: tiny-ml's runtime's ml_bytes_unsafe_get_word and
 * set_word (tiny/runtime/ml/ml.c), which its Opti makes inline when the
 * address is a multiple of 4. Unsafe as OCaml's get32u: Machine.get and
 * set check the address, and the other calls are within their bytes.
 * Read byte by byte, the words were 65% of the machine's instructions
 * on t-IX (micro/docs/plans/done/plan_micro_under_tiny.md).
 * old: load as word (Char.code (Bytes.get mem a) lor (Char.code
 * (Bytes.get mem (a + 1)) lsl 8) lor ...), store as four Bytes.set of
 * (w asr 8k) land 0xff. *)
external load : bytes -> int -> int = "ml_bytes_unsafe_get_word"
external store : bytes -> int -> int -> unit = "ml_bytes_unsafe_set_word"

let word (w : int) : int = (w land 0x3fffffff) - (w land (1 lsl 30))
