(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* What user mode may do with CP15 on mini-qemu's 32-bit boards
 * (Board.user_may()): a program put in user mode runs a barrier, writes
 * and reads its thread register, both allowed, then writes SCTLR, which
 * only the kernel may: an undefined instruction, as on the Pi. Before
 * (2026-12-05), the write was done, and a user program could turn the
 * MMU off or set DACR to manager, passing every check of Mmu32.
 * The words, each said; the vectors at 0, the program at 0x40, the
 * undefined instruction's handler at 0x100.
 * usage: User_cp15.exe   (ok, or FAIL and exit 1) *)

let program =
  [ 0x00, 0xEA00000E;  (* reset: b 0x40 *)
    0x04, 0xEA00003D;  (* undefined instruction: b 0x100 *)
    0x40, 0xE3A00010;  (* mov r0, #0x10 *)
    0x44, 0xE121F000;  (* msr cpsr_c, r0: user mode *)
    0x48, 0xE3A01077;  (* mov r1, #0x77 *)
    0x4C, 0xEE071FBA;  (* mcr p15, 0, r1, c7, c10, 5: DMB, allowed *)
    0x50, 0xEE0D1F50;  (* mcr p15, 0, r1, c13, c0, 2: TPIDRURW, allowed *)
    0x54, 0xEE1D4F50;  (* mrc p15, 0, r4, c13, c0, 2: read back to r4 *)
    0x58, 0xE3A01000;  (* mov r1, #0 *)
    0x5C, 0xEE011F10;  (* mcr p15, 0, r1, c1, c0, 0: SCTLR, the kernel's *)
    0x60, 0xE3A02001;  (* mov r2, #1: not reached *)
    0x64, 0xEAFFFFFE;  (* b . *)
    0x100, 0xE3A03055; (* mov r3, #0x55: the handler ran *)
    0x104, 0xEAFFFFFE  (* b . *) ]

let image =
  let b = Bytes.make 0x108 '\000' in
  List.iter (fun (a, w) -> Bytes.set_int32_le b a (Int32.of_int w)) program;
  Bytes.to_string b

let () =
  let t =
    Board.create
      { pi2 = false; ram_size = 1 lsl 20; ips = 1; log = ignore;
        usb_devices = []; sd = None; serial0 = ignore; serial1 = ignore;
        console = 0 } in
  Board.load_raw t ~addr:0 image;
  Board.run t ~batch:100;
  let (st : Arm32_isa.state), _, _ = Board.parts t in
  let says = [
    "the thread register written and read in user mode", st.r.(4) = 0x77;
    "SCTLR's write an undefined instruction", st.r.(3) = 0x55;
    "the instruction after it not run", st.r.(2) = 0;
    "in the undefined instruction's mode", st.mode = 0x1b;
  ] in
  let bad = List.filter (fun (_, ok) -> not ok) says in
  List.iter (fun (what, ok) ->
    print_endline ((if ok then "ok " else "FAIL ") ^ "user CP15: " ^ what)) says;
  if bad <> [] then exit 1
