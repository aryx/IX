(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See MicroCPU.mli *)

(* a machine to copy: its fields but the registers and the memory,
 * made at the first call (a megabyte's, which create's image needs) *)
let proto : Machine.t option ref = ref None

let io = Opcode.code Opcode.Io
let halt = Opcode.code Opcode.Halt

let run (ba : TinyMachineCPU.memory) (words : int array) : unit =
  let mem : Machine.Word.mem = { ba; base = words.(4); size = words.(5) } in
  if !proto = None then proto := Some (Machine.create 1 "" false);
  let p = Option.get !proto in
  let m : Machine.t =
    { p with mem; pc = words.(0); sp = words.(1); fp = words.(2);
             limit = words.(3) } in
  let budget = words.(6) in
  let n = ref 0 in
  (try
     while !n < budget do
       let op = Machine.opcode m m.pc in
       if op = io || op = halt then raise Exit;
       let pc = m.pc and sp = m.sp and fp = m.fp in
       (try Machine.step m
        with _ -> m.pc <- pc; m.sp <- sp; m.fp <- fp; raise Exit);
       incr n
     done
   with _ -> ());
  words.(0) <- m.pc;
  words.(1) <- m.sp;
  words.(2) <- m.fp;
  words.(6) <- !n

(* (linked, the unit sets the hook, as the JIT's does: TinyMachineMain
 * does not name it, so a build without accel/ runs u-IX by
 * micro-machine alone) *)
let () = TinyMachineDevices.microcpu := Some run
