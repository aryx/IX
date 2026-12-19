(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyMachineArm64.mli *)

open TinyLibMachine
module CPU = TinyMachineCPU

let usage = "usage: tiny-arm64 [-m megabytes] image prog.s"

let help = usage ^ {|
tiny-arm64 translates an image of tiny-machine's (tiny-lk -raw's, what
tiny-cpu runs) into arm64 assembly for Linux, GNU's syntax, with its own
start and its three system calls (no C library). The program then runs
on the host at the host's speed, to time tiny-cc's and tiny-ml's code
against other compilers'. For example:
  tiny-arm64 -m 16 bdd bdd.s
  gcc -nostdlib -static -o bdd.arm64 bdd.s
  ./bdd.arm64                  prints what tiny-cpu -m 16 bdd prints
-m is tiny-cpu's: the memory's size in MB (1 by default).
|}

exception Usage

(*****************************************************************************)
(* The registers *)
(*****************************************************************************)

(* Guest register i in host register host.(i): r0 is the zero register,
 * and x0, x8 (the system calls'), x16 and x17 (scratch) stay free.
 * x26 holds the image's number of words, x27 the table of each word's
 * translation, x28 the memory's base. *)
let host = [| 31; 1; 2; 3; 4; 5; 6; 7; 9; 10; 11; 12; 13; 14; 15; 18 |]

let w i = if host.(i) = 31 then "wzr" else Printf.sprintf "w%d" host.(i)

(*****************************************************************************)
(* Constants *)
(*****************************************************************************)

(* A 32-bit value into the register named [r]: one movz or movn when
 * it can, else a movz and a movk *)
let const (r : string) (v : int) : string list =
  let v = CPU.m32 v in
  if v < 0x10000 || v land 0xffff = 0 then [ Printf.sprintf "mov %s, #0x%x" r v ]
  else if CPU.m32 (lnot v) < 0x10000 then
    [ Printf.sprintf "mov %s, #%d" r (((v lxor 0x80000000) - 0x80000000)) ]
  else
    [ Printf.sprintf "movz %s, #0x%x" r (v land 0xffff);
      Printf.sprintf "movk %s, #0x%x, lsl 16" r (v lsr 16) ]

(* Whether arm64's logical instructions take v as an immediate: a run
 * of ones, rotated, in an element of 2 to 32 bits, repeated (Arm64.mli
 * of the linker has the long story). A run has two edges, so x xor x
 * rotated by one has two bits set. *)
let bitmask (v : int) : bool =
  let pop x = let n = ref 0 and x = ref x in
    while !x <> 0 do incr n; x := !x land (!x - 1) done; !n in
  v <> 0 && v <> 0xffffffff && List.exists (fun e ->
    let m = (1 lsl e) - 1 in
    let x = v land m in
    let rec rep k acc = if k >= 32 then acc else rep (k + e) (acc lor (x lsl k)) in
    rep 0 0 = v && pop (x lxor ((x lsr 1) lor ((x land 1) lsl (e - 1)))) = 2)
    [ 2; 4; 8; 16; 32 ]

(* r = guest a + k, into the register named [r]. arm64's add immediate
 * reads register 31 as sp, not zero: r0 goes through const. *)
let add_imm (r : string) (a : reg) (k : int) : string list =
  if a = 0 then const r k
  else if k = 0 then [ Printf.sprintf "mov %s, %s" r (w a) ]
  else if k > 0 && k < 4096 then [ Printf.sprintf "add %s, %s, #%d" r (w a) k ]
  else if k < 0 && k > -4096 then [ Printf.sprintf "sub %s, %s, #%d" r (w a) (-k) ]
  else const "w16" k @ [ Printf.sprintf "add %s, %s, w16" r (w a) ]

(*****************************************************************************)
(* An instruction *)
(*****************************************************************************)

let cond = function
  | Eq -> "eq" | Ne -> "ne" | Lt -> "lt" | Ge -> "ge" | Ltu -> "lo" | Geu -> "hs"
let inverse = function
  | Eq -> Ne | Ne -> Eq | Lt -> Ge | Ge -> Lt | Ltu -> Geu | Geu -> Ltu

(* d = a op b, b a register's name *)
let alu (op : alu) (d : string) (a : string) (b : string) : string list =
  let f = Printf.sprintf in
  match op with
  | Add -> [ f "add %s, %s, %s" d a b ] | Sub -> [ f "sub %s, %s, %s" d a b ]
  | Mul -> [ f "mul %s, %s, %s" d a b ]
  | And -> [ f "and %s, %s, %s" d a b ] | Or -> [ f "orr %s, %s, %s" d a b ]
  | Xor -> [ f "eor %s, %s, %s" d a b ]
  (* arm64's shifts by a register take it modulo 32, as tiny-machine's *)
  | Shl -> [ f "lsl %s, %s, %s" d a b ] | Shr -> [ f "lsr %s, %s, %s" d a b ]
  | Sar -> [ f "asr %s, %s, %s" d a b ]
  (* sdiv gives 0 for a division by 0, where tiny-machine gives -1; its
   * one overflow and the remainders (by msub) are already the same *)
  | Div ->
      [ f "sdiv w16, %s, %s" a b; f "cmp %s, wzr" b;
        f "csinv %s, w16, wzr, ne" d ]
  | Rem -> [ f "sdiv w16, %s, %s" a b; f "msub %s, w16, %s, %s" d b a ]
  | Slt -> [ f "cmp %s, %s" a b; f "cset %s, lt" d ]
  | Sltu -> [ f "cmp %s, %s" a b; f "cset %s, lo" d ]

(* The translation of the word at [pc]. [inside t] is t's label, if t
 * is in the image, else a failure's. Writes to r0 are dropped: arm64's
 * register 31 would be sp for some of them. *)
let translate (inside : int -> string) (pc : int) (i : instr option) : string list =
  let f = Printf.sprintf in
  let fail what = const "w16" pc @ [ f "b tm_%s" what ] in
  let mem op size d a k =
    let ins = match size with W -> op | B -> op ^ "b" in
    if a <> 0 && k = 0 then [ f "%s %s, [x28, %s, uxtw]" ins (w d) (w a) ]
    else add_imm "w16" a k @ [ f "%s %s, [x28, w16, uxtw]" ins (w d) ]
  in
  match i with
  | None -> fail "illegal"
  | Some (Alu (_, 0, _, _) | Alui (_, 0, _, _) | Lui (0, _)) -> []
  | Some (Alu (op, d, a, b)) -> alu op (w d) (w a) (w b)
  | Some (Alui (op, d, a, k)) -> (
      match op with
      | Add -> add_imm (w d) a k
      | (And | Or | Xor) when a <> 0 && bitmask k ->
          let ins = match op with And -> "and" | Or -> "orr" | _ -> "eor" in
          [ f "%s %s, %s, #0x%x" ins (w d) (w a) k ]
      | Shl | Shr | Sar ->
          let ins = match op with Shl -> "lsl" | Shr -> "lsr" | _ -> "asr" in
          [ f "%s %s, %s, #%d" ins (w d) (w a) (k land 31) ]
      | (Slt | Sltu) when a <> 0 && k >= 0 && k < 4096 ->
          [ f "cmp %s, #%d" (w a) k;
            f "cset %s, %s" (w d) (if op = Slt then "lt" else "lo") ]
      | _ -> const "w16" k @ alu op (w d) (w a) "w16")
  | Some (Lui (d, k)) -> const (w d) (k lsl 16)
  | Some (Load (s, d, a, k)) -> mem "ldr" s d a k
  | Some (Store (s, d, a, k)) -> mem "str" s d a k
  | Some (Branch (c, d, a, off)) ->
      let t = inside (pc + 4 + (4 * off)) in
      (* far: around a branch, whose range is 128 MB, where b.cond's
       * and cbz's is 1 MB (a guest word is at most 11 instructions) *)
      let near = abs off < 16000 in
      let test c =
        match c, d, a with
        | (Eq | Ne), x, 0 | (Eq | Ne), 0, x ->
            fun l -> [ f "%s %s, %s" (if c = Eq then "cbz" else "cbnz") (w x) l ]
        | _ -> fun l -> [ f "cmp %s, %s" (w d) (w a); f "b.%s %s" (cond c) l ]
      in
      if d = 0 && a = 0 then (match c with Eq | Ge | Geu -> [ f "b %s" t ] | _ -> [])
      else if near then test c t
      else test (inverse c) "1f" @ [ f "b %s" t; "1:" ]
  | Some (Jal (d, off)) ->
      let t = inside (pc + 4 + (4 * off)) in
      (* bl, so that the host's return stack predicts the jalr back *)
      if d = 0 then [ f "b %s" t ] else const (w d) (pc + 4) @ [ f "bl %s" t ]
  | Some (Jalr (d, a, k)) ->
      (* the target's translation from the table, by its word's number *)
      let target = if a <> 0 && k = 0 then w a else "w16" in
      (if target = "w16" then add_imm "w16" a k else [])
      @ [ f "lsr w17, %s, #2" target ]
      @ (if d = 0 then [] else const (w d) (pc + 4))
      @ [ "cmp w17, w26"; "b.hs tm_jump"; "ldr x17, [x27, w17, uxtw #3]" ]
      @ [ if d <> 0 then "blr x17" else if a = lr then "ret x17" else "br x17" ]
  | Some (Sys 0) -> [ "b tm_exit" ]
  | Some (Sys 1) -> [ "bl tm_write" ]
  | Some (Sys 2) -> [ "bl tm_read" ]
  | Some (Sys _) -> fail "sys"

(*****************************************************************************)
(* The program *)
(*****************************************************************************)

(* What every translation starts with: the memory, the image in it, the
 * arguments where start.s expects them (TinyCPU.put_args()), then word
 * 0; the three system calls; and the failures, which say the guest's
 * pc. The memory is 4 GB of addresses, the first [memsize] bytes of
 * them usable: a guest address is 32 bits, zero-extended, so it needs
 * no mask, and one past the memory faults where tiny-cpu wraps. Where
 * 4 GB cannot be had (mini-5i's processes have 32-bit addresses), the
 * memory alone. *)
let runtime = {|	.text
	.global _start
_start:
	ldr x19, [sp]
	add x20, sp, #8
	mov x0, #0
	mov x1, #0x100000000
	mov x2, #0
	mov x3, #0x4022
	mov x4, #-1
	mov x5, #0
	mov x8, #222
	svc #0
	cmn x0, #4095
	b.hi 5f
	mov x28, x0
	ldr x1, =MEMSIZE
	mov x2, #3
	mov x8, #226
	svc #0
	cbnz x0, tm_nomem
	b 6f
5:	mov x0, #0
	ldr x1, =MEMSIZE
	mov x2, #3
	mov x3, #0x22
	mov x4, #-1
	mov x5, #0
	mov x8, #222
	svc #0
	cmn x0, #4095
	b.hi tm_nomem
	mov x28, x0
6:	adrp x0, tm_image
	add x0, x0, :lo12:tm_image
	ldr x2, =IMAGE
	mov x3, x28
1:	ldr x4, [x0], #8
	str x4, [x3], #8
	subs x2, x2, #8
	b.gt 1b
	ldr x21, =MEMSIZE
	mov x22, #0
1:	cmp x22, x19
	b.ge 3f
	ldr x0, [x20, x22, lsl #3]
2:	ldrb w1, [x0], #1
	sub x21, x21, #1
	cbnz w1, 2b
	add x22, x22, #1
	b 1b
3:	add x23, x19, #3
	sub x23, x21, x23, lsl #2
	and x23, x23, #~7
	str w19, [x28, x23]
	add x24, x23, #8
	add x0, x23, #4
	str w24, [x28, x0]
	ldr x21, =MEMSIZE
	mov x22, #0
1:	cmp x22, x19
	b.ge 4f
	ldr x0, [x20, x22, lsl #3]
	mov x1, x0
2:	ldrb w2, [x1], #1
	cbnz w2, 2b
	sub x2, x1, x0
	sub x21, x21, x2
	add x3, x28, x21
3:	ldrb w4, [x0], #1
	strb w4, [x3], #1
	subs x2, x2, #1
	b.ne 3b
	add x0, x24, x22, lsl #2
	str w21, [x28, x0]
	add x22, x22, #1
	b 1b
4:	add x0, x24, x19, lsl #2
	str wzr, [x28, x0]
	adrp x27, tm_table
	add x27, x27, :lo12:tm_table
	ldr x26, =WORDS
	mov x1, #0
	mov x2, #0
	mov x3, #0
	mov x4, #0
	mov x5, #0
	mov x6, #0
	mov x7, #0
	mov x9, #0
	mov x10, #0
	mov x11, #0
	mov x12, #0
	mov x13, #0
	mov x14, #0
	mov w15, w23
	mov x18, #0
	b g0

tm_exit:
	and w0, w1, #0xff
	mov x8, #94
	svc #0

// r1 the stream (2 stderr, else stdout), r2 the bytes, r3 their number
tm_write:
	mov w16, w2
	cmp w1, #2
	cset w0, eq
	add w0, w0, #1
	add x1, x28, w2, uxtw
	mov w2, w3
	mov x8, #64
	svc #0
	mov w1, w3
	mov w2, w16
	ret

tm_read:
	mov w16, w2
	mov x0, #0
	add x1, x28, w2, uxtw
	mov w2, w3
	mov x8, #63
	svc #0
	cmp x0, #0
	csel x0, x0, xzr, ge
	mov w1, w0
	mov w2, w16
	ret

tm_illegal:
	adr x0, m_illegal
	b tm_fail
tm_sys:
	adr x0, m_sys
	b tm_fail
tm_outside:
	adr x0, m_outside
	b tm_fail
// a branch's target past the image: w16 is not set
// a jalr's target past the image: its address, not the jalr's pc
tm_jump:
	lsl w16, w17, #2
	adr x0, m_jump
	b tm_fail
tm_nomem:
	mov w16, #0
	adr x0, m_nomem
// the message at x0 (its length in its first byte), then w16 in hex
tm_fail:
	sub sp, sp, #16
	mov x3, sp
	mov x4, #8
1:	and w5, w16, #0xf
	cmp w5, #10
	add w6, w5, #'0'
	add w7, w5, #('a' - 10)
	csel w5, w6, w7, lo
	sub x4, x4, #1
	strb w5, [x3, x4]
	lsr w16, w16, #4
	cbnz x4, 1b
	mov w5, #10
	strb w5, [x3, #8]
	ldrb w2, [x0], #1
	mov x1, x0
	mov x0, #2
	mov x8, #64
	svc #0
	mov x0, #2
	mov x1, x3
	mov x2, #9
	mov x8, #64
	svc #0
	mov x0, #1
	mov x8, #94
	svc #0
m_illegal: .byte 32
	.ascii "tiny-arm64: illegal instruction "
m_sys:	.byte 31
	.ascii "tiny-arm64: unknown system call"
m_outside: .byte 34
	.ascii "tiny-arm64: a branch out of image "
m_jump:	.byte 31
	.ascii "tiny-arm64: a jump out of image "
m_nomem: .byte 22
	.ascii "tiny-arm64: no memory "
	.balign 4
	.ltorg
|}

let program (memsize : int) (image : string) : string =
  let b = Buffer.create (1 lsl 20) in
  let line s = Buffer.add_string b s; Buffer.add_char b '\n' in
  (* the image in words, padded to a multiple of 8 bytes for the copy *)
  let n = (String.length image + 3) / 4 in
  let pad = (((n + 1) / 2) * 8) - String.length image in
  let image = image ^ String.make pad '\000' in
  let word k = Int32.to_int (String.get_int32_le image (4 * k)) land 0xffffffff in
  if String.length image + 4096 > memsize then
    CPU.error "the image does not fit in the memory";
  line (Printf.sprintf "\t.set MEMSIZE, %d\n\t.set IMAGE, %d\n\t.set WORDS, %d"
          memsize (String.length image) n);
  Buffer.add_string b runtime;
  let inside t =
    let t = t land (memsize - 1) in
    if t < 4 * n then Printf.sprintf "g%d" (t / 4) else "tm_outside"
  in
  for k = 0 to n - 1 do
    line (Printf.sprintf "g%d:" k);
    List.iter (fun s -> line ("\t" ^ s))
      (translate inside (4 * k) (decode (word k)))
  done;
  line "\t.data\n\t.balign 8\ntm_image:";
  for k = 0 to (String.length image / 4) - 1 do
    line (Printf.sprintf "\t.word 0x%x" (word k))
  done;
  line "tm_table:";
  for k = 0 to n - 1 do line (Printf.sprintf "\t.quad g%d" k) done;
  Buffer.contents b

(*****************************************************************************)
(* Entry point *)
(*****************************************************************************)

let main (caps : < Cap.stdout; Cap.stderr; Cap.open_in; Cap.open_out; .. >)
    (argv : string array) : Exit.t =
  let rec run mb = function
    | ("-h" | "--help") :: _ -> TinyLibSystem.print caps help; Exit.OK
    | "-m" :: s :: rest -> (
        match int_of_string_opt s with
        | Some n when n >= 1 && n <= 1024 -> run n rest
        | _ -> raise Usage)
    | [ image; out ] ->
        let text = TinyLibSystem.read_file caps (Fpath.v image) in
        TinyLibSystem.write_file caps (Fpath.v out) (program (mb lsl 20) text);
        Exit.OK
    | _ -> raise Usage
  in
  try run 1 (List.tl (Array.to_list argv)) with
  | Usage -> TinyLibSystem.eprint caps (usage ^ "   (-h: how)\n"); Exit.Code 2
  | TinyLibMachine.Error e | Failure e -> Exit.Err e

let () = TinyLibSystem.main "tiny-arm64" main
