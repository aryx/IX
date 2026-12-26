(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Routines.mli *)

open Arm32_code

module T = Translate

(* R0 to R3, R10, R12 and R14 are a routine's own; R1 is always free
 * between two pieces of code below, and R2 holds the operand x. *)

type routine = {
  g : gen;
  out : int;  (* the label of the way out, nothing changed *)
  single : bool;
}

let load (r : routine) (d : int) (n : int) (at : int) : unit =
  emit r.g (Load (Word, d, n, at))
let branch (r : routine) (c : cond) (l : int) : unit =
  emit r.g (Branch (c, l))
let place (r : routine) (l : int) : unit = emit r.g (Label l)
let add (r : routine) (d : int) (k : int) : unit = dp r.g Add d d (Imm k)
let sub (r : routine) (d : int) (k : int) : unit = dp r.g Sub d d (Imm k)
let cmp (r : routine) (n : int) (o : op2) : unit = dp r.g Cmp 0 n o

(* the stack's word i in R(d) *)
let arg (r : routine) (d : int) (i : int) : unit =
  load r d T.sp_r (4 * i);
  T.word r.g d

(* out if the R(n) bytes at R(a) are not all in the memory; it uses R1
 * and R3 *)
let inside (r : routine) (a : int) (n : int) : unit =
  load r 3 T.area_r T.size_at;
  dp r.g Mov 3 0 (Shift_imm (3, Lsl, 2));
  cmp r n (Reg 3); branch r HI r.out;
  cmp r a (Reg 3); branch r HI r.out;
  dp r.g Add 1 a (Reg n);
  cmp r 1 (Reg 3); branch r HI r.out

(* out if one of the R(n) bytes at R(a) is a block's; it uses R0, R1 and
 * R3 *)
let no_block (r : routine) (a : int) (n : int) : unit =
  let loop = label r.g and last = label r.g in
  dp r.g Add 3 a (Reg n);
  dp r.g Bic 0 a (Imm 3);
  place r loop;
  cmp r 0 (Reg 3); branch r HS last;
  emit r.g (Load_index (Word, 1, T.table_r, 0));
  cmp r 1 (Imm 0); branch r NE r.out;
  add r 0 4;
  branch r AL loop;
  place r last

(* the instruction done: n words popped, then on at the next one *)
let next (r : routine) (n : int) : unit =
  if n > 0 then add r T.sp_r (4 * n);
  add r T.ran_r 1;
  load r 0 T.area_r T.next_at;
  if not r.single then begin
    let none = label r.g in
    cmp r 0 (Shift_imm (T.limit_r, Lsl, 2)); branch r HS none;
    emit r.g (Load_index (Word, 1, T.table_r, 0));
    cmp r 1 (Imm 1); branch r LS none;
    emit r.g (Jump 1);
    place r none
  end;
  load r 1 T.area_r T.exit_at;
  emit r.g (Jump 1)

(* A loop on R(n), the bytes left: body k for k = 4 while there are 4,
 * if the addresses in rs are all a word's, then for k = 1. *)
let by_words (r : routine) (rs : int list) (n : int) (body : int -> unit) :
    unit =
  let words = label r.g and bytes = label r.g and last = label r.g in
  List.iter (fun a ->
    dp r.g And 1 a (Imm 3);
    cmp r 1 (Imm 0); branch r NE bytes) rs;
  place r words;
  cmp r n (Imm 4); branch r LO bytes;
  body 4;
  sub r n 4;
  branch r AL words;
  place r bytes;
  cmp r n (Imm 0); branch r EQ last;
  body 1;
  sub r n 1;
  branch r AL bytes;
  place r last

let size (k : int) : size = if k = 4 then Word else Byte

(* CMP: a, b and n under the top; the answer at a's place *)
let compare_ (r : routine) : unit =
  arg r 10 2; arg r 12 1; arg r 14 0;
  dp r.g Add 10 10 (Reg 2);
  dp r.g Add 12 12 (Reg 2);
  inside r 10 14;
  inside r 12 14;
  dp r.g Add 10 10 (Reg T.mem_r);
  dp r.g Add 12 12 (Reg T.mem_r);
  let differ = label r.g and bytes = label r.g and last = label r.g in
  by_words r [ 10; 12 ] 14 (fun k ->
    emit r.g (Load (size k, 0, 10, 0));
    emit r.g (Load (size k, 1, 12, 0));
    cmp r 0 (Reg 1);
    branch r NE (if k = 4 then differ else bytes);
    add r 10 k;
    add r 12 k);
  dp r.g Mov 0 0 (Imm 0);
  branch r AL last;
  (* a word differs: its first byte that does *)
  place r differ;
  emit r.g (Load (Byte, 0, 10, 0));
  emit r.g (Load (Byte, 1, 12, 0));
  add r 10 1;
  add r 12 1;
  cmp r 0 (Reg 1); branch r EQ differ;
  place r bytes;
  emit r.g (Dp (LO, Mvn, 0, 0, Imm 0));
  emit r.g (Dp (HI, Mov, 0, 0, Imm 1));
  place r last;
  emit r.g (Store (Word, 0, T.sp_r, 8));
  next r 2

(* FILL: b, i, n and the byte *)
let fill (r : routine) : unit =
  arg r 10 3; arg r 0 2; arg r 14 1;
  dp r.g Add 10 10 (Reg 0);
  dp r.g Add 10 10 (Reg 2);
  inside r 10 14;
  no_block r 10 14;
  arg r 0 0;
  dp r.g And 0 0 (Imm 255);
  dp r.g Orr 0 0 (Shift_imm (0, Lsl, 8));
  dp r.g Orr 0 0 (Shift_imm (0, Lsl, 16));
  dp r.g Add 10 10 (Reg T.mem_r);
  by_words r [ 10 ] 14 (fun k ->
    emit r.g (Store (size k, 0, 10, 0));
    add r 10 k);
  next r 4

(* BLIT: from, to and n; from the end when the bytes overlap and to is
 * above from *)
let blit (r : routine) : unit =
  arg r 10 2; arg r 12 1; arg r 14 0;
  inside r 10 14;
  inside r 12 14;
  no_block r 12 14;
  let back = label r.g and last = label r.g in
  (* (to - from, unsigned: large when to is below) *)
  dp r.g Sub 3 12 (Reg 10);
  dp r.g Add 10 10 (Reg T.mem_r);
  dp r.g Add 12 12 (Reg T.mem_r);
  cmp r 3 (Reg 14); branch r LO back;
  by_words r [ 10; 12 ] 14 (fun k ->
    emit r.g (Load (size k, 0, 10, 0));
    emit r.g (Store (size k, 0, 12, 0));
    add r 10 k;
    add r 12 k);
  branch r AL last;
  place r back;
  cmp r 14 (Imm 0); branch r EQ last;
  sub r 14 1;
  emit r.g (Load_index (Byte, 0, 10, 14));
  emit r.g (Store_index (Byte, 0, 12, 14));
  branch r AL back;
  place r last;
  next r 3

(* DIV and MOD: a, and b, which is x unless x is 0. The quotient (R3) and
 * the remainder (R0) of their absolute values, a bit at a time as by
 * hand: the divisor shifted up to a's size (R12, its bit R14), then
 * taken away where it can be. The quotient is negative when one of the
 * two is, the remainder when a is, as OCaml's. *)
let divide (r : routine) (op : Opcode.t) : unit =
  let given = label r.g and up = label r.g and down = label r.g in
  (* R(d) negated when R(o) is below 0 *)
  let negated (d : int) (o : int) : unit =
    cmp r o (Imm 0);
    emit r.g (Dp (LT, Rsb, d, d, Imm 0)) in
  cmp r 2 (Imm 0); branch r NE given;
  arg r 2 0;
  cmp r 2 (Imm 0); branch r EQ r.out;
  dp r.g Add T.sp_r T.sp_r (Imm 4);
  place r given;
  arg r 10 0;
  dp r.g Mov 0 0 (Reg 10);
  negated 0 10;
  dp r.g Mov 12 0 (Reg 2);
  negated 12 2;
  dp r.g Mov 14 0 (Imm 1);
  dp r.g Mov 3 0 (Imm 0);
  place r up;
  cmp r 12 (Shift_imm (0, Lsr, 1)); branch r HI down;
  dp r.g Mov 12 0 (Shift_imm (12, Lsl, 1));
  dp r.g Mov 14 0 (Shift_imm (14, Lsl, 1));
  branch r AL up;
  place r down;
  cmp r 0 (Reg 12);
  emit r.g (Dp (HS, Sub, 0, 0, Reg 12));
  emit r.g (Dp (HS, Orr, 3, 3, Reg 14));
  dp r.g Mov 12 0 (Shift_imm (12, Lsr, 1));
  dp r.g Mov 14 0 (Shift_imm (14, Lsr, 1));
  cmp r 14 (Imm 0); branch r NE down;
  if op = Opcode.Mod then negated 0 10
  else begin
    dp r.g Eor 10 10 (Reg 2);
    dp r.g Mov 0 0 (Reg 3);
    negated 0 10;
    T.word r.g 0
  end;
  emit r.g (Store (Word, 0, T.sp_r, 0));
  next r 0

let routine (single : bool) (op : Opcode.t) : Opcode.t * ins list =
  let g = { code = []; labels = 1 } in
  let r = { g; out = 0; single } in
  (* (the way out writes R0 there again) *)
  emit g (Store (Word, 0, T.area_r, T.pc_at));
  emit g (Store (Word, 3, T.area_r, T.next_at));
  (match op with
   | Opcode.Cmp -> compare_ r
   | Opcode.Fill -> fill r
   | Opcode.Blit -> blit r
   | _ -> divide r op);
  place r r.out;
  load r 0 T.area_r T.pc_at;
  load r 1 T.area_r T.exit_at;
  emit g (Jump 1);
  (op, List.rev g.code)

let make (single : bool) : (Opcode.t * ins list) list =
  List.map (fun (op, _) -> routine single op) T.routines
