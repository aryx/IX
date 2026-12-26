(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Translate.mli *)

(* (arm's instructions, on nearly every line) *)
open Arm32_code

module Word = Machine.Word

(* a block's instructions at most *)
let longest = 64

(* -jit-check: each block goes back to the interpreter's side *)
let single = ref false

(*****************************************************************************)
(* The registers and the area *)
(*****************************************************************************)

(* The code's registers: R0 and R1 an instruction's work, R4 the
 * instructions run, R5 fp, R6 the stack's limit in words, R7 the table,
 * R8 the memory, R9 the area, R11 sp as it was at the block's start;
 * the others hold the stack's words. fp and sp are the processor's
 * addresses there, the machine's plus R8, and sp a multiple of 4. R13
 * stays mini-ml's stack (a signal's handler writes below it); mini-ml's
 * R10, R12 and R14 are saved at the entry. *)
let holders = [ 2; 3; 10; 12; 14 ]
let ran_r = 4 and fp_r = 5 and limit_r = 6
let table_r = 7 and mem_r = 8 and area_r = 9 and sp_r = 11

(* The area's words, by their offsets: pc, sp, fp and the count, in and
 * out; the memory's size in words, the stack's limit in words; the
 * stack's two ends as the processor's addresses, which the entry sets;
 * the exit's address; mini-ml's registers *)
let pc_at = 0
let sp_at = 4
let fp_at = 8
let ran_at = 12
let size_at = 16
let limit_words_at = 20
let bottom_at = 24
let end_at = 28
let exit_at = 32
let r10_at = 36
let r12_at = 40
let r14_at = 44
let next_at = 48

(* the instructions that a routine runs (Routines), each with the word of
 * the area that has its address *)
let routines : (Opcode.t * int) list =
  [ (Opcode.Cmp, 64); (Opcode.Fill, 68); (Opcode.Blit, 72);
    (Opcode.Div, 76); (Opcode.Mod, 80) ]
let area_size = 96

(*****************************************************************************)
(* What a block knows as it is translated *)
(*****************************************************************************)

(* a stack's word whose value is known: a constant, or in a register *)
type value = Const of int | Held of int

(* The word at an offset from sp's at the block's start, and whether it
 * is still to be written in memory. *)
type slot = { at : int; value : value; unwritten : bool }

(* fp: the block's caller's, still in R5; the address at this offset; or
 * a value, a LEAVE's, whose distance from sp is not known *)
type frame = Entry | At of int | Loaded of int

type state = {
  pc : int;
  ran : int;
  sp : int;  (* an offset, as a slot's *)
  fp : frame;
  slots : slot list;
}

(* Where a block goes on: at an address known, or at R0's; or out to the
 * interpreter, which runs the instruction there. *)
type target = To of int | To_r0 | Out of int

type block = {
  g : gen;
  mem : Word.mem;
  limit : int;
  distance : int;  (* fp - sp at the block's start *)
  mutable uses_distance : bool;
  mutable low : int;  (* the offsets of the stack's words it uses *)
  mutable high : int;
  mutable now : state;
  (* the code out of the block's line, written after it: each one's
   * label, and what writes it *)
  mutable later : (int * (unit -> unit)) list;
  miss : int;  (* the label of the way out, R0 the pc *)
}

(* the instruction there is not translated: the block ends before it *)
exception Stop

(*****************************************************************************)
(* Small pieces of code *)
(*****************************************************************************)

(* R(d) = R(n) + k, by R1 when arm has no immediate for k *)
let add_imm (g : gen) (d : int) (n : int) (k : int) : unit =
  if k = 0 then (if d <> n then dp g Mov d 0 (Reg n))
  else if k > 0 && rotated k >= 0 then dp g Add d n (Imm k)
  else if k < 0 && rotated (-k) >= 0 then dp g Sub d n (Imm (-k))
  else begin const g 1 k; dp g Add d n (Reg 1) end

(* R(r) kept to 31 bits, signed: Word.word *)
let word (g : gen) (r : int) : unit =
  dp g Mov r 0 (Shift_imm (r, Lsl, 1));
  dp g Mov r 0 (Shift_imm (r, Asr, 1))

let branch (g : gen) (c : cond) (l : int) : unit = emit g (Branch (c, l))

(* [aside b f]: a label, whose code f writes out of the block's line *)
let aside (b : block) (f : unit -> unit) : int =
  let l = label b.g in
  b.later <- (l, f) :: b.later;
  l

(*****************************************************************************)
(* The stack's words *)
(*****************************************************************************)

(* the block uses the stack's word at this offset *)
let uses (b : block) (at : int) : unit =
  b.low <- min b.low at;
  b.high <- max b.high (at + 4)

let find (s : state) (at : int) : value option =
  match List.find_opt (fun slot -> slot.at = at) s.slots with
  | Some slot -> Some slot.value
  | None -> None

let set (b : block) (slot : slot) : unit =
  let others = List.filter (fun s -> s.at <> slot.at) b.now.slots in
  b.now <- { b.now with slots = slot :: others }

(* sp at this offset: what is below is no more *)
let set_sp (b : block) (sp : int) : unit =
  b.now <- { b.now with sp;
             slots = List.filter (fun s -> s.at >= sp) b.now.slots }

let holds (r : int) (slot : slot) : bool = slot.value = Held r

(* A register that holds no word, none of those kept: when all do, the
 * deepest word's, written first. A way out of the instruction must be
 * taken before: it writes the words of the instruction's start. *)
let rec fresh (b : block) (kept : int list) : int =
  let free (r : int) : bool =
    not (List.mem r kept) && b.now.fp <> Loaded r
    && not (List.exists (holds r) b.now.slots) in
  match List.find_opt free holders with
  | Some r -> r
  | None ->
      let held = List.filter (fun s ->
        match s.value with
        | Held r -> List.mem r holders && not (List.mem r kept)
        | Const _ -> false) b.now.slots in
      let deepest = List.fold_left (fun (d : slot) (s : slot) ->
        if s.at > d.at then s else d) (List.hd held) held in
      (match deepest.value with
       | Held r when deepest.unwritten ->
           emit b.g (Store (Word, r, sp_r, deepest.at))
       | _ -> ());
      b.now <- { b.now with
        slots = List.filter (fun s -> s.at <> deepest.at) b.now.slots };
      fresh b kept

(* What an instruction takes: a value known, or the word in memory at an
 * offset *)
type operand = Known of value | Memory of int

let at_offset (b : block) (at : int) : operand =
  match find b.now at with Some v -> Known v | None -> Memory at

let pop (b : block) : operand =
  let at = b.now.sp in
  uses b at;
  let o = at_offset b at in
  set_sp b (at + 4);
  o

let push (b : block) (v : value) : unit =
  let at = b.now.sp - 4 in
  uses b at;
  b.now <- { b.now with sp = at };
  set b { at; value = v; unwritten = true }

let load_slot (g : gen) (r : int) (at : int) : unit =
  emit g (Load (Word, r, sp_r, at));
  word g r

(* the operand's register, or r with the operand in it *)
let in_register (b : block) (o : operand) (r : int) : int =
  match o with
  | Known (Held h) -> h
  | Known (Const c) -> const b.g r c; r
  | Memory at -> load_slot b.g r at; r

(* the operand in r *)
let into (b : block) (o : operand) (r : int) : unit =
  let h = in_register b o r in
  if h <> r then dp b.g Mov r 0 (Reg h)

(* the operand as arm's second one *)
let second (b : block) (o : operand) (r : int) : op2 =
  match o with
  | Known (Const c) when c >= 0 && rotated c >= 0 -> Imm c
  | _ -> Reg (in_register b o r)

(* the operand as a value a slot can have *)
let as_value (b : block) (o : operand) : value =
  match o with
  | Known v -> v
  | Memory at -> let r = fresh b [] in load_slot b.g r at; Held r

(*****************************************************************************)
(* The ways on and out *)
(*****************************************************************************)

(* The state s made the machine's: the words to be written, fp, sp and
 * the count (by R1; R0 is the target's). *)
let settle (g : gen) (s : state) : unit =
  List.iter (fun slot ->
    if slot.unwritten then
      match slot.value with
      | Held r -> emit g (Store (Word, r, sp_r, slot.at))
      | Const c -> const g 1 c; emit g (Store (Word, 1, sp_r, slot.at)))
    s.slots;
  (match s.fp with
   | Entry -> ()
   | At o -> add_imm g fp_r sp_r o
   | Loaded r -> dp g Add fp_r r (Reg mem_r));
  add_imm g sp_r sp_r s.sp;
  if s.ran > 0 then dp g Add ran_r ran_r (Imm s.ran)

(* whether pc can be a block's: a word below the stack *)
let plain (limit : int) (a : int) : bool = a >= 0 && a < limit && a land 3 = 0

(* to the block at the target, if there is one *)
let go (b : block) (t : target) : unit =
  let g = b.g in
  (match t with
   | To x | Out x -> const g 0 x
   | To_r0 ->
       dp g Cmp 0 limit_r (Shift_imm (0, Ror, 2));
       branch g LS b.miss);
  match t with
  | Out _ -> branch g AL b.miss
  | To x when !single || not (plain b.limit x) -> branch g AL b.miss
  | To_r0 when !single -> branch g AL b.miss
  | _ ->
      emit g (Load_index (Word, 1, table_r, 0));
      dp g Cmp 0 1 (Imm 1);
      branch g LS b.miss;
      emit g (Jump 1)

(* the label of the way out before the instruction started in s *)
let leave (b : block) (s : state) : int =
  aside b (fun () -> settle b.g s; go b (Out s.pc))

(*****************************************************************************)
(* An address given by a value *)
(*****************************************************************************)

(* R0 = base + index scaled + x, or base + x *)
let address (b : block) (base : operand) (index : operand option)
    (scale : int) (x : int) : unit =
  let g = b.g in
  match (base, index) with
  | Known (Const c), None -> const g 0 (c + x)
  | _, None -> add_imm g 0 (in_register b base 0) x
  | _, Some (Known (Const i)) ->
      add_imm g 0 (in_register b base 0) ((i lsl scale) + x)
  | _, Some i ->
      let rb = in_register b base 0 in
      let ri = in_register b i 1 in
      dp g Add 0 rb (if scale = 0 then Reg ri else Shift_imm (ri, Lsl, scale));
      add_imm g 0 0 x

(* R0 checked, a word's or a byte's address, s the state before the
 * instruction. Below the stack it is no slot's. One in the stack goes
 * aside: out if it is not in the memory, or among the slots known, whose
 * words may be still to be written; a word's address not a multiple of
 * 4 leaves too, its low bits rotated into the high ones. *)
let check (b : block) (s : state) (size : size) : unit =
  let g = b.g in
  let words = match size with
    | Word -> Shift_imm (0, Ror, 2)
    | Byte -> Shift_imm (0, Lsr, 2) in
  let out = leave b s in
  let back = label g in
  let lowest = List.fold_left (fun m slot -> min m slot.at) max_int s.slots
  and highest = List.fold_left (fun m slot -> max m slot.at) min_int s.slots in
  let stack = aside b (fun () ->
    emit g (Load (Word, 1, area_r, size_at));
    dp g Cmp 0 1 words;
    branch g LS out;
    if s.slots = [] then branch g AL back
    else begin
      let n = highest + 4 - lowest in
      if rotated n < 0 || rotated (abs lowest) < 0 then branch g AL out
      else begin
        dp g Add 1 0 (Reg mem_r);
        dp g Sub 1 1 (Reg sp_r);
        add_imm g 1 1 (- lowest);
        dp g Cmp 0 1 (Imm n);
        branch g LO out;
        branch g AL back
      end
    end) in
  dp g Cmp 0 limit_r words;
  branch g LS stack;
  emit g (Label back)

(* the same for a write: below the stack, out too if a block has the
 * word (Word.table) *)
let check_write (b : block) (s : state) (size : size) : unit =
  let g = b.g in
  let out = leave b s in
  check b s size;
  let at = if size = Byte then 1 else 0 in
  if size = Byte then dp g Bic 1 0 (Imm 3);
  emit g (Load_index (Word, 1, table_r, at));
  dp g Cmp 0 1 (Imm 0);
  branch g NE out

(*****************************************************************************)
(* An instruction *)
(*****************************************************************************)

(* An instruction: its address, opcode, operand, and the words it takes
 * (2 after an EXT), decoded as Machine.step does; a jump's operand is
 * made the address it goes to. *)
type instr = { from : int; op : Opcode.t; x : int; words : int }

let ops : Opcode.t array = Array.of_list (List.map fst Opcode.all)

let decode (mem : Word.mem) (limit : int) (pc : int) : instr option =
  if pc + 8 > limit then None
  else
    let w = Word.load mem pc in
    let w, x, words =
      if w land 0xff <> Machine.ext then (w, w asr 8, 1)
      else
        let w2 = Word.load mem (pc + 4) in
        (w2, Word.word (((w asr 8) lsl 23) lor ((w2 asr 8) land 0x7fffff)), 2)
    in
    let c = w land 0xff in
    if c >= Array.length ops then None
    else
      let op = ops.(c) in
      let x = if Opcode.relative op then pc + (4 * x) else x in
      Some { from = pc; op; x; words }

(* The comparison's condition, None for another opcode; and the
 * condition of its contrary. *)
let condition (op : Opcode.t) : cond option =
  match op with
  | Opcode.Eq -> Some EQ | Opcode.Ne -> Some NE | Opcode.Lt -> Some LT
  | Opcode.Le -> Some LE | Opcode.Gt -> Some GT | Opcode.Ge -> Some GE
  | _ -> None

let contrary (c : cond) : cond =
  match c with
  | EQ -> NE | NE -> EQ | LT -> GE | GE -> LT | LE -> GT | GT -> LE
  | HS -> LO | LO -> HS | HI -> LS | LS -> HI | AL -> AL

(* fp's offset from sp at the block's start *)
let frame_at (b : block) : int =
  match b.now.fp with
  | Entry -> b.uses_distance <- true; b.distance
  | At o -> o
  | Loaded _ -> raise Stop

(* the local x's offset: a word of the stack, near enough for a load's
 * offset *)
let local_at (b : block) (x : int) (sp : int) : int =
  let at = frame_at b - (4 * (x + 1)) in
  if at < sp || at > 4000 || at land 3 <> 0 then raise Stop;
  at

(* a register with the machine's address of the stack's word there *)
let stack_address (b : block) (at : int) : int =
  let r = fresh b [] in
  dp b.g Sub r sp_r (Reg mem_r);
  add_imm b.g r r at;
  r

(* fp as a value *)
let frame_value (b : block) : value =
  match b.now.fp with
  | Loaded r -> Held r
  | Entry -> let r = fresh b [] in dp b.g Sub r fp_r (Reg mem_r); Held r
  | At o -> Held (stack_address b o)

(* fp is the operand's from now on *)
let loaded_frame (b : block) (o : operand) : unit =
  let r = match as_value b o with
    | Held r -> r
    | Const c -> let r = fresh b [] in const b.g r c; r in
  b.now <- { b.now with fp = Loaded r }

(* the operands of an arithmetic instruction or a comparison: the one
 * under the top, then the top or x *)
let operands (b : block) (x : int) : operand * operand =
  let top = if x <> 0 then Known (Const x) else pop b in
  let under = pop b in
  (under, top)

let compare_words (b : block) (x : int) : unit =
  let under, top = operands b x in
  let r = in_register b under 0 in
  dp b.g Cmp 0 r (second b top 1)

let binary (b : block) (s : state) (op : Opcode.t) (x : int) : unit =
  let g = b.g in
  let under, top = operands b x in
  let ra = in_register b under 0 in
  let result (f : int -> unit) : unit =
    let d = fresh b [] in f d; push b (Held d) in
  (* a shift by a register: out if it is 31 or more, or negative *)
  let shifts (o : operand) : int =
    let rb = in_register b o 1 in
    dp g Cmp 0 rb (Imm 31);
    branch g HS (leave b s);
    rb in
  match (op, top) with
  | Opcode.Add, Known (Const c) ->
      result (fun d -> add_imm g d ra c; word g d)
  | Opcode.Sub, Known (Const c) ->
      result (fun d -> add_imm g d ra (- c); word g d)
  | (Opcode.Add | Opcode.Sub | Opcode.And | Opcode.Or | Opcode.Xor), _ ->
      let o = second b top 1 in
      result (fun d ->
        match op with
        | Opcode.Add -> dp g Add d ra o; word g d
        | Opcode.Sub -> dp g Sub d ra o; word g d
        | Opcode.And -> dp g And d ra o
        | Opcode.Or -> dp g Orr d ra o
        | _ -> dp g Eor d ra o)
  | Opcode.Mul, _ ->
      let rb = in_register b top 1 in
      let d = fresh b [ ra ] in
      emit g (Mul (d, ra, rb));
      word g d;
      push b (Held d)
  (* (a constant's: arm's shifts by 0 are by 32) *)
  | (Opcode.Lsl | Opcode.Lsr | Opcode.Asr), Known (Const c)
    when c < 1 || c > 30 -> raise Stop
  | Opcode.Lsl, Known (Const c) ->
      result (fun d ->
        dp g Mov d 0 (Shift_imm (ra, Lsl, c + 1));
        dp g Mov d 0 (Shift_imm (d, Asr, 1)))
  | Opcode.Lsr, Known (Const c) ->
      result (fun d ->
        dp g Mov d 0 (Shift_imm (ra, Lsl, 1));
        dp g Mov d 0 (Shift_imm (d, Lsr, c + 1)))
  | Opcode.Asr, Known (Const c) ->
      result (fun d -> dp g Mov d 0 (Shift_imm (ra, Asr, c)))
  | Opcode.Lsl, _ ->
      let rb = shifts top in
      result (fun d -> dp g Mov d 0 (Shift_reg (ra, Lsl, rb)); word g d)
  | Opcode.Lsr, _ ->
      let rb = shifts top in
      result (fun d ->
        dp g Mov 0 0 (Shift_imm (ra, Lsl, 1));
        dp g Mov 0 0 (Shift_imm (0, Lsr, 1));
        dp g Mov d 0 (Shift_reg (0, Lsr, rb));
        word g d)
  | _ ->
      let rb = shifts top in
      result (fun d -> dp g Mov d 0 (Shift_reg (ra, Asr, rb)))

(* Whether the instruction is translated. *)
let translated (i : instr) : bool =
  match i.op with
  | Opcode.Ext -> false
  | Opcode.Setglobal -> i.x <> Opcode.mailbox
  | Opcode.Pop | Opcode.Ret -> i.x >= 0 && i.x < 500
  | _ -> true

(* how a block goes on after an instruction: at the next one, at the one
 * after it (a comparison takes the jump that follows it), or not *)
type after = Next | After_next | Ended

(* the jump to x aside, when the flags say c *)
let jump_if (b : block) (c : cond) (x : int) : unit =
  let s = b.now in
  branch b.g c (aside b (fun () -> settle b.g s; go b (To x)))

(* the block's end: its state made the machine's, then on at R0 *)
let on_at (b : block) (target : operand) : after =
  into b target 0;
  settle b.g b.now;
  go b To_r0;
  Ended

let ran (b : block) (n : int) : unit =
  b.now <- { b.now with ran = b.now.ran + n }

(* [instruction b i next]: i's code, next the instruction after it. It
 * may raise Stop, as long as it wrote only R0 and R1: the block then
 * ends before i. *)
let instruction (b : block) (i : instr) (next : instr option) : after =
  let g = b.g and s = b.now in
  let after = i.from + (4 * i.words) in
  let x = i.x in
  b.now <- { s with ran = s.ran + 1 };
  let loaded (size : size) : after =
    check b s size;
    let d = fresh b [] in
    emit g (Load_index (size, d, mem_r, 0));
    if size = Word then word g d;
    push b (Held d);
    Next in
  let stored (size : size) (v : operand) : after =
    check_write b s size;
    emit g (Store_index (size, in_register b v 1, mem_r, 0));
    Next in
  match i.op with
  | Opcode.Const -> push b (Const x); Next
  | Opcode.Local ->
      let at = local_at b x s.sp in
      uses b at;
      (match find s at with
       | Some v -> push b v
       | None ->
           let d = fresh b [] in
           load_slot g d at;
           set b { at; value = Held d; unwritten = false };
           push b (Held d));
      Next
  | Opcode.Setlocal ->
      let at = local_at b x (s.sp + 4) in
      let v = as_value b (pop b) in
      uses b at;
      set b { at; value = v; unwritten = true };
      Next
  | Opcode.Global ->
      if not (plain b.limit x) then raise Stop;
      let d = fresh b [] in
      const g 0 x;
      emit g (Load_index (Word, d, mem_r, 0));
      word g d;
      push b (Held d);
      Next
  | Opcode.Setglobal ->
      let v = pop b in
      const g 0 x;
      stored Word v
  | Opcode.Pop -> set_sp b (s.sp + (4 * x)); Next
  | Opcode.Dup ->
      uses b s.sp;
      let v = as_value b (at_offset b s.sp) in
      set b { at = s.sp; value = v;
              unwritten = List.exists (fun slot -> slot.at = s.sp
                                                   && slot.unwritten) s.slots };
      push b v;
      Next
  | Opcode.Load ->
      let base = pop b in
      address b base None 0 x;
      loaded Word
  | Opcode.Store ->
      let v = pop b in
      let base = pop b in
      address b base None 0 x;
      stored Word v
  | Opcode.Loadx ->
      let index = pop b in
      let base = pop b in
      address b base (Some index) 2 x;
      loaded Word
  | Opcode.Loadb ->
      let index = pop b in
      let base = pop b in
      address b base (Some index) 0 x;
      loaded Byte
  | Opcode.Storex ->
      let v = pop b in
      let index = pop b in
      let base = pop b in
      address b base (Some index) 2 x;
      stored Word v
  | Opcode.Storeb ->
      let v = pop b in
      let index = pop b in
      let base = pop b in
      address b base (Some index) 0 x;
      stored Byte v
  | Opcode.Eq | Opcode.Ne | Opcode.Lt | Opcode.Le | Opcode.Gt | Opcode.Ge ->
      let c = Option.get (condition i.op) in
      compare_words b x;
      (match next with
       | Some { op = (Opcode.Jumpz | Opcode.Jumpnz) as op; x; _ } ->
           ran b 1;
           jump_if b (if op = Opcode.Jumpnz then c else contrary c) x;
           After_next
       | _ ->
           let d = fresh b [] in
           dp g Mov d 0 (Imm 0);
           emit g (Dp (c, Mov, d, 0, Imm 1));
           push b (Held d);
           Next)
  | Opcode.Add | Opcode.Sub | Opcode.Mul | Opcode.And | Opcode.Or
  | Opcode.Xor | Opcode.Lsl | Opcode.Lsr | Opcode.Asr ->
      binary b s i.op x;
      Next
  | Opcode.Neg ->
      let r = in_register b (pop b) 0 in
      let d = fresh b [] in
      dp g Rsb d r (Imm 0);
      word g d;
      push b (Held d);
      Next
  | Opcode.Jumpz | Opcode.Jumpnz ->
      let r = in_register b (pop b) 0 in
      dp g Cmp 0 r (Imm 0);
      jump_if b (if i.op = Opcode.Jumpz then EQ else NE) x;
      Next
  | Opcode.Jump -> settle g b.now; go b (To x); Ended
  | Opcode.Jumpi -> on_at b (pop b)
  | Opcode.Call when x <> 0 ->
      push b (Const after);
      settle g b.now;
      go b (To x);
      Ended
  | Opcode.Call ->
      let f = pop b in
      push b (Const after);
      on_at b f
  | Opcode.Ret ->
      let back = pop b in
      set_sp b (b.now.sp + (4 * x));
      on_at b back
  | Opcode.Enter ->
      let v = frame_value b in
      push b v;
      b.now <- { b.now with fp = At b.now.sp };
      Next
  | Opcode.Leave ->
      let at = frame_at b in
      if at < s.sp || at > 4000 || at land 3 <> 0 then raise Stop;
      set_sp b at;
      loaded_frame b (pop b);
      Next
  | Opcode.Sp ->
      let d = stack_address b s.sp in
      push b (Held d);
      Next
  | Opcode.Fp -> let v = frame_value b in push b v; Next
  (* the stack changed: another block after it *)
  | Opcode.Setsp ->
      into b (pop b) 0;
      dp g And 1 0 (Imm 3);
      dp g Cmp 0 1 (Imm 0);
      branch g NE (leave b s);
      (* (settle's sp is replaced by R0) *)
      settle g b.now;
      dp g Add sp_r 0 (Reg mem_r);
      go b (To after);
      Ended
  | Opcode.Setfp ->
      loaded_frame b (pop b); Next
  (* to its routine, the state before it the machine's, for when the
   * routine leaves *)
  | Opcode.Blit | Opcode.Fill | Opcode.Cmp | Opcode.Div | Opcode.Mod ->
      let words = match i.op with
        | Opcode.Fill -> 4
        | Opcode.Blit | Opcode.Cmp -> 3
        | _ -> if x = 0 then 2 else 1 in
      for k = 0 to words - 1 do uses b (s.sp + (4 * k)) done;
      settle g s;
      const g 2 x;
      const g 3 after;
      const g 0 i.from;
      emit g (Load (Word, 1, area_r, List.assoc i.op routines));
      emit g (Jump 1);
      Ended
  | Opcode.Ext -> raise Stop

(*****************************************************************************)
(* A block *)
(*****************************************************************************)

(* The instructions from b.now.pc: the address after the last one. *)
let rec body (b : block) (n : int) : unit =
  let s = b.now in
  let stop () : unit =
    b.now <- s;
    settle b.g s;
    go b (To s.pc) in
  match decode b.mem b.limit s.pc with
  | Some i when n < longest && translated i && s.sp > -3000 && s.sp < 3000 ->
      let next = decode b.mem b.limit (s.pc + (4 * i.words)) in
      (match instruction b i next with
       | after ->
           let pc = s.pc + (4 * i.words) in
           let pc = match (after, next) with
             | After_next, Some j -> pc + (4 * j.words)
             | _ -> pc in
           b.now <- { b.now with pc };
           if after <> Ended then body b (n + 1)
       | exception Stop -> stop ())
  | _ -> stop ()

(* the code written aside, which may write some more *)
let rec asides (b : block) : unit =
  match b.later with
  | [] -> ()
  | (l, f) :: rest ->
      b.later <- rest;
      emit b.g (Label l);
      f ();
      asides b

(* The block at pc, fp at that distance from sp: its code, and the end
 * of its words; None if its first instruction is not translated. *)
let translate (mem : Word.mem) (limit : int) (pc : int) (distance : int) :
    (ins list * int) option =
  let g = { code = []; labels = 1 } in
  let b = { g; mem; limit; distance; uses_distance = false; low = max_int;
            high = min_int;
            now = { pc; ran = 0; sp = 0; fp = Entry; slots = [] };
            later = []; miss = 0 } in
  body b 0;
  if b.now.pc = pc && b.now.ran = 0 then None
  else begin
    let last = b.now.pc in
    let refused = label g in
    asides b;
    emit g (Label refused);
    const g 0 pc;
    emit g (Label b.miss);
    emit g (Load (Word, 1, area_r, exit_at));
    emit g (Jump 1);
    (* the checks, before the rest *)
    let first = { code = []; labels = 0 } in
    if b.uses_distance then begin
      add_imm first 0 sp_r distance;
      dp first Cmp 0 0 (Reg fp_r);
      branch first NE refused
    end;
    if b.low < b.high then begin
      add_imm first 0 sp_r b.high;
      emit first (Load (Word, 1, area_r, end_at));
      dp first Cmp 0 0 (Reg 1);
      branch first HI refused;
      add_imm first 0 sp_r b.low;
      emit first (Load (Word, 1, area_r, bottom_at));
      dp first Cmp 0 0 (Reg 1);
      branch first LO refused
    end;
    Some (List.rev_append first.code (List.rev g.code), last)
  end
