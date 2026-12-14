(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Machine.mli *)
module M = TinyLibMachine

(*****************************************************************************)
(* The stack machine *)
(*****************************************************************************)

type rel = [%mli]
type op = [%mli]
type sym = [%mli]

type target = [%mli]

(* a word's 32 bits, signed: what the machine keeps of an int64 *)
let low32 v = Int64.shift_right (Int64.shift_left v 32) 32

type label = [%mli]
type slot = [%mli]

type ir = [%mli]


let labels = ref 0
let label () : label = incr labels; !labels
(* A unit's assembly, or the whole program's, as it is made: its
 * functions' code, its static blocks' data, their lines, the last
 * first *)
type asm = { mutable text : M.line list; mutable data : M.line list }

(* the assembly being made: what the code (machine's, add_text) and the
 * static blocks (words, block) go to; one at a time, as the units are
 * compiled one after the other *)
let current = ref { text = []; data = [] }

(* a new assembly, from then on the current one *)
let start_asm () : asm =
  let a = { text = []; data = [] } in
  current := a;
  a

(* lines added to the current assembly's code, or to its data *)
let add_text (ls : M.line list) =
  !current.text <- List.rev_append ls !current.text
let add_data (ls : M.line list) =
  !current.data <- List.rev_append ls !current.data

(* its lines: the code, then the data (.data) *)
let lines (a : asm) : M.line list =
  List.rev_append a.text (M.Layout M.SectionData :: List.rev a.data)

(*****************************************************************************)
(* The machine: tiny-machine, the stack in r1..r11, the value stack at r12 *)
(*****************************************************************************)

(* TinyMachineCPU's CPU: 32-bit registers, r0 zero, no flags, sp r14, lr
 * r15; words of 4 bytes, so an integer of 31 bits (a constant beyond
 * them is refused) and a block's fields 4 bytes each. The stack
 * machine's registers are r1..r11 (an expression 11 deep at most), the
 * value stack's top is r12, r13 the scratch and the result. A
 * function's frames, in words of 4 bytes. On the value stack, f words
 * below r12 (its top, which the function raises by f at its entry):
 * slot 0 its closure, then its parameters, its variables, and a slot
 * per register of the stack machine, where a call or an allocation
 * spills it. On the machine stack, m bytes: C's outgoing arguments from
 * 0(sp) (tiny-cc's convention: every argument in memory, the result in
 * r13, every register but sp the callee's), the link at c, then 16
 * bytes per handler. A call of ML passes the closure in r13 and the
 * arguments in r1..rn (r0 is the zero), so at most 10 (r11 is a tail
 * call's target); the result is in r13. Every call is la then jalr: a
 * jal reaches only 128 KB, and a kernel with its runtime and its
 * programs is bigger. After a call of C, r12 comes back from ml_vsp (C
 * keeps no register). *)

(* the registers by their roles: the value stack's top, the scratch and
 * the result, a tail call's target; lr is also a scratch one *)
let vsp = 12 and r13 = 13 and r11 = 11
let lr = M.lr and sp = M.sp

(* a line as it is made: known, or made of the frame's sizes (f, m, c),
 * known at the end *)
type made = [%mli]
type state = [%mli]

let emit (st : state) (l : M.line) = st.mlines <- Known l :: st.mlines
let ins st (i : M.instr) = emit st (M.Instr i)
let framed (st : state) f = st.mlines <- Framed f :: st.mlines

(* a slot to a register, and back, at r12, the frame's top *)
let get st (i : slot) r =
  framed st (fun f _ _ -> M.Instr (M.Load (M.W, r, vsp, 4 * (i - f))))
let put st r (i : slot) =
  framed st (fun f _ _ -> M.Instr (M.Store (M.W, r, vsp, 4 * (i - f))))
(* where a register is spilled *)
let spill_slot (st : state) r : slot = st.mslots + st.mbase + r - 1
let push (st : state) =
  st.msp <- st.msp + 1;
  if st.msp > 11 then
    Lexer.error
      (st.mname
       ^ ": an expression too deep (tiny-machine has 11 registers for it)");
  st.mmaxsp <- max st.mmaxsp (st.mbase + st.msp);
  st.msp
let pop (st : state) = st.msp <- st.msp - 1
let spill (st : state) =
  for r = 1 to st.msp do put st r (spill_slot st r) done
let reload (st : state) =
  for r = 1 to st.msp do get st (spill_slot st r) r done
(* r13, a call's result, pushed *)
let result st = emit st (M.Mov (push st, r13))
let lab (l : label) = !Tree.unit_name ^ ".L" ^ string_of_int l
let jump (st : state) l = Hashtbl.replace st.mdepth_at l st.msp
let epilogue st =
  framed st (fun f _ _ -> M.Instr (M.Alui (M.Add, vsp, vsp, -4 * f)));
  framed st (fun _ _ c -> M.Instr (M.Load (M.W, lr, sp, c)));
  framed st (fun _ m _ -> M.Instr (M.Alui (M.Add, sp, sp, m)))
(* the k-th handler's record on the machine stack, above the link *)
let record c k = c + 4 + (16 * k)
(* an instruction at the offset d of the k-th handler's record *)
let at st k d (f : int -> M.instr) =
  framed st (fun _ _ c -> M.Instr (f (record c k + d)))
let c_call st f =
  emit st (M.La (lr, "ml_vsp")); ins st (M.Store (M.W, vsp, lr, 0));
  emit st (M.La (lr, f)); ins st (M.Jalr (lr, lr, 0));
  emit st (M.La (lr, "ml_vsp")); ins st (M.Load (M.W, vsp, lr, 0))
(* a binary operation's registers, the result in the second *)
let bin (st : state) f = let a = st.msp in pop st; f a st.msp
(* the integer in register d tagged *)
let tag_int st d =
  ins st (M.Alui (M.Shl, d, d, 1));
  ins st (M.Alui (M.Or, d, d, 1))

(* an operation on tagged integers: 2n+1 *)
let op (st : state) o =
  let ins = ins st and bin = bin st and tagged = tag_int st in
  let alu op d a b = ins (M.Alu (op, d, a, b))
  and alui op d a k = ins (M.Alui (op, d, a, k)) in
  let a = st.msp in
  match o with
  | Add -> bin (fun a b -> alu M.Add b a b; alui M.Add b b (-1))
  | Sub -> bin (fun a b -> alu M.Sub b a b; alui M.Add b b 1)
  | Mul ->
      bin (fun a b ->
        alui M.Add a a (-1); alui M.Sar b b 1; alu M.Mul b a b;
        alui M.Add b b 1)
  | Div | Mod ->
      bin (fun a b ->
        alui M.Sar a a 1; alui M.Sar b b 1;
        alu (if o = Div then M.Div else M.Rem) b a b;
        tagged b)
  | And -> bin (fun a b -> alu M.And b a b)
  | Or -> bin (fun a b -> alu M.Or b a b)
  | Xor -> bin (fun a b -> alu M.Xor b a b; alui M.Or b b 1)
  | Lsl ->
      bin (fun a b ->
        alui M.Add a a (-1); alui M.Sar b b 1; alu M.Shl b a b;
        alui M.Or b b 1)
  | Lsr | Asr ->
      bin (fun a b ->
        alui M.Sar b b 1;
        alu (if o = Lsr then M.Shr else M.Sar) b a b;
        alui M.Or b b 1)
  | Cmp r ->
      (* a r b, 1 or 0, then tagged *)
      bin (fun a b ->
        (match r with
         | Lt -> alu M.Slt b a b
         | Gt -> alu M.Slt b b a
         | Le -> alu M.Slt b b a; alui M.Xor b b 1
         | Ge -> alu M.Slt b a b; alui M.Xor b b 1
         | Eq -> alu M.Sub b a b; alui M.Sltu b b 1
         | Ne -> alu M.Sub b a b; alu M.Sltu b 0 b);
        tagged b)
  | Neg -> alu M.Sub a 0 a; alui M.Add a a 2
  | Lnot -> alui M.Add r13 0 (-1); alu M.Xor a a r13; alui M.Or a a 1
  | Not -> alui M.Xor a a 2
  | IsInt -> alui M.And a a 1; tagged a
  | Tag -> ins (M.Load (M.B, a, a, -4)); tagged a
  (* 2x+1 shifted by k is 2(x shifted)+1 once its low bit is set; for
   * Lsl, 2x shifted *)
  | Shift (Lsl, k) -> alui M.Add a a (-1); alui M.Shl a a k; alui M.Or a a 1
  | Shift (o, k) ->
      alui (if o = Lsr then M.Shr else M.Sar) a a k; alui M.Or a a 1

(* a block of n fields from the runtime, in r13, the stack's registers
 * kept (Opti's alloc: inline) *)
let alloc_c (st : state) tag n =
  spill st;
  st.mcargs <- max st.mcargs 2;
  emit st (M.Li (r13, Int32.of_int n));
  ins st (M.Store (M.W, r13, sp, 0));
  emit st (M.Li (r13, Int32.of_int tag));
  ins st (M.Store (M.W, r13, sp, 4));
  c_call st "ml_alloc";
  reload st

(* a call of ML: the closure in r13, the arguments in r1..rn *)
(* registers moved at once, (d, s) pairs, d a different register each:
 * first a move whose d no other move reads; when each d is read, a
 * cycle, one d kept in lr and read there *)
let rec moves (st : state) (ms : (int * int) list) =
  match List.filter (fun (d, s) -> d <> s) ms with
  | [] -> ()
  | ms -> (
      match
        List.find_opt
          (fun (d, _) -> not (List.exists (fun (_, s) -> s = d) ms)) ms
      with
      | Some (d, s) ->
          emit st (M.Mov (d, s));
          moves st (List.filter (fun (d', _) -> d' <> d) ms)
      | None ->
          let d, _ = List.hd ms in
          emit st (M.Mov (lr, d));
          moves st (List.map (fun (d', s) -> (d', if s = d then lr else s)) ms))

(* the curry functions an arity needs (the program's, its main's to
 * make: each unit says the arities it needs) *)
let arities = ref []
let curry n k = Printf.sprintf "ml_curry%d_%d" n k
let entry n lab =
  if n = 1 then lab
  else (
    if not (List.mem n !arities) then arities := n :: !arities;
    curry n 0)

(* The closure is on top and the arguments below it, in registers
 * already.
 * opti: only the values below them, which the call keeps, spilled, and
 * the closure and the arguments moved to r13 and r1..rn, not stored
 * and loaded again: two memory accesses less for each.
 * old: spill st; get st (spill_slot st st.msp) r13;
 *   for k = 1 to n do get st (spill_slot st (st.msp - k)) k done
 * Apply: a closure of arity n has ml_curry<n>_0 as its entry of one
 * argument (field 0), its code of n in field 1. Another one is given
 * the arguments in turn, those after the first kept in the spill slots
 * above the stack's, each applied to what the one before made. *)
let call (st : state) t n tail =
  if n > 10 then
    Lexer.error
      (st.mname ^ ": " ^ string_of_int n
       ^ " arguments (tiny-machine passes 10 at most)");
  for r = 1 to st.msp - n - 1 do put st r (spill_slot st r) done;
  emit st (M.Mov (r13, st.msp));
  moves st (List.init n (fun i -> (i + 1, st.msp - (i + 1))));
  st.msp <- st.msp - n - 1;
  (* the code's address in r, then a jump to it, with the link in d *)
  let go t r d =
    (match t with
     | Direct f -> emit st (M.La (r, f))
     | Indirect k -> ins st (M.Load (M.W, r, r13, 4 * k))
     | Apply -> ins st (M.Load (M.W, r, r13, 4)));
    ins st (M.Jalr (d, r, 0)) in
  let last t = if tail then (epilogue st; go t r11 0) else go t lr lr in
  (match t with
   | Apply ->
       let other = label () and over = label () in
       ins st (M.Load (M.W, lr, r13, 0));
       emit st (M.La (r11, entry n ""));
       emit st (M.Branch_to (M.Ne, lr, r11, lab other));
       last Apply;
       if not tail then emit st (M.Jump (lab over));
       emit st (M.label (lab other));
       for k = 2 to n do put st k (spill_slot st (st.msp + k)) done;
       for k = 1 to n do
         if k > 1 then get st (spill_slot st (st.msp + k)) 1;
         if k < n then go (Indirect 0) lr lr else last (Indirect 0)
       done;
       emit st (M.label (lab over))
   | _ -> last t);
  if tail then st.mdead <- true
  else begin
    reload st;
    result st
  end

(* a call of C, the runtime's: the arguments in memory *)
let call_c (st : state) f n =
  spill st;
  st.mcargs <- max st.mcargs n;
  for k = 0 to n - 1 do
    get st (spill_slot st (st.msp - k)) r13;
    ins st (M.Store (M.W, r13, sp, 4 * k))
  done;
  st.msp <- st.msp - n;
  c_call st f;
  reload st;
  result st

(* the block just made, in r13, its fields the stack's n top values;
 * or each (), the stack kept *)
let filled st n =
  for k = 0 to n - 1 do
    ins st (M.Store (M.W, st.msp - k, r13, 4 * k))
  done;
  st.msp <- st.msp - n;
  result st
let blanked st n =
  emit st (M.Li (lr, Int32.one));
  for k = 0 to n - 1 do
    ins st (M.Store (M.W, lr, r13, 4 * k))
  done;
  result st

(* a jump if the top is false, the tagged 0 (Eq), or true (Ne) *)
let branch (st : state) c l =
  let r = st.msp in
  pop st; jump st l; emit st (M.Li (r13, Int32.one));
  emit st (M.Branch_to (c, r, r13, lab l))

(* a jump if a r b, a the top and b below: one branch, a tagged
 * integer's order being the integer's *)
let branch_rel (st : state) r l =
  let a = st.msp and b = st.msp - 1 in
  pop st; pop st; jump st l;
  emit st
    (match r with
     | Eq -> M.Branch_to (M.Eq, a, b, lab l)
     | Ne -> M.Branch_to (M.Ne, a, b, lab l)
     | Lt -> M.Branch_to (M.Lt, a, b, lab l)
     | Ge -> M.Branch_to (M.Ge, a, b, lab l)
     | Gt -> M.Branch_to (M.Lt, b, a, lab l)
     | Le -> M.Branch_to (M.Ge, b, a, lab l))

(* the handler's record: sp, r12, the handler's address (call's link:
 * the j after it), the previous record *)
let try_enter (st : state) k handler =
  spill st;
  Hashtbl.replace st.mcatch_at k st.msp;
  st.mtries <- max st.mtries (k + 1);
  let set = label () in
  emit st (M.Call (lab set));
  emit st (M.Jump (lab handler));
  emit st (M.label (lab set));
  at st k 0 (fun o -> M.Store (M.W, sp, sp, o));
  at st k 4 (fun o -> M.Store (M.W, vsp, sp, o));
  at st k 8 (fun o -> M.Store (M.W, lr, sp, o));
  emit st (M.La (lr, "ml_handler"));
  ins st (M.Load (M.W, r13, lr, 0));
  at st k 12 (fun o -> M.Store (M.W, r13, sp, o));
  at st k 0 (fun o -> M.Alui (M.Add, r13, sp, o));
  ins st (M.Store (M.W, r13, lr, 0))

let try_exit st k =
  at st k 12 (fun o -> M.Load (M.W, r13, sp, o));
  emit st (M.La (lr, "ml_handler"));
  ins st (M.Store (M.W, r13, lr, 0))

(* a switch on the value on top, through a table of its labels in .data:
 * a constant constructor's number n, tagged 2n+1, is (2n+1-1)*2 bytes
 * into the table, a block's tag t 4(nconst+t) *)
let switch st nconst ls =
  let a = st.msp and t = label () and block = label () and go = label () in
  let nblock = List.length ls - nconst in
  if nconst > 0 && nblock > 0 then (
    ins st (M.Alui (M.And, r13, a, 1));
    emit st (M.Branch_to (M.Eq, r13, 0, lab block)));
  if nconst > 0 then (
    ins st (M.Alui (M.Add, a, a, -1));
    ins st (M.Alui (M.Shl, a, a, 1)));
  if nconst > 0 && nblock > 0 then (
    emit st (M.Jump (lab go));
    emit st (M.label (lab block)));
  if nblock > 0 then (
    ins st (M.Load (M.B, a, a, -4));
    ins st (M.Alui (M.Add, a, a, nconst));
    ins st (M.Alui (M.Shl, a, a, 2)));
  emit st (M.label (lab go));
  emit st (M.La (lr, lab t));
  ins st (M.Alu (M.Add, lr, lr, a));
  ins st (M.Load (M.W, lr, lr, 0));
  pop st;
  List.iter (jump st) ls;
  ins st (M.Jalr (0, lr, 0));
  st.mdead <- true;
  add_data
    (M.Layout M.Piece :: M.label (lab t)
     :: List.map (fun l -> M.Word_sym (lab l)) ls)

let instruction (st : state) (i : ir) =
  match i with
  | Label l ->
      (* the depth of the jumps to l, when there were: the code before
       * may be dead without a jump (st.mdead), or never reached, as a
       * clause's test of its constructor after a failed clause no jump
       * left (Compile's match_cases), its depth then a stale one *)
      (match Hashtbl.find_opt st.mdepth_at l with
       | Some d -> st.msp <- d
       | None -> ());
      st.mdead <- false;
      emit st (M.label (lab l))
  | Catch k ->
      st.mdead <- false;
      st.msp <- Hashtbl.find st.mcatch_at k;
      reload st;
      result st
  (* (each held count undone even in dead code: a body may never return) *)
  | Hold ->
      if not st.mdead then spill st;
      st.mheld <- st.msp :: st.mheld;
      st.mbase <- st.mbase + st.msp;
      st.msp <- 0
  | Unhold ->
      let k = List.hd st.mheld in
      st.mheld <- List.tl st.mheld;
      st.mbase <- st.mbase - k;
      if not st.mdead && k > 0 then emit st (M.Mov (k + 1, 1));
      st.msp <- k;
      if not st.mdead then reload st;
      ignore (push st)
  | _ when st.mdead -> ()
  | Imm v ->
      if low32 v <> v then
        Lexer.error
          "an integer beyond 31 bits: not on TinyCPU (a 32-bit machine)";
      emit st (M.Li (push st, Int64.to_int32 v))
  | Addr s -> emit st (M.La (push st, s))
  | Get i -> get st i (push st)
  | Set i -> put st st.msp i; pop st
  | GetG (t, g) ->
      let r = push st in
      emit st (M.La (r, t));
      ins st (M.Load (M.W, r, r, 4 * g))
  | SetG (t, g) ->
      emit st (M.La (r13, t));
      ins st (M.Store (M.W, st.msp, r13, 4 * g));
      pop st
  | Field k -> ins st (M.Load (M.W, st.msp, st.msp, 4 * k))
  | SetField k ->
      ins st (M.Store (M.W, st.msp - 1, st.msp, 4 * k));
      st.msp <- st.msp - 2
  | Alloc (tag, n) -> alloc_c st tag n; filled st n
  | Blank (tag, n) -> alloc_c st tag n; blanked st n
  | Op o -> op st o
  | Call (t, n, tail) -> call st t n tail
  | CallC (f, n) -> call_c st f n
  | Jmp l -> jump st l; emit st (M.Jump (lab l)); st.mdead <- true
  | Jz l -> branch st M.Eq l
  | Jnz l -> branch st M.Ne l
  | Jrel (r, l) -> branch_rel st r l
  | Switch (nconst, ls) -> switch st nconst ls
  | Drop -> pop st
  | Ret ->
      emit st (M.Mov (r13, st.msp));
      pop st; epilogue st; emit st M.Ret; st.mdead <- true
  | Raise ->
      emit st (M.Mov (r13, st.msp));
      emit st (M.La (lr, "ml_raise"));
      ins st (M.Jalr (0, lr, 0));
      st.mdead <- true
  | TryEnter (k, handler) -> try_enter st k handler
  | TryExit k -> try_exit st k

(* [machine lower f nparams nslots code]: f's assembly, each instruction
 * by lower: instruction(), or Opti's *)
let machine (lower : state -> ir -> unit) (name : sym) nparams nslots
    (code : ir list) : M.line list =
  let st =
    { mname = name; mslots = nslots; mlines = [];
      msp = 0; mmaxsp = 0; mbase = 0; mheld = []; mtries = 0; mcargs = 0;
      mdead = false;
      mdepth_at = Hashtbl.create 16; mcatch_at = Hashtbl.create 4 } in
  List.iter (lower st) code;
  if nparams > 10 then
    Lexer.error
      (name ^ ": " ^ string_of_int nparams
       ^ " parameters (tiny-machine passes 10 at most)");
  let f = nslots + st.mmaxsp and c = 4 * st.mcargs in
  let m = (record c st.mtries + 7) land lnot 7 in
  let store r i = M.Instr (M.Store (M.W, r, vsp, 4 * (i - f))) in
  (* a piece: tiny-lk leaves it out when nothing names its labels;
   * the frames made, the closure and the parameters in their slots *)
  [ M.Layout M.Piece; M.label name;
    M.Instr (M.Alui (M.Add, sp, sp, - m));
    M.Instr (M.Store (M.W, lr, sp, c));
    M.Instr (M.Alui (M.Add, vsp, vsp, 4 * f));
    store r13 0 ]
  @ List.init nparams (fun i -> store (i + 1) (i + 1))
  (* the other slots zeroed: the collector scans them *)
  @ List.init (max 0 (f - 1 - nparams)) (fun k -> store 0 (nparams + 1 + k))
  @ List.rev_map (fun l -> match l with Known l -> l | Framed g -> g f m c)
      st.mlines

(* ml_start called by C (the value stack's base at 0(sp)), ml_init's
 * closure slot 1, a unit (not what r13 held, which the collector would
 * scan); ml_bound_error, called by the runtime's C for an index out of
 * bounds, raises Invalid_argument "index out of bounds" (Link's
 * ml_bound_exn), as OCaml's; ml_raise: to the latest handler, the
 * exception in r13 *)
let start =
  let ldw d a off = M.Instr (M.Load (M.W, d, a, off)) in
  [ M.label "ml_start"; ldw vsp sp 0; M.Li (r13, Int32.one);
    M.La (r11, "ml_init"); M.Instr (M.Jalr (0, r11, 0));
    M.label "ml_bound_error"; M.La (r13, "ml_bound_exn");
    M.label "ml_raise"; M.La (1, "ml_handler"); ldw 1 1 0;
    ldw sp 1 0; ldw vsp 1 4; ldw 2 1 12; M.La (3, "ml_handler");
    M.Instr (M.Store (M.W, 2, 3, 0)); ldw 2 1 8;
    M.Instr (M.Jalr (0, 2, 0)) ]

(*****************************************************************************)
(* Data: static blocks *)
(*****************************************************************************)

(* a word of data: a number, a function's code, or a static block's
 * value (its first field's address) *)
type dword = DNum of M.word | DCode of sym | DVal of sym

let fields sym ws =
  M.label sym
  :: List.map (fun w ->
       match w with
       | DNum x -> M.Word x
       | DCode x -> M.Word_sym x
       | DVal x -> M.Word_sym x) ws
(* each a piece of its own, as a function is *)
let words sym ws = add_data (M.Layout M.Piece :: fields sym ws)

(* a static block, its header then its fields. Its symbol is the first
 * field's, the value itself (the assembler's expressions have no
 * sym+n) *)
let block sym hdr ws =
  add_data (M.Layout M.Piece :: M.Word hdr :: fields sym ws)

let header n tag = Int32.of_int ((n lsl 10) lor tag)
let closure_tag = 247 and string_tag = 252

(* a string: its words, the last byte the number of the others that are
 * padding, as OCaml's *)
let strings = Hashtbl.create 16
let static_string s =
  match Hashtbl.find_opt strings s with
  | Some sym -> sym
  | None ->
      let sym = !Tree.unit_name ^ ".s"
        ^ string_of_int (Hashtbl.length strings) in
      let n = (String.length s / 4) + 1 in
      let b = Bytes.make (4 * n) '\000' in
      Bytes.blit_string s 0 b 0 (String.length s);
      Bytes.set b ((4 * n) - 1) (Char.chr ((4 * n) - 1 - String.length s));
      block sym (header n string_tag)
        (List.init n (fun i ->
           let byte k = Char.code (Bytes.get b ((4 * i) + k)) in
           DNum
             (Int32.logor (Int32.shift_left (Int32.of_int (byte 3)) 24)
                (Int32.of_int (byte 0 lor (byte 1 lsl 8) lor (byte 2 lsl 16))))));
      Hashtbl.replace strings s sym;
      sym

let closure_sym lab = lab ^ ".c"
let static_closure lab n =
  let sym = closure_sym lab in
  block sym (header 2 closure_tag) [ DCode (entry n lab); DCode lab ];
  sym

(* an exception: a block with its name, compared by address; its value
 * a block [the exception; its arguments], a static one without them.
 * Its symbol names its unit, so that two units' Error are two, Stdlib's
 * alone bare (ml_exn_Failure; as mini-ml's caml_exn_). *)
let exn_sym pre u c =
  pre ^ (if u = "Stdlib" then "" else u ^ "_") ^ Tree.con_base c
let exn_id u c = exn_sym "ml_exn_" u c
let exn_const u c = exn_sym "ml_exv_" u c

(* (Int64.of_int: tiny-ml does not read literals such as 2L) *)
let tagged n = Int64.add (Int64.mul (Int64.of_int 2) (Int64.of_int n)) Int64.one
