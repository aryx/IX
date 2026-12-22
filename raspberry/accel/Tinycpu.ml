(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Tinycpu.mli *)

let memory_at = 0x100000

(* "tcpu" *)
let magic = 0x75706374

(* tiny-machine's memory, TinyMachineDevices.memsize *)
let memsize = 1 lsl 28
let size = memory_at + memsize

(* the control page's words *)
let w_pc = 16
let w_lo = 17
let w_k = 21
let w_run = 22
let w_magic = 23

exception Out

(* a step that needs the machine around the processor: out, before it
 * did anything *)
let out : TinyMachineCPU.env =
  { fetch = (fun _ _ -> raise Out); load = (fun _ _ _ -> raise Out);
    store = (fun _ _ _ _ -> raise Out); sys = (fun _ _ -> raise Out);
    illegal = (fun _ _ -> raise Out) }

let u32 (v : int32) : int = Int32.to_int v land 0xffffffff

(* k instructions at most from the control page's state, which the run
 * leaves there; how many ran. A step that raised Out had moved its pc
 * (TinyMachineCPU.step_in moves it first): put back. *)
let run (ctl : int array) (m : TinyMachineCPU.machine) : int =
  for i = 0 to 15 do
    TinyMachineCPU.set_reg32 m i (Int32.of_int ctl.(i))
  done;
  m.pc <- ctl.(w_pc);
  let lo = ctl.(w_lo) and hi = ctl.(w_lo + 1)
  and off = ctl.(w_lo + 2) and top = ctl.(w_lo + 3) in
  let k = ctl.(w_k) in
  let ran = ref 0 in
  (try
     while !ran < k do
       let pc = m.pc in
       (try TinyMachineCPU.step_in out m lo hi off top
        with Out -> m.pc <- pc; raise Out);
       incr ran
     done
   with Out -> ());
  for i = 0 to 15 do
    ctl.(i) <- u32 (TinyMachineCPU.reg32 m i)
  done;
  ctl.(w_pc) <- m.pc;
  !ran

(* (the memory made at its first use: a board where tiny-machine never
 * runs has none) *)
let create ~base ~map =
  let made = ref None in
  let machine () : TinyMachineCPU.machine =
    match !made with
    | Some m -> m
    | None ->
        (* (the addresses taken modulo its size, as
         * TinyMachineDevices.create sets it) *)
        TinyMachineCPU.memsize := memsize;
        let m = { TinyMachineCPU.r = TinyMachineCPU.registers (); pc = 0;
                  mem = TinyMachineCPU.memory memsize } in
        made := Some m;
        m in
  let ctl = Array.make 1024 0 and ran = ref 0 in
  (* (a word's n bytes from its byte at off: mini-ml reads and writes a
   * Bigarray's int32 a byte at a time. A run starts at the store of
   * the run word's last byte) *)
  let bytes_of v off n =
    (v lsr (8 * (off land 3))) land ((1 lsl (8 * n)) - 1) in
  map "tinycpu" base 0x1000
    { Memory.read =
        (fun off n ->
          let w = off lsr 2 in
          let v =
            if w = w_run then !ran else if w = w_magic then magic
            else ctl.(w) in
          bytes_of v off n);
      write =
        (fun off n v ->
          let w = off lsr 2 and shift = 8 * (off land 3) in
          let mask = ((1 lsl (8 * n)) - 1) lsl shift in
          ctl.(w) <- (ctl.(w) land lnot mask) lor ((v lsl shift) land mask);
          if w = w_run && (off land 3) + n = 4 then
            ran := run ctl (machine ())) };
  let mem () = (machine ()).mem in
  let byte a = Char.code (Bigarray.Array1.unsafe_get (mem ()) a) in
  map "tinycpu memory" (base + memory_at) memsize
    { Memory.read =
        (fun off n ->
          match n with
          | 4 -> u32 (TinyMachineCPU.get32 (mem ()) off)
          | 2 -> byte off lor (byte (off + 1) lsl 8)
          | _ -> byte off);
      write =
        (fun off n v ->
          let mem = mem () in
          match n with
          | 4 -> TinyMachineCPU.set32 mem off (Int32.of_int v)
          | 2 ->
              Bigarray.Array1.unsafe_set mem off (Char.unsafe_chr (v land 255));
              Bigarray.Array1.unsafe_set mem (off + 1)
                (Char.unsafe_chr ((v lsr 8) land 255))
          | _ ->
              Bigarray.Array1.unsafe_set mem off
                (Char.unsafe_chr (v land 255))) }
