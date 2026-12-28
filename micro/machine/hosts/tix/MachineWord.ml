(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *)

(* opti: a word in one load or store, as ../unix/MachineWord.ml with
 * OCaml's primitives: tiny-ml's runtime's ml_bytes_unsafe_get_word and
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

(* The memory: the host's bytes (tiny-machine's microcpu has its own,
 * tiny/TinyMachine/accel/MachineWord.ml). Unchecked, as load and store. *)
type mem = bytes
let make (n : int) : mem = Bytes.make n '\000'
let size (mem : mem) : int = Bytes.length mem
let byte (mem : mem) (a : int) : int = Char.code (Bytes.get mem a)
let set_byte (mem : mem) (a : int) (c : int) : unit =
  Bytes.set mem a (Char.chr (c land 0xff))
(* (tiny-ml's Bytes has no fill) *)
let fill (mem : mem) (a : int) (n : int) (c : int) : unit =
  for k = a to a + n - 1 do set_byte mem k c done
let blit (mem : mem) (src : int) (dst : int) (n : int) : unit =
  Bytes.blit mem src mem dst n
let sub (mem : mem) (a : int) (n : int) : string = Bytes.sub_string mem a n
let of_string (s : string) (from : int) (mem : mem) (a : int) (n : int) :
    unit =
  Bytes.blit_string s from mem a n
let to_bytes (mem : mem) (a : int) (b : bytes) (at : int) (n : int) : unit =
  Bytes.blit mem a b at n
let of_bytes (b : bytes) (at : int) (mem : mem) (a : int) (n : int) : unit =
  Bytes.blit b at mem a n
