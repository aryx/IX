(*s: micro/machine/hosts/unix/MachineWord.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The machine's words in its memory, which each host reads its own way:
 * this one with OCaml's primitives, ../tix/MachineWord.ml with
 * tiny-ml's runtime's.
 *
 * A word is 31 bits, sign-extended, so that it is an int of every host;
 * in memory, its 4 bytes, little-endian, the top bit a copy of bit 30.
 *)

(*s: function [[MachineWord.word]] *)
(* [word w]: w kept to 31 bits. On a host of 31-bit ints it is w; on
 * others, 1 lsl 30 is bit 30, not min_int. *)
let word (w : int) : int = (w land 0x3fffffff) - (w land (1 lsl 30))
(*e: function [[MachineWord.word]] *)

(*s: externals [[MachineWord]] *)
(* Without Bytes' check of the address: twice, it made the machine 20%
 * slower. Read byte by byte, as ../tix/MachineWord.ml does, 2.3 times slower.
 * dune puts this file in this host's Machine.ml (dune), so that load
 * and store are inlined into Machine.step in the dev profile too. *)
external get32 : bytes -> int -> int32 = "%caml_bytes_get32u"
external set32 : bytes -> int -> int32 -> unit = "%caml_bytes_set32u"
(*e: externals [[MachineWord]] *)

(*s: functions [[MachineWord]] load and store *)
(* [load mem a]: the word at a; [store mem a w]: w's low 32 bits at a.
 * Neither checks a: the machine does. *)
let load (mem : bytes) (a : int) : int = word (Int32.to_int (get32 mem a))
let store (mem : bytes) (a : int) (w : int) : unit =
  set32 mem a (Int32.of_int w)
(*e: functions [[MachineWord]] load and store *)

(*s: functions [[MachineWord]] memory *)
(* The memory: the host's bytes (tiny-machine's microcpu has its own,
 * tiny/TinyMachine/accel/MachineWord.ml). Unchecked, as load and store. *)
type mem = bytes
let make (n : int) : mem = Bytes.make n '\000'
let size (mem : mem) : int = Bytes.length mem
let byte (mem : mem) (a : int) : int = Char.code (Bytes.get mem a)
let set_byte (mem : mem) (a : int) (c : int) : unit =
  Bytes.set mem a (Char.chr (c land 0xff))
let fill (mem : mem) (a : int) (n : int) (c : int) : unit =
  Bytes.fill mem a n (Char.chr (c land 0xff))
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
(*e: functions [[MachineWord]] memory *)
(*e: micro/machine/hosts/unix/MachineWord.ml *)
