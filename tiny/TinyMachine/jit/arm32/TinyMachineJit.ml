(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyMachineJit.mli *)

module M = TinyLibMachine

type memory = TinyMachineCPU.memory

external get32 : memory -> int -> int32 = "%caml_bigstring_get32"
external set32 : memory -> int -> int32 -> unit = "%caml_bigstring_set32"

(*****************************************************************************)
(* The area *)
(*****************************************************************************)

(* The context's words, by their offsets, then the table of the blocks:
 * an entry of two words a slot, the block's physical address (-1: none)
 * and its code's address. 8 MB, so that mini-ml makes it a large block,
 * which the collector never moves (bigarray.c: past half the young
 * generation, 2 MB on arm, 4 MB on arm64). *)
let r_at i = 4 * i
let pc_at = 64
let budget_at = 68
let lo_at = 72
let size_at = 76
let off_at = 80
let lr_at = 88
let stale_at = 92
let exit_at = 96
let chain_at = 100
let entry_at = 104
let divide_at = 108
let a_at = 112
let b_at = 116
let physical_at = 120
let regs_at = 124
let r10_at = 128
let r12_at = 132

let table = 256
let slots = 65536
let area_size = 8 lsl 20

(* after the table, each block's words as translated, which its code
 * compares with memory's *)
let copies = 1 lsl 20

(* opti: the address's bits above 2^16 folded in, as the web page's JIT
 * (TinyMachineJitJs): two programs 256 KB apart, whose blocks are at
 * the same offsets, then share no slots. jit_test.sh toolchain -jit:
 * 6.41 s to 6.37 s, 1.3% fewer entries (its programs seldom collide),
 * for two instructions more at a chained block's end.
 * old: let slot p = (p lsr 2) land (slots - 1) *)
let slot p = ((p lsr 2) lxor (p lsr 16)) land (slots - 1)

(* a word as an int (its 31 bits where an int has 31: addresses fit),
 * an int as a word *)
let u (w : int32) = Int32.to_int w land 0xffffffff
let w (i : int) = Int32.of_int i

(*****************************************************************************)
(* Arm's instructions *)
(*****************************************************************************)

(* The few forms the JIT writes, each one word: data processing (the
 * second operand an immediate, a register, or one shifted), the
 * multiply, a word or a byte loaded or stored at a register plus an
 * offset, and the branches. Each has two outputs: its word, which the
 * JIT runs, and Plan 9's text, which mini-asm and mini-ld encode too,
 * for -jit-check. (mini-ld's Arm.op is its own; and a text read and
 * linked costs 6 microseconds an instruction on the Altra, a block
 * 1.7 ms, too slow to translate the 20,000 blocks of a session.) *)

type cond = EQ | NE | HS | LO | GE | LT | AL

type shift = Lsl | Lsr | Asr

type op2 =
  | Imm of int                  (* an immediate arm encodes (rotated) *)
  | Reg of int
  | Shift_imm of int * shift * int
  | Shift_reg of int * shift * int

type dop = And | Eor | Sub | Rsb | Add | Cmp | Orr | Mov | Bic | Mvn

type ins =
  | Dp of cond * dop * int * int * op2   (* rd, rn (Mov, Mvn: none) *)
  | Mul of int * int * int               (* rd = rn * rm *)
  | Load of M.size * int * int * int     (* rd, off(rn) *)
  | Store of M.size * int * int * int    (* rd to off(rn) *)
  | Branch of cond * int                 (* to the label *)
  | Jump of int                          (* to the register's address *)
  | Label of int

let cond_bits = function
  | EQ -> 0 | NE -> 1 | HS -> 2 | LO -> 3 | GE -> 10 | LT -> 11 | AL -> 14
let cond_name = function
  | EQ -> "EQ" | NE -> "NE" | HS -> "HS" | LO -> "LO" | GE -> "GE"
  | LT -> "LT" | AL -> ""
let dop_bits = function
  | And -> 0 | Eor -> 1 | Sub -> 2 | Rsb -> 3 | Add -> 4 | Cmp -> 10 | Orr -> 12
  | Mov -> 13 | Bic -> 14 | Mvn -> 15
let dop_name = function
  | And -> "AND" | Eor -> "EOR" | Sub -> "SUB" | Rsb -> "RSB" | Add -> "ADD" | Cmp -> "CMP"
  | Orr -> "ORR" | Mov -> "MOVW" | Bic -> "BIC" | Mvn -> "MVN"
let shift_bits = function Lsl -> 0 | Lsr -> 1 | Asr -> 2
let shift_name = function Lsl -> "<<" | Lsr -> ">>" | Asr -> "->"

(* v as arm's immediate, 8 bits rotated right by an even amount: its 12
 * bits, or -1 (in Int32: an int of 31 bits would lose the top bit of
 * the rotation) *)
(* (the others, by Int32's loop, remembered: they are few, the mask's
 * and negative offsets, and the loop costs 660 instructions under
 * mini-5i) *)
let rotated_others : (int, int) Hashtbl.t = Hashtbl.create 64

let rec rotated (v : int) : int =
  if v >= 0 && v < 256 then v
  else if v > 0 && v < 0x40000000 then begin
    (* (opti: without Int32, each a block allocated on arm32; v's bits
     * are below the 31st, so its 8 are not around the word's end: they
     * start at its lowest bit set, rounded down to even, the
     * rotation's smallest, as Int32's loop below finds it: the
     * encoding of toolchain.keys's blocks 1.86 s before, 1.69 s) *)
    let rec low t = if (v lsr t) land 1 = 1 then t else low (t + 1) in
    let e = low 0 land lnot 1 in
    if v lsr e < 256 then (((32 - e) / 2) lsl 8) lor (v lsr e) else -1
  end else
  match Hashtbl.find_opt rotated_others v with
  | Some r -> r
  | None -> let r = rotated32 v in Hashtbl.replace rotated_others v r; r

and rotated32 (v : int) : int =
  let v = Int32.of_int v in
  let rec go r =
    if r = 16 then -1
    else
      (* v rotated left by 2r: the 8 bits, when it fits *)
      let x = Int32.logor (Int32.shift_left v (2 * r))
                (Int32.shift_right_logical v (32 - (2 * r))) in
      (* (ints compared: Int32s are compared by mini-ml's polymorphic
       * compare) *)
      if Int32.to_int (Int32.shift_right_logical x 8) = 0
      then (r lsl 8) lor Int32.to_int x else go (r + 1) in
  if Int32.to_int (Int32.shift_right_logical v 8) = 0 then Int32.to_int v
  else go 1

(* A word is written as its 28 low bits and its condition's 4: no int of
 * 31 bits holds the word (an Int32 is a block allocated for each). *)

(* the condition of the instruction's word *)
let ins_cond (i : ins) : cond =
  match i with Dp (c, _, _, _, _) | Branch (c, _) -> c | _ -> AL

(* the word of condition c and low bits at [here], little-endian *)
let put_word (b : Bytes.t) here c low =
  Bytes.set_uint16_le b here (low land 0xffff);
  Bytes.set_uint16_le b (here + 2) ((low lsr 16) lor (cond_bits c lsl 12))

let op2_bits = function
  | Imm v ->
      let r = rotated v in
      if r < 0 then failwith (Printf.sprintf "jit: no immediate %d" v);
      (1 lsl 25) lor r
  | Reg r -> r
  | Shift_imm (r, s, n) -> ((n land 31) lsl 7) lor (shift_bits s lsl 5) lor r
  | Shift_reg (r, s, rs) -> (rs lsl 8) lor (shift_bits s lsl 5) lor 0x10 lor r

(* the instruction at [here] (bytes), the labels at [at]: its word's low
 * 28 bits *)
let encode_ins (at : int array) here (i : ins) : int =
  match i with
  | Dp (_, op, rd, rn, o) ->
      let s = if op = Cmp then 1 lsl 20 else 0 in
      let rd = if op = Cmp then 0 else rd in
      let rn = if op = Mov || op = Mvn then 0 else rn in
      (dop_bits op lsl 21) lor s lor (rn lsl 16) lor (rd lsl 12) lor op2_bits o
  | Mul (rd, rn, rm) -> (rd lsl 16) lor (rm lsl 8) lor 0x90 lor rn
  | Load (sz, rd, rn, off) | Store (sz, rd, rn, off) ->
      let l = match i with Load _ -> 1 lsl 20 | _ -> 0 in
      let b = if sz = M.B then 1 lsl 22 else 0 in
      let up = if off >= 0 then 1 lsl 23 else 0 in
      (1 lsl 26) lor (1 lsl 24) lor up lor b lor l lor (rn lsl 16)
      lor (rd lsl 12) lor abs off
  | Branch (_, l) -> (0xa lsl 24) lor (((at.(l) - here - 8) asr 2) land 0xffffff)
  | Jump r -> (* (as mini-asm: pc = r + 0) *)
      (1 lsl 25) lor (dop_bits Add lsl 21) lor (r lsl 16) lor (15 lsl 12)
  | Label _ -> assert false

let reg r = "R" ^ string_of_int r

let op2_text = function
  | Imm v -> "$" ^ string_of_int v
  | Reg r -> reg r
  | Shift_imm (r, s, n) -> reg r ^ shift_name s ^ string_of_int n
  | Shift_reg (r, s, rs) -> reg r ^ shift_name s ^ reg rs

(* Plan 9's text: the operands from the source to the destination *)
let text_ins (i : ins) : string =
  let dot c = if c = AL then "" else "." ^ cond_name c in
  match i with
  | Dp (c, (Mov | Mvn as op), rd, _, o) ->
      Printf.sprintf "\t%s%s\t%s, %s\n" (dop_name op) (dot c) (op2_text o)
        (reg rd)
  | Dp (c, Cmp, _, rn, o) ->
      Printf.sprintf "\tCMP%s\t%s, %s\n" (dot c) (op2_text o) (reg rn)
  | Dp (c, op, rd, rn, o) ->
      Printf.sprintf "\t%s%s\t%s, %s, %s\n" (dop_name op) (dot c) (op2_text o)
        (reg rn) (reg rd)
  | Mul (rd, rn, rm) ->
      Printf.sprintf "\tMUL\t%s, %s, %s\n" (reg rm) (reg rn) (reg rd)
  | Load (sz, rd, rn, off) ->
      Printf.sprintf "\t%s\t%d(%s), %s\n" (if sz = M.W then "MOVW" else "MOVBU")
        off (reg rn) (reg rd)
  | Store (sz, rd, rn, off) ->
      Printf.sprintf "\t%s\t%s, %d(%s)\n" (if sz = M.W then "MOVW" else "MOVB")
        (reg rd) off (reg rn)
  | Branch (c, l) -> Printf.sprintf "\tB%s\tL%d\n" (cond_name c) l
  | Jump r -> Printf.sprintf "\tB\t(%s)\n" (reg r)
  | Label l -> Printf.sprintf "L%d:\n" l

(* The instructions as bytes, little-endian, at an address of their own:
 * a label's offset, then the words *)
let assemble (code : ins list) : string =
  let labels = List.fold_left (fun n i ->
      match i with Label l -> max n (l + 1) | _ -> n) 0 code in
  let at = Array.make labels 0 in
  let n = List.fold_left (fun here i ->
      match i with Label l -> at.(l) <- here; here | _ -> here + 4) 0 code in
  let b = Bytes.create n in
  ignore (List.fold_left (fun here i ->
      match i with
      | Label _ -> here
      | _ -> put_word b here (ins_cond i) (encode_ins at here i); here + 4)
    0 code);
  Bytes.to_string b

let text (name : string) (code : ins list) : string =
  String.concat ""
    (Printf.sprintf "\tTEXT\t%s(SB), $-4\n" name :: List.map text_ins code)

(* the text read and encoded at 0 by mini-asm and mini-ld's (as
 * mini-dotnet's Jit_run.encode_arm) *)
let encode_text (caps : < Cap.open_in >) (text : string) : string =
  (* (arm's rotations, as the words here: goken's misses some) *)
  Arm.rotate := true;
  let obj = Parser_asm.parse caps Asm.Arm (Fpath.v "jit.s") text in
  let (t : Arm.op Program.t) = Link.create Asm.Arm ~text_start:0 in
  Link.load_objects t ~decode:Arm.decode [ obj ];
  Arm.prepare t;
  Link.resolve t;
  Link.layout_data t;
  Link.drop_nops t;
  Arm.rewrite t;
  Arm.layout t;
  Bytes.to_string (Arm.encode t)

(* -jit-check: the words as mini-asm and mini-ld encode the text *)
let check caps (name : string) (code : ins list) (bytes : string) =
  let t = text name code in
  let theirs = encode_text caps t in
  (* (mini-ld's text ends at a multiple of 8 bytes, zeros after) *)
  let n = String.length bytes in
  let extra = String.length theirs - n in
  let padded = extra >= 0 && extra <= 4 && String.sub theirs 0 n = bytes
               && String.sub theirs n extra = String.make extra '\000' in
  if not padded then begin
    prerr_string t;
    let n = min (String.length bytes) (String.length theirs) in
    let rec first i =
      if i < n && String.sub bytes i 4 = String.sub theirs i 4 then first (i + 4)
      else i in
    let i = first 0 in
    let words s =
      String.concat " " (List.init (String.length s / 4) (fun k ->
        Printf.sprintf "%08lx" (String.get_int32_le s (4 * k)))) in
    prerr_endline ("mine:  " ^ words bytes);
    prerr_endline ("mini-asm's: " ^ words theirs);
    let get s =
      if i < String.length s then Printf.sprintf "%08lx" (String.get_int32_le s i)
      else "none" in
    failwith (Printf.sprintf
      "-jit-check: %s: at %d, %s where mini-asm's is %s (%d bytes, %d)"
      name i (get bytes) (get theirs) (String.length bytes) (String.length theirs))
  end

(*****************************************************************************)
(* Tiny-cpu's instructions as arm's *)
(*****************************************************************************)

(* The registers of the code: R9 the area, R8 the memory, R7 the
 * window's lo, R6 its size, R5 its off, R4 the budget; R0-R3 an
 * instruction's work *)

(* the address's bits, memory's size: an address taken modulo it, as
 * TinyMachineCPU.addr, by clearing the bits above, or by two shifts
 * (no immediate is its mask) *)
let bits () =
  let rec go n b = if n <= 1 then b else go (n lsr 1) (b + 1) in
  go !TinyMachineCPU.memsize 0

(* a block's code as it is written: the instructions backwards, the
 * labels *)
type gen = { mutable code : ins list; mutable labels : int }

let emit (g : gen) (i : ins) = g.code <- i :: g.code
let label (g : gen) = let l = g.labels in g.labels <- l + 1; l
let dp g op rd rn o = emit g (Dp (AL, op, rd, rn, o))

(* whether the bits above memory's size are an immediate of arm's, for
 * memory's size mask_size (the speed's measure runs before the machine
 * sets its size) *)
let mask_bic = ref (-1)
let mask_size = ref 0

let mask (g : gen) r =
  let s = 32 - bits () in
  if !mask_size <> !TinyMachineCPU.memsize then begin
    mask_size := !TinyMachineCPU.memsize;
    mask_bic := (if rotated (- !TinyMachineCPU.memsize) >= 0 then 1 else 0)
  end;
  (* one bic when arm has the bits above as an immediate (2^28's) *)
  if s > 0 && !mask_bic = 1 then
    dp g Bic r r (Imm (- !TinyMachineCPU.memsize))
  else if s > 0 then begin
    dp g Mov r 0 (Shift_imm (r, Lsl, s));
    dp g Mov r 0 (Shift_imm (r, Lsr, s))
  end

(* R(r) = v, by arm's immediates: a byte at a time, or the complement's *)
let const (g : gen) r (v : int) =
  let bytes v =
    let first = ref true in
    List.iter (fun sh ->
      let b = v land (0xff lsl sh) in
      if b <> 0 || (sh = 24 && !first) then begin
        if !first then dp g Mov r 0 (Imm b) else dp g Orr r r (Imm b);
        first := false
      end) [ 0; 8; 16; 24 ] in
  if v >= 0 && rotated v >= 0 then dp g Mov r 0 (Imm v)
  else if v < 0 then begin
    bytes (lnot v);
    dp g Mvn r 0 (Reg r)
  end
  else bytes v

(* R(r) += k, R3 the constant's when no immediate is it *)
let add_const (g : gen) r k =
  if k = 0 then ()
  else if k > 0 && rotated k >= 0 then dp g Add r r (Imm k)
  else if k < 0 && rotated (-k) >= 0 then dp g Sub r r (Imm (-k))
  else begin const g 3 k; dp g Add r r (Reg 3) end

(* The machine's registers the code keeps in arm's, from the entry to
 * the exit, by their number (-1: in the area): tiny-ml's value stack
 * (r12), its scratch and results (r13) and its first two expressions'
 * (r1, r2), in R10, R11, R12 and R14. R11 is the linker's temporary,
 * free; the entry saves mini-ml's R10 (its value stack), R12 (the
 * data's base) and R14 (the return), the exit restores them. R13 stays
 * the stack: a signal's handler would write below it.
 * opti: no load or store of the area for them; toolchain.keys 12.7 s ->
 * 11.7 s (with blocks ending at their branches, r12, r13, r1 and r2 as
 * good as r13, r1, r2 and r3; better than with r14, sp, or r15, the
 * link).
 * old: every register in the area, [get] a load and [put] a store *)
let hosts = [ 10; 11; 12; 14 ]
let host = Array.make 16 (-1)
let cached = ref []
let () =
  let guests = [ 12; 13; 1; 2 ] in
  List.iteri (fun k i ->
    let h = List.nth hosts k in
    host.(i) <- h; cached := (i, h) :: !cached) guests

(* the arm register holding the machine's register i: its own, or R(r)
 * with i loaded in it *)
let held (g : gen) i r =
  if i = 0 then begin dp g Mov r 0 (Imm 0); r end
  else if host.(i) >= 0 then host.(i)
  else begin emit g (Load (M.W, r, 9, r_at i)); r end

(* a register of the machine to R(r), and back *)
let get (g : gen) i r =
  let h = held g i r in
  if h <> r then dp g Mov r 0 (Reg h)
let put (g : gen) i r =
  if i = 0 then ()
  else if host.(i) >= 0 then dp g Mov host.(i) 0 (Reg r)
  else emit g (Store (M.W, r, 9, r_at i))

(* where an instruction computes the machine's register d: its arm
 * register, or R2, which [put] stores after *)
let target d = if d <> 0 && host.(d) >= 0 then host.(d) else 2
let finish (g : gen) d t = if t = 2 then put g d 2

(* the address in R0 to its place in memory, R1 (the host's), or to the
 * label out: TinyMachineCPU.inside, in the window [run] gives, where
 * an address plus off is below top *)
let place (g : gen) out (s : M.size) =
  mask g 0;
  dp g Sub 1 0 (Reg 7);
  dp g Cmp 0 1 (Reg 6);
  emit g (Branch (HS, out));
  dp g Add 1 0 (Reg 5);
  if s = M.W then dp g Bic 1 1 (Imm 3);
  dp g Add 1 1 (Reg 8)

let cond = function
  | M.Eq -> EQ | M.Ne -> NE | M.Lt -> LT | M.Ge -> GE | M.Ltu -> LO | M.Geu -> HS

(* R(d) = R(a) op R(b): what the interpreter's alu does, but div and
 * rem; R1 is free (a is not R1) *)
(* R0 divided by R1, by divide_code: R2 the quotient, R0 the remainder
 * (R14 the return, pc + 8 as arm reads it: after the jump) *)
(* (the machine's register in R14 kept in the area meanwhile) *)
let divide (g : gen) =
  let saved = List.filter (fun (_, h) -> h = 14) !cached in
  List.iter (fun (i, _) -> emit g (Store (M.W, 14, 9, r_at i))) saved;
  emit g (Load (M.W, 3, 9, divide_at));
  dp g Add 14 15 (Imm 0);
  emit g (Jump 3);
  List.iter (fun (i, _) -> emit g (Load (M.W, 14, 9, r_at i))) saved

let alu (g : gen) (op : M.alu) d a b =
  let by s = dp g And 1 b (Imm 31); dp g Mov d 0 (Shift_reg (a, s, 1)) in
  match op with
  | M.Add -> dp g Add d a (Reg b)
  | M.Sub -> dp g Sub d a (Reg b)
  (* (into R2, never a nor b: the Pi 1's arm wants the product's register
   * apart from the first factor's) *)
  | M.Mul -> emit g (Mul (2, a, b)); if d <> 2 then dp g Mov d 0 (Reg 2)
  | M.And -> dp g And d a (Reg b)
  | M.Or -> dp g Orr d a (Reg b)
  | M.Xor -> dp g Eor d a (Reg b)
  | M.Shl -> by Lsl
  | M.Shr -> by Lsr
  | M.Sar -> by Asr
  | M.Slt | M.Sltu ->
      dp g Cmp 0 a (Reg b);
      dp g Mov d 0 (Imm 0);
      emit g (Dp ((if op = M.Slt then LT else LO), Mov, d, 0, Imm 1))
  | M.Div | M.Rem -> assert false

(* R(d) = R(a) op imm, in one instruction when arm has the immediate (or
 * its negation, for add and sub), else by R1 *)
let alu_imm (g : gen) (op : M.alu) d a (imm : int) =
  let fits v = rotated v >= 0 in
  match op with
  | (M.Add | M.Sub) when fits imm || fits (-imm) ->
      let k = if op = M.Add then imm else -imm in
      if k >= 0 && fits k then dp g Add d a (Imm k) else dp g Sub d a (Imm (-k))
  | (M.And | M.Or | M.Xor) when imm >= 0 && fits imm ->
      dp g (match op with M.And -> And | M.Or -> Orr | _ -> Eor) d a (Imm imm)
  (* (a shift by 0 is a move: arm's lsr and asr by 0 mean by 32) *)
  | M.Shl | M.Shr | M.Sar ->
      let n = imm land 31 in
      let s = match op with M.Shl -> Lsl | M.Shr -> Lsr | _ -> Asr in
      dp g Mov d 0 (if n = 0 then Reg a else Shift_imm (a, s, n))
  | (M.Slt | M.Sltu) when imm >= 0 && fits imm ->
      dp g Cmp 0 a (Imm imm);
      dp g Mov d 0 (Imm 0);
      emit g (Dp ((if op = M.Slt then LT else LO), Mov, d, 0, Imm 1))
  | _ -> const g 1 imm; alu g op d a 1

(* what the code does (the others leave before them) *)
let translated (i : M.instr) =
  match i with
  | M.Sys _ -> false
  | _ -> true

(* an instruction after which the block has no way on: a jal or a jalr *)
let ends (i : M.instr) = match i with M.Jal _ | M.Jalr _ -> true | _ -> false

(* the block's last instruction: a branch too, its way on the next
 * block's (as QEMU's blocks).
 * opti: a block is what usually runs whole: one going on past its
 * branches was translated (and its words checked, at each entry) to
 * its end, though a taken branch most often left it early.
 * toolchain.keys 11.7 s -> 10.2 s (with the registers kept in arm's),
 * the instructions translated 1.65 M -> 0.70 M.
 * old: the block's end after a jal or a jalr, [ends] in [block_of] *)
let stops (i : M.instr) = match i with M.Branch _ -> true | i -> ends i

(* the instructions of a block at physical p: those translated, up to
 * an end, 64, or the memory's end before top (the words decoded as the
 * interpreter's step decodes them) *)
let block_of (mem : memory) p top : M.instr list =
  let rec go k acc =
    let a = p + (4 * k) in
    if k >= 64 || a + 4 > top then List.rev acc
    else
      match M.decode (u (get32 mem a)) with
      | Some i when translated i ->
          if stops i then List.rev (i :: acc) else go (k + 1) (i :: acc)
      | _ -> List.rev acc in
  go 0 []

(* R0 the next pc, k + 1 instructions run: to the chain *)
let chain (g : gen) k =
  mask g 0;
  add_const g 4 (-(k + 1));
  emit g (Load (M.W, 1, 9, chain_at));
  emit g (Jump 1)

(* R0 the physical address of the block's pc: pc + off, as
 * TinyMachineCPU.inside (the code is the same wherever its words are,
 * so a program loaded again at another place reuses it) *)
let physical (g : gen) =
  emit g (Load (M.W, 0, 9, pc_at));
  dp g Add 0 0 (Reg 5);
  mask g 0

(* the code of the block of [instrs], its words' copy at [copy] in the
 * area *)
let block_code ~(counted : bool) copy (instrs : M.instr list) : ins list =
  let g = { code = []; labels = 0 } in
  let n = List.length instrs in
  (* the outs used: before instruction k (its label); the branches
   * taken (k, their delta from the block's pc, their label) *)
  let outs = Array.make (n + 1) (-1) in
  let out k = if outs.(k) < 0 then outs.(k) <- label g; outs.(k) in
  let stale = label g in
  let takens = ref [] in
  (* the budget covers the block (counted: each instruction checks
   * it); its last instruction in the window *)
  if not counted then begin
    dp g Cmp 0 4 (Imm n);
    emit g (Branch (LT, out 0))
  end;
  (* (R0 the pc, R1 its physical address, as the chain and the entry
   * leave them) *)
  if n > 1 then begin
    dp g Add 2 0 (Imm (4 * (n - 1)));
    mask g 2;
    dp g Sub 2 2 (Reg 7)
  end else dp g Sub 2 0 (Reg 7);
  dp g Cmp 0 2 (Reg 6);
  emit g (Branch (HS, out 0));
  (* its words still in memory, as their copy *)
  dp g Add 0 1 (Reg 8);
  const g 2 copy;
  dp g Add 2 2 (Reg 9);
  List.iteri (fun k _ ->
    emit g (Load (M.W, 1, 0, 4 * k));
    emit g (Load (M.W, 3, 2, 4 * k));
    dp g Cmp 0 1 (Reg 3);
    emit g (Branch (NE, stale))) instrs;
  List.iteri (fun k i ->
    if counted then begin
      dp g Cmp 0 4 (Imm (k + 1));
      emit g (Branch (LT, out k))
    end;
    match i with
    | M.Alu ((M.Div | M.Rem) as op, d, a, b) ->
        get g a 0; get g b 1; divide g; put g d (if op = M.Div then 2 else 0)
    | M.Alui ((M.Div | M.Rem) as op, d, a, imm) ->
        get g a 0; const g 1 imm; divide g;
        put g d (if op = M.Div then 2 else 0)
    | M.Alu (op, d, a, b) ->
        let ra = held g a 0 in
        let rb = held g b 1 in
        let t = target d in
        alu g op t ra rb; finish g d t
    | M.Alui (op, d, a, imm) ->
        let ra = held g a 0 in
        let t = target d in
        alu_imm g op t ra imm; finish g d t
    | M.Lui (d, imm) ->
        let t = target d in
        const g t imm; dp g Mov t 0 (Shift_imm (t, Lsl, 16)); finish g d t
    | M.Load (s, d, a, off) ->
        get g a 0; add_const g 0 off; place g (out k) s;
        let t = target d in
        emit g (Load (s, t, 1, 0));
        finish g d t
    | M.Store (s, d, a, off) ->
        get g a 0; add_const g 0 off; place g (out k) s;
        emit g (Store (s, held g d 0, 1, 0))
    | M.Branch (c, d, a, off) ->
        let rd = held g d 0 in
        let ra = held g a 1 in
        dp g Cmp 0 rd (Reg ra);
        let l = label g in
        takens := (k, (4 * k) + 4 + (4 * off), l) :: !takens;
        emit g (Branch (cond c, l))
    | M.Jal (d, off) ->
        emit g (Load (M.W, 0, 9, pc_at));
        if d <> 0 then begin
          dp g Mov 1 0 (Reg 0); add_const g 1 ((4 * k) + 4); put g d 1
        end;
        add_const g 0 ((4 * k) + 4 + (4 * off));
        chain g k
    | M.Jalr (d, a, off) ->
        (* the target before the link: d may be a *)
        get g a 0; add_const g 0 off; dp g Bic 0 0 (Imm 3);
        if d <> 0 then begin
          emit g (Load (M.W, 1, 9, pc_at));
          add_const g 1 ((4 * k) + 4); put g d 1
        end;
        chain g k
    | M.Sys _ -> assert false) instrs;
  (* the block run to its last instruction without an end: on *)
  (match List.rev instrs with
   | last :: _ when ends last -> ()
   | _ ->
       emit g (Load (M.W, 0, 9, pc_at));
       add_const g 0 (4 * n);
       chain g (n - 1));
  List.iter (fun (k, delta, l) ->
    emit g (Label l);
    emit g (Load (M.W, 0, 9, pc_at));
    add_const g 0 delta;
    chain g k) (List.rev !takens);
  emit g (Label stale);
  physical g;
  emit g (Store (M.W, 0, 9, stale_at));
  emit g (Branch (AL, out 0));
  (* the outs: R3 the instructions run, then one tail *)
  let tail = label g in
  Array.iteri (fun k l ->
    if l >= 0 then begin
      emit g (Label l);
      dp g Mov 3 0 (Imm k);
      emit g (Branch (AL, tail))
    end) outs;
  emit g (Label tail);
  emit g (Load (M.W, 0, 9, pc_at));
  dp g Add 0 0 (Shift_imm (3, Lsl, 2));
  mask g 0;
  emit g (Store (M.W, 0, 9, pc_at));
  dp g Sub 4 4 (Reg 3);
  emit g (Load (M.W, 1, 9, exit_at));
  emit g (Jump 1);
  List.rev g.code

(* Entered as a closure of mini-ml's (R0 the closure, R1 its argument,
 * the triple of the area, the memory and the machine's registers, each
 * a Bigarray: a record whose field 0 is its data): the machine's
 * registers copied to the area, where the code reads and writes them
 * (their address taken at each entry: the collector may move a small
 * Bigarray's data, but not while the code runs), the registers of the
 * code set, the first block's code jumped to, with R0 and R1 as the
 * chain leaves them. *)
let enter_code () : ins list =
  let g = { code = []; labels = 0 } in
  emit g (Load (M.W, 2, 1, 0));
  emit g (Load (M.W, 9, 2, 0));
  emit g (Load (M.W, 3, 1, 4));
  emit g (Load (M.W, 8, 3, 0));
  emit g (Load (M.W, 3, 1, 8));
  emit g (Load (M.W, 3, 3, 0));
  emit g (Store (M.W, 3, 9, regs_at));
  for i = 1 to 15 do
    emit g (Load (M.W, 2, 3, r_at i)); emit g (Store (M.W, 2, 9, r_at i))
  done;
  emit g (Store (M.W, 14, 9, lr_at));
  emit g (Store (M.W, 10, 9, r10_at));
  emit g (Store (M.W, 12, 9, r12_at));
  List.iter (fun (i, h) -> emit g (Load (M.W, h, 9, r_at i))) !cached;
  emit g (Load (M.W, 7, 9, lo_at));
  emit g (Load (M.W, 6, 9, size_at));
  emit g (Load (M.W, 5, 9, off_at));
  emit g (Load (M.W, 4, 9, budget_at));
  emit g (Load (M.W, 3, 9, entry_at));
  emit g (Load (M.W, 0, 9, pc_at));
  emit g (Load (M.W, 1, 9, physical_at));
  emit g (Jump 3);
  List.rev g.code

(* The exit: the budget back, the machine's registers back from arm's
 * and the area, mini-ml's registers restored, the return (unit, 1) *)
let exit_code () : ins list =
  let g = { code = []; labels = 0 } in
  emit g (Store (M.W, 4, 9, budget_at));
  List.iter (fun (i, h) -> emit g (Store (M.W, h, 9, r_at i))) !cached;
  emit g (Load (M.W, 10, 9, r10_at));
  emit g (Load (M.W, 12, 9, r12_at));
  emit g (Load (M.W, 3, 9, regs_at));
  for i = 1 to 15 do
    emit g (Load (M.W, 2, 9, r_at i)); emit g (Store (M.W, 2, 3, r_at i))
  done;
  emit g (Load (M.W, 14, 9, lr_at));
  dp g Mov 0 0 (Imm 1);
  emit g (Jump 14);
  List.rev g.code

(* The division: R0 by R1, the quotient in R2 and the remainder in R0,
 * truncated, as TinyMachineCPU.alu (by 0: -1, and the dividend);
 * returning to R14. Their magnitudes divided as unsigned words, a bit
 * at a time (arm1176, the Pi 1's, has no divide), then their signs:
 * the remainder's the dividend's. (min_int by -1: min_int, 0, as the
 * magnitudes give.) *)
let divide_code () : ins list =
  let g = { code = []; labels = 0 } in
  let go = label g in
  emit g (Store (M.W, 0, 9, a_at));
  emit g (Store (M.W, 1, 9, b_at));
  dp g Cmp 0 1 (Imm 0);
  emit g (Branch (NE, go));
  dp g Mvn 2 0 (Imm 0);
  emit g (Jump 14);
  emit g (Label go);
  dp g Cmp 0 0 (Imm 0);
  emit g (Dp (LT, Rsb, 0, 0, Imm 0));
  dp g Cmp 0 1 (Imm 0);
  emit g (Dp (LT, Rsb, 1, 1, Imm 0));
  dp g Mov 2 0 (Reg 0);
  dp g Mov 0 0 (Imm 0);
  for _i = 1 to 32 do
    dp g Mov 0 0 (Shift_imm (0, Lsl, 1));
    dp g Orr 0 0 (Shift_imm (2, Lsr, 31));
    dp g Mov 2 0 (Shift_imm (2, Lsl, 1));
    dp g Cmp 0 0 (Reg 1);
    emit g (Dp (HS, Sub, 0, 0, Reg 1));
    emit g (Dp (HS, Orr, 2, 2, Imm 1))
  done;
  emit g (Load (M.W, 3, 9, a_at));
  dp g Cmp 0 3 (Imm 0);
  emit g (Dp (LT, Rsb, 0, 0, Imm 0));
  emit g (Load (M.W, 1, 9, b_at));
  dp g Eor 3 3 (Reg 1);
  dp g Cmp 0 3 (Imm 0);
  emit g (Dp (LT, Rsb, 2, 2, Imm 0));
  emit g (Jump 14);
  List.rev g.code

(* The chain: R0 the next pc, written; its place in the window, its
 * block in the table, jumped to (R0 the pc, R1 its physical address,
 * for the block's prologue), or the exit *)
let chain_code () : ins list =
  let g = { code = []; labels = 0 } in
  let out = label g in
  emit g (Store (M.W, 0, 9, pc_at));
  dp g Sub 1 0 (Reg 7);
  dp g Cmp 0 1 (Reg 6);
  emit g (Branch (HS, out));
  dp g Add 1 0 (Reg 5);
  (* the slot, [slot p]: q = p lxor ((p lsr 16) lsl 2), then
   * (q lsr 2) land (slots - 1), 8 bytes an entry, at
   * (q land 0x3fffc) lsl 1 (p a multiple of 4, or not the tag; the
   * shifts are for slots = 2^16; the table where a load's offset
   * reaches it) *)
  dp g Mov 2 0 (Shift_imm (1, Lsr, 16));
  dp g Eor 2 1 (Shift_imm (2, Lsl, 2));
  dp g Mov 2 0 (Shift_imm (2, Lsl, 14));
  dp g Add 2 9 (Shift_imm (2, Lsr, 13));
  emit g (Load (M.W, 3, 2, table));
  dp g Cmp 0 3 (Reg 1);
  emit g (Branch (NE, out));
  emit g (Load (M.W, 3, 2, table + 4));
  emit g (Jump 3);
  emit g (Label out);
  emit g (Load (M.W, 1, 9, exit_at));
  emit g (Jump 1);
  List.rev g.code

(*****************************************************************************)
(* The blocks *)
(*****************************************************************************)

(* a block's code (-1: none, its first instruction the interpreter's),
 * how many instructions it has, its words' copy; and its counted
 * code, made when a budget shorter than the block often meets it (-1:
 * none yet), with how many times that happened *)
type block = { code : int; len : int; copy : int;
               mutable counted : int; mutable shorts : int }

let none = { code = -1; len = 0; copy = 0; counted = -1; shorts = 0 }

type jit = {
  caps : < Cap.open_in >;
  checked : bool;               (* -jit-check *)
  area : memory;
  (* a direct-mapped count of the places the interpreter reaches: the
   * slot's place (-1 none), how often *)
  tags : int array;
  counts : int array;
  (* the blocks by physical address; the area's table is their cache, a
   * block a slot, which the code reads, and these arrays the same for
   * ML: the slot's block's place (-1 none), its code and length (no
   * Int32 to read, and the length says whether the budget covers it) *)
  codes : (int, block) Hashtbl.t;
  (* the blocks by their words: the same words elsewhere (a program
   * loaded again, at another place) have the same code *)
  by_words : (string, block) Hashtbl.t;
  slot_tag : int array;
  slot_code : int array;
  slot_len : int array;
  slot_block : block array;
  mutable enter : memory * memory * TinyMachineCPU.registers -> unit;
  mutable next_copy : int;      (* where the next block's words go *)
  (* the code's region (Code_memory.region): its address, its writer,
   * where the next block's code goes *)
  base : int;
  put : int -> string -> unit;
  mutable next_code : int;
}

(* the region's size: when full, every block is forgotten (as QEMU's
 * tb_flush) and translated again when hot again *)
let code_size = 16 lsl 20

let hot = 32
let translated_n = ref 0
let entered_n = ref 0
let reused_n = ref 0
let stale_n = ref 0
(* the instructions run by the code: 2^24 times ran_m, plus ran_n (two
 * ints: the count passes 2^30 on arm32, and a float, software's under
 * mini-5i, cost 4,600 instructions an entry) *)
let ran_n = ref 0
let ran_m = ref 0
let stats () = (!translated_n, !entered_n, !stale_n)

(* the code put in the region: its address, or -1 when full *)
let load (j : jit) (name : string) (code : ins list) : int =
  let bytes = assemble code in
  if j.checked then check j.caps name code bytes;
  let n = String.length bytes in
  if j.next_code + n > code_size then -1
  else begin
    let at = j.next_code in
    j.put at bytes;
    j.next_code <- at + ((n + 15) land lnot 15);
    j.base + at
  end

(* the slot's entry in the area's table, and ML's *)
(* the slot s's entry: the block b at p (p -1: none) *)
let set_entry (j : jit) s p (b : block) =
  set32 j.area (table + (8 * s)) (w p);
  set32 j.area (table + (8 * s) + 4) (w b.code);
  j.slot_tag.(s) <- p; j.slot_code.(s) <- b.code; j.slot_len.(s) <- b.len;
  j.slot_block.(s) <- b

(* a block whose words changed: translated again when hot again *)
(* a block whose words changed; the next look at p translates it again
 * (or finds the code of its new words), without being counted hot *)
let forget (j : jit) p =
  let s = slot p in
  Hashtbl.remove j.codes p;
  if j.slot_tag.(s) = p then set_entry j s (-1) none;
  j.tags.(s) <- p; j.counts.(s) <- hot

(* every block forgotten, the region and the copies empty but for the
 * code of [attach] *)
let flushes_n = ref 0
let flush (j : jit) start =
  incr flushes_n;
  Hashtbl.reset j.codes;
  Hashtbl.reset j.by_words;
  for s = 0 to slots - 1 do set32 j.area (table + (8 * s)) (-1l) done;
  Array.fill j.slot_tag 0 slots (-1);
  j.next_code <- start;
  j.next_copy <- copies

let start_code = ref 0

let rec translate (j : jit) (mem : memory) p top : block =
  match block_of mem p top with
  | [] -> none
  | instrs when j.next_copy + (4 * List.length instrs) > area_size
               || j.next_code + (300 * List.length instrs) + 1024 > code_size ->
      (* (a block's code is 100 words an instruction at most) *)
      flush j !start_code;
      translate j mem p top
  | instrs ->
      let n = List.length instrs in
      let words = String.init (4 * n) (fun i -> Bigarray.Array1.get mem (p + i)) in
      match Hashtbl.find_opt j.by_words words with
      | Some b -> incr reused_n; b
      | None ->
          let copy = j.next_copy in
          List.iteri (fun k _ ->
            set32 j.area (copy + (4 * k)) (get32 mem (p + (4 * k)))) instrs;
          j.next_copy <- copy + (4 * n);
          incr translated_n;
          let code = load j (Printf.sprintf "b%x" p)
              (block_code ~counted:false copy instrs) in
          let b = { code; len = n; copy; counted = -1; shorts = 0 } in
          Hashtbl.replace j.by_words words b;
          b

(* as TinyMachineCPU.inside: where address a is in memory, or -1 *)
let inside lo hi off top a =
  let a = TinyMachineCPU.addr a in
  if TinyMachineCPU.ult a lo || not (TinyMachineCPU.ult a hi) then -1
  else (let p = TinyMachineCPU.addr (a + off) in if p < top then p else -1)

let enter (j : jit) (m : TinyMachineCPU.machine) lo hi off k p code =
  let a = j.area in
  set32 a physical_at (w p);
  incr entered_n;
  set32 a pc_at (w m.pc);
  set32 a budget_at (w k);
  set32 a lo_at (w lo);
  set32 a size_at (w (hi - lo));
  set32 a off_at (w off);
  set32 a stale_at (-1l);
  set32 a entry_at (w code);
  j.enter (a, m.mem, m.r);
  let ran = k - Int32.to_int (get32 a budget_at) in
  let stale = get32 a stale_at in
  if stale <> -1l then begin incr stale_n; forget j (u stale) end;
  m.pc <- u (get32 a pc_at);
  ran_n := !ran_n + ran;
  if !ran_n >= 1 lsl 24 then begin
    ran_m := !ran_m + 1; ran_n := !ran_n - (1 lsl 24) end;
  ran

(* the instructions of block b, from its words' copy: the words at its
 * place may have changed since, and b is also the code of every other
 * place with its words (by_words) *)
let copied (j : jit) (b : block) : M.instr list =
  let rec go k acc =
    if k < 0 then acc
    else
      match M.decode (u (get32 j.area (b.copy + (4 * k)))) with
      | Some i -> go (k - 1) (i :: acc)
      | None -> assert false in
  go (b.len - 1) []

(* a block longer than the budget k: its counted code, made once it has
 * been met [hot] times so, or the interpreter's step. The counted code
 * is made from the words' copy, as the block's code was: the prologues
 * of both compare the memory's words with that copy. *)
let short (j : jit) (m : TinyMachineCPU.machine) lo hi off k p (b : block) =
  if b.counted > 0 then enter j m lo hi off k p b.counted
  else if b.counted = -1 && b.shorts < hot then begin
    b.shorts <- b.shorts + 1; 0 end
  else if b.counted = -1 then begin
    let instrs = copied j b in
    (if j.next_code + (300 * b.len) + 1024 <= code_size then
       b.counted <- load j (Printf.sprintf "c%x" p)
           (block_code ~counted:true b.copy instrs)
     else b.counted <- -2);
    if b.counted > 0 then enter j m lo hi off k p b.counted else 0
  end else 0

(* the blocks of [alone]'s machine, forgotten before the first block of
 * the machine's own *)
let alone_used = ref false

let run_cpu (j : jit) (m : TinyMachineCPU.machine) lo hi off top k =
  (* the window the code sees: the part of [lo, hi) whose addresses, off
   * added, run below top without going around memory's end, so that
   * the code checks only lo and the size (an access outside is the
   * interpreter's, which takes the whole window) *)
  let base = TinyMachineCPU.addr (lo + off) in
  let hi = if base >= top then lo else min hi (lo + (top - base)) in
  if lo = hi then 0 else
  let p = inside lo hi off top m.pc in
  if p < 0 then 0 else
  let s = slot p in
  (* (a block longer than the budget is the interpreter's: its code
   * would leave at once) *)
  if j.slot_tag.(s) = p then
    (if k >= j.slot_len.(s) then enter j m lo hi off k p j.slot_code.(s)
     else short j m lo hi off k p j.slot_block.(s))
  else if j.tags.(s) <> p then begin j.tags.(s) <- p; j.counts.(s) <- 1; 0 end
  else if j.counts.(s) < hot then begin j.counts.(s) <- j.counts.(s) + 1; 0 end
  else begin
    let b = match Hashtbl.find_opt j.codes p with
      | Some b -> b
      | None ->
          let b = translate j m.mem p top in
          Hashtbl.replace j.codes p b; b in
    if b.code > 0 then begin
      set_entry j s p b;
      if k >= b.len then enter j m lo hi off k p b.code else 0
    end else begin
      (* (not a block: counted again from 0, so that it is looked up
       * once every [hot] times) *)
      j.counts.(s) <- 0; 0
    end
  end

let run (j : jit) (mc : TinyMachineDevices.machine) lo hi off top k =
  if !alone_used then begin alone_used := false; flush j !start_code end;
  run_cpu j mc.cpu lo hi off top k

(* a CPU alone, no devices, its whole memory its window, k instructions
 * at most: how many its blocks ran (0: the interpreter's step, as for
 * its first [hot] looks at a place) *)
let alone (j : jit) (m : TinyMachineCPU.machine) k =
  alone_used := true;
  let top = Bigarray.Array1.dim m.mem in
  run_cpu j m 0 top 0 top k

(* -jit-check's: divide_code's results against the interpreter's, on
 * the cases at the edges (by 0, the signs, min_int by -1), by a piece
 * of code entered as a block: R0 and R1 from the area, R2 and R0 to *)
let check_divide (j : jit) =
  let g = { code = []; labels = 0 } in
  get g 1 0; get g 2 1;
  divide g;
  put g 1 2; put g 2 0;
  emit g (Load (M.W, 1, 9, exit_at));
  emit g (Jump 1);
  let code = load j "jit_check_divide" (List.rev g.code) in
  let vs = [0l; 1l; -1l; 2l; -2l; 7l; -7l; 3l; -3l; 1000000007l;
            -123456789l; Int32.min_int; Int32.max_int] in
  let regs = TinyMachineCPU.registers () in
  List.iter (fun a -> List.iter (fun b ->
      Bigarray.Array1.set regs 1 a; Bigarray.Array1.set regs 2 b;
      set32 j.area entry_at (w code);
      j.enter (j.area, j.area, regs);
      let q = Bigarray.Array1.get regs 1 and r = Bigarray.Array1.get regs 2 in
      let q' = TinyMachineCPU.alu M.Div a b
      and r' = TinyMachineCPU.alu M.Rem a b in
      if q <> q' || r <> r' then
        failwith (Printf.sprintf "jit: %ld / %ld: %ld rem %ld, not %ld rem %ld"
                    a b q r q' r')) vs) vs

let attach (caps : < Cap.open_in >) ~(checked : bool) =
  if not Code_memory.available || Sys.word_size <> 32 then
    prerr_endline ("tiny-machine: -jit: no JIT here (mini-ml's build for arm);"
                   ^ " the interpreter alone")
  else begin
    let area = TinyMachineCPU.memory area_size in
    for s = 0 to slots - 1 do set32 area (table + (8 * s)) (-1l) done;
    let base, put = Code_memory.region code_size in
    let j = { caps; checked; area; tags = Array.make slots (-1);
              counts = Array.make slots 0; codes = Hashtbl.create 4096;
              by_words = Hashtbl.create 4096;
              slot_tag = Array.make slots (-1); slot_code = Array.make slots 0;
              slot_len = Array.make slots 0; slot_block = Array.make slots none;
              enter = (fun _ -> ()); next_copy = copies; base; put;
              next_code = 0 } in
    set32 area exit_at (w (load j "jit_exit" (exit_code ())));
    set32 area chain_at (w (load j "jit_chain" (chain_code ())));
    set32 area divide_at (w (load j "jit_divide" (divide_code ())));
    j.enter <- Obj.obj (Code_memory.closure (load j "jit_enter" (enter_code ())));
    if checked then check_divide j;
    start_code := j.next_code;
    (* (a closure of all the arguments: [run j] would be called
     * through mini-ml's stubs of partial application, 200
     * instructions a call) *)
    TinyMachineDevices.jit :=
      Some (fun mc lo hi off top k -> run j mc lo hi off top k);
    TinyMachineDevices.jit_alone := Some (fun m k -> alone j m k);
    at_exit (fun () ->
      let t, e, st = stats () in
      prerr_endline (Printf.sprintf
        "tiny-machine: -jit: %d blocks (%d reused), %d entered, %d stale, %d flushes; %s %.0f"
        t !reused_n e st !flushes_n "instructions run by them"
        (float !ran_m *. float (1 lsl 24) +. float !ran_n)))
  end

let () = TinyMachineDevices.jit_attach := Some attach
