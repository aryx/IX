(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *)

(* The words byte by byte: tiny-ml has no primitive reading four bytes
 * as an int (micro/docs/plans/plan_micro_under_tiny.md). *)

let word (w : int) : int = (w land 0x3fffffff) - (w land (1 lsl 30))

let load (mem : bytes) (a : int) : int =
  word
    (Char.code (Bytes.get mem a)
    lor (Char.code (Bytes.get mem (a + 1)) lsl 8)
    lor (Char.code (Bytes.get mem (a + 2)) lsl 16)
    lor (Char.code (Bytes.get mem (a + 3)) lsl 24))

let store (mem : bytes) (a : int) (w : int) : unit =
  Bytes.set mem a (Char.chr (w land 0xff));
  Bytes.set mem (a + 1) (Char.chr ((w asr 8) land 0xff));
  Bytes.set mem (a + 2) (Char.chr ((w asr 16) land 0xff));
  Bytes.set mem (a + 3) (Char.chr ((w asr 24) land 0xff))
