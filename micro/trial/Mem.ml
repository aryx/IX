(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The host's Mem: the memory is a Bytes. In u-IX each function is an
 * instruction, and this file does not exist.
 *)

let size : int = 65536

let bytes : bytes = Bytes.make size '\000'

let peek_byte (a : int) : int = Char.code (Bytes.get bytes a)

let poke_byte (a : int) (b : int) : unit =
  Bytes.set bytes a (Char.chr (b land 0xff))

(* The word's low 31 bits, sign-extended from bit 30, as the machine
 * makes an int of a word: the top byte's 7 low bits, read as a signed
 * number, then the other three bytes. No constant here needs more than
 * 31 bits, so tiny-ml compiles it too. *)
let peek (a : int) : int =
  let top = peek_byte (a + 3) land 0x7f in
  let top = if top >= 0x40 then top - 0x80 else top in
  (top lsl 24) lor (peek_byte (a + 2) lsl 16) lor (peek_byte (a + 1) lsl 8)
  lor peek_byte a

let poke (a : int) (w : int) : unit =
  poke_byte a w;
  poke_byte (a + 1) (w lsr 8);
  poke_byte (a + 2) (w lsr 16);
  poke_byte (a + 3) (w asr 24)

let sp () : int = size
