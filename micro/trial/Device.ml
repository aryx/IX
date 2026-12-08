(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The host's Device: a simulated disk of 64 sectors. In u-IX io is an
 * instruction, and this file does not exist.
 *)

let disk : int = 1

let read : int = 1
let write : int = 2
let sectors : int = 3

let sector_size : int = 512

let nsectors : int = 64

let image : bytes = Bytes.make (nsectors * sector_size) '\000'

(* The count of reads and writes, for the tests to see the cache work. *)
let transfers : int ref = ref 0

let io (device : int) (op : int) (a : int) (b : int) : int =
  if device <> disk then -1
  else if op = sectors then nsectors
  else if a < 0 || a >= nsectors then -1
  else begin
    incr transfers;
    for i = 0 to sector_size - 1 do
      let at = (a * sector_size) + i in
      if op = read then Mem.poke_byte (b + i) (Char.code (Bytes.get image at))
      else Bytes.set image at (Char.chr (Mem.peek_byte (b + i)))
    done;
    0
  end
