(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* micro-cpu's words and memory in tiny-machine (MicroCPU): u-IX's
 * memory is micro-machine's, a string in its process, which is a part
 * of tiny-machine's memory, size bytes from base. As
 * micro/machine/hosts/unix/MachineWord.ml, with which
 * micro/machine/Machine.ml is made for this host (the dune file and the mkfile put this one in it).
 *
 * A byte or a copy is checked against the size here: micro/'s hosts
 * leave that to Bytes, and past u-IX's memory is tiny-kernel's. *)

type mem = { ba : TinyMachineCPU.memory; base : int; size : int }

let word (w : int) : int = (w land 0x3fffffff) - (w land (1 lsl 30))

(* load mem a: the word at a; store mem a w: w's low 32 bits at a.
 * Neither checks a: the machine does. *)
let load (mem : mem) (a : int) : int =
  word (Int32.to_int (TinyMachineCPU.get32 mem.ba (mem.base + a)))
let store (mem : mem) (a : int) (w : int) : unit =
  TinyMachineCPU.set32 mem.ba (mem.base + a) (Int32.of_int w)

let inside (mem : mem) (a : int) (n : int) : unit =
  if a < 0 || n < 0 || a + n > mem.size then invalid_arg "micro-cpu: address"

let make (n : int) : mem = { ba = TinyMachineCPU.memory n; base = 0; size = n }
let size (mem : mem) : int = mem.size
let byte (mem : mem) (a : int) : int =
  inside mem a 1;
  Char.code (Bigarray.Array1.get mem.ba (mem.base + a))
let set_byte (mem : mem) (a : int) (c : int) : unit =
  inside mem a 1;
  Bigarray.Array1.set mem.ba (mem.base + a) (Char.chr (c land 0xff))
(* (as Bytes.blit, the bytes may overlap: from the end when dst is
 * above src) *)
let fill (mem : mem) (a : int) (n : int) (c : int) : unit =
  inside mem a n;
  let c = Char.chr (c land 0xff) in
  for i = mem.base + a to mem.base + a + n - 1 do
    Bigarray.Array1.set mem.ba i c
  done
let blit (mem : mem) (src : int) (dst : int) (n : int) : unit =
  inside mem src n;
  inside mem dst n;
  let copy i =
    Bigarray.Array1.set mem.ba (mem.base + dst + i)
      (Bigarray.Array1.get mem.ba (mem.base + src + i)) in
  if dst > src then for i = n - 1 downto 0 do copy i done
  else for i = 0 to n - 1 do copy i done
let sub (mem : mem) (a : int) (n : int) : string =
  inside mem a n;
  String.init n (fun i -> Bigarray.Array1.get mem.ba (mem.base + a + i))
let of_string (s : string) (from : int) (mem : mem) (a : int) (n : int) :
    unit =
  inside mem a n;
  for i = 0 to n - 1 do
    Bigarray.Array1.set mem.ba (mem.base + a + i) s.[from + i]
  done
let to_bytes (mem : mem) (a : int) (b : bytes) (at : int) (n : int) : unit =
  inside mem a n;
  for i = 0 to n - 1 do
    Bytes.set b (at + i) (Bigarray.Array1.get mem.ba (mem.base + a + i))
  done
let of_bytes (b : bytes) (at : int) (mem : mem) (a : int) (n : int) : unit =
  inside mem a n;
  for i = 0 to n - 1 do
    Bigarray.Array1.set mem.ba (mem.base + a + i) (Bytes.get b (at + i))
  done
