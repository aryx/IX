(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *)

(* On a host of 31-bit ints, word w is w; on others, 1 lsl 30 is bit 30,
 * not min_int. *)
let word (w : int) : int = (w land 0x3fffffff) - (w land (1 lsl 30))

(* Without Bytes' check of the address: twice, it made the machine 20%
 * slower. Read byte by byte, as tiny/Word.ml does, 2.3 times slower.
 * In dune's dev profile (-opaque) load and store are not inlined into
 * Machine.step: the machine is 1.5 times slower than with them in
 * Machine.ml, the price of one Machine.ml for both hosts. *)
external get32 : bytes -> int -> int32 = "%caml_bytes_get32u"
external set32 : bytes -> int -> int32 -> unit = "%caml_bytes_set32u"

let load (mem : bytes) (a : int) : int = word (Int32.to_int (get32 mem a))
let store (mem : bytes) (a : int) (w : int) : unit = set32 mem a (Int32.of_int w)
