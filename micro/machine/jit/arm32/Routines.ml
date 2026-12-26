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
let cmp (r : routine) (n : int) (o : op2) : unit = dp r.g Cmp 0 n o

(* the stack's word i in R(d) *)
let arg (r : routine) (d : int) (i : int) : unit =
  load r d T.sp_r (4 * i);
  T.word r.g d

(* the instruction done: on at the next one *)
let next (r : routine) : unit =
  add r T.ran_r 1;
  load r 0 T.area_r T.next_at;
  if not r.single then begin
    let none = label r.g in
    cmp r T.ran_r (Imm 0); branch r GE none;
    cmp r 0 (Shift_imm (T.limit_r, Lsl, 2)); branch r HS none;
    emit r.g (Load_index (Word, 1, T.table_r, 0));
    cmp r 1 (Imm 1); branch r LS none;
    emit r.g (Jump 1);
    place r none
  end;
  load r 1 T.area_r T.exit_at;
  emit r.g (Jump 1)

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
  next r

let routine (single : bool) (op : Opcode.t) : Opcode.t * ins list =
  let g = { code = []; labels = 1 } in
  let r = { g; out = 0; single } in
  (* (the way out writes R0 there again) *)
  emit g (Store (Word, 0, T.area_r, T.pc_at));
  emit g (Store (Word, 3, T.area_r, T.next_at));
  divide r op;
  place r r.out;
  load r 0 T.area_r T.pc_at;
  load r 1 T.area_r T.exit_at;
  emit g (Jump 1);
  (op, List.rev g.code)

let make (single : bool) : (Opcode.t * ins list) list =
  List.map (fun (op, _) -> routine single op) T.routines
