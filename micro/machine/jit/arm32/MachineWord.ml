(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The machine's words for micro-machine-jit (MicroMachineJitArm.mli): as
 * ../../hosts/unix/MachineWord.ml, but the memory is a Bigarray, whose bytes
 * the collector does not move and the JIT's code reads, and each write
 * looks whether it is to a word the JIT translated.
 *
 * The table has a word for each word of the memory, so an address of
 * the memory is also the offset of its entry: 0, no block has this
 * word; 1, a block has it; else a block starts at it, and this is the
 * address of the block's arm code. The JIT's code jumps through it.
 * Only the pages of the table that are written take memory: those of
 * the code.
 *)

type bytes_ = (char, Bigarray.int8_unsigned_elt, Bigarray.c_layout)
    Bigarray.Array1.t

type mem = {
  ba : bytes_;
  table : bytes_;
  mutable lo : int;  (* the translated words are from lo to hi *)
  mutable hi : int;
  mutable written : int -> unit;  (* the word there, a block's, changes *)
}

external get32 : bytes_ -> int -> int32 = "%caml_bigstring_get32"
external set32 : bytes_ -> int -> int32 -> unit = "%caml_bigstring_set32"

let word (w : int) : int = (w land 0x3fffffff) - (w land (1 lsl 30))

(* the table's entry for the word at a, a multiple of 4 *)
let entry (mem : mem) (a : int) : int = Int32.to_int (get32 mem.table a)
let set_entry (mem : mem) (a : int) (e : int) : unit =
  set32 mem.table a (Int32.of_int e)

(* the n bytes at a are about to change *)
let changed (mem : mem) (a : int) (n : int) : unit =
  let first = max a mem.lo and last = min (a + n) mem.hi in
  if first < last then begin
    let p = ref (first land lnot 3) in
    while !p < last do
      if entry mem !p <> 0 then mem.written !p;
      p := !p + 4
    done
  end

let load (mem : mem) (a : int) : int = word (Int32.to_int (get32 mem.ba a))
let store (mem : mem) (a : int) (w : int) : unit =
  if a + 4 > mem.lo && a < mem.hi then changed mem a 4;
  set32 mem.ba a (Int32.of_int w)

let zeros (n : int) : bytes_ =
  Bigarray.Array1.create Bigarray.char Bigarray.c_layout n
let make (n : int) : mem =
  { ba = zeros n; table = zeros n; lo = 0; hi = 0; written = ignore }
let size (mem : mem) : int = Bigarray.Array1.dim mem.ba
let byte (mem : mem) (a : int) : int =
  Char.code (Bigarray.Array1.get mem.ba a)
let set_byte (mem : mem) (a : int) (c : int) : unit =
  changed mem a 1;
  Bigarray.Array1.set mem.ba a (Char.chr (c land 0xff))
let fill (mem : mem) (a : int) (n : int) (c : int) : unit =
  changed mem a n;
  let c = Char.chr (c land 0xff) in
  for i = a to a + n - 1 do Bigarray.Array1.set mem.ba i c done
(* (as Bytes.blit, the bytes may overlap: from the end when dst is above
 * src) *)
let blit (mem : mem) (src : int) (dst : int) (n : int) : unit =
  changed mem dst n;
  let copy (i : int) : unit =
    Bigarray.Array1.set mem.ba (dst + i) (Bigarray.Array1.get mem.ba (src + i))
  in
  if (src lor dst lor n) land 3 = 0 && dst < src then
    for i = 0 to (n / 4) - 1 do
      set32 mem.ba (dst + (4 * i)) (get32 mem.ba (src + (4 * i)))
    done
  else if dst > src then for i = n - 1 downto 0 do copy i done
  else for i = 0 to n - 1 do copy i done
let sub (mem : mem) (a : int) (n : int) : string =
  String.init n (fun i -> Bigarray.Array1.get mem.ba (a + i))
let of_string (s : string) (from : int) (mem : mem) (a : int) (n : int) :
    unit =
  changed mem a n;
  for i = 0 to n - 1 do Bigarray.Array1.set mem.ba (a + i) s.[from + i] done
let to_bytes (mem : mem) (a : int) (b : bytes) (at : int) (n : int) : unit =
  for i = 0 to n - 1 do
    Bytes.set b (at + i) (Bigarray.Array1.get mem.ba (a + i))
  done
let of_bytes (b : bytes) (at : int) (mem : mem) (a : int) (n : int) : unit =
  of_string (Bytes.unsafe_to_string b) at mem a n
