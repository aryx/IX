(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyMachineMixCpu.mli *)

(* the runtime's (unix.c), as lib_core's Unix declares it: a string's
 * argument its address, an int its value *)
external syscall : int -> Obj.t array -> int = "unix_syscall"

(* the device's, as machine/raspberry/accel/Tinycpu.ml has them: its size, where
 * its memory starts, the control page's words, its magic ("tcpu") *)
let size = 0x10100000
let memory_at = 0x100000
let w_pc = 16
let w_lo = 17
let w_k = 21
let w_run = 22
let w_magic = 23
let magic = 0x75706374l

type control = (int32, Bigarray.int32_elt, Bigarray.c_layout) Bigarray.Array1.t

(* Plan 9's segattach (28): the segment's address, or None; segdetach
 * (29) *)
let attach () : int option =
  let a = Array.make 6 (Obj.repr 0) in
  a.(1) <- Obj.repr "tinycpu";
  a.(3) <- Obj.repr size;
  let r = syscall 28 a in
  if r < 0 && r > -4096 then None else Some r

let detach (addr : int) : unit =
  let a = Array.make 6 (Obj.repr 0) in
  a.(0) <- Obj.repr addr;
  ignore (syscall 29 a)

let get (c : control) (w : int) : int = Int32.to_int (Bigarray.Array1.get c w)
let set (c : control) (w : int) (v : int) : unit =
  Bigarray.Array1.set c w (Int32.of_int v)

(* the JIT's contract (TinyMachineDevices.jit): k instructions at most in
 * the window, how many ran *)
let run (c : control) (mc : TinyMachineDevices.machine) (lo : int)
    (hi : int) (off : int) (top : int) (k : int) : int =
  let m = mc.cpu in
  for i = 0 to 15 do Bigarray.Array1.set c i (Bigarray.Array1.get m.r i) done;
  set c w_pc m.pc;
  set c w_lo lo; set c (w_lo + 1) hi; set c (w_lo + 2) off;
  set c (w_lo + 3) top;
  set c w_k k;
  set c w_run 0;
  let ran = get c w_run in
  for i = 0 to 15 do Bigarray.Array1.set m.r i (Bigarray.Array1.get c i) done;
  m.pc <- TinyMachineCPU.addr (get c w_pc);
  ran

let use () : bool =
  match attach () with
  | None -> false
  | Some addr ->
      let c : control =
        Bigarray.Array1.at Bigarray.int32 Bigarray.c_layout addr 1024 in
      (* (a segment with no device behind it, given back: its 257 MB of
       * addresses are the break's room) *)
      if Bigarray.Array1.get c w_magic <> magic then begin
        prerr_string
          (Printf.sprintf
             "tiny-machine: a tinycpu segment at 0x%x, but its word 23 is \
              0x%lx, not Tinycpu's\n" addr (Bigarray.Array1.get c w_magic));
        detach addr;
        false
      end
      else begin
        TinyMachineCPU.made := (fun n ->
          Bigarray.Array1.at Bigarray.char Bigarray.c_layout
            (addr + memory_at) n);
        TinyMachineDevices.jit := Some (run c);
        true
      end
