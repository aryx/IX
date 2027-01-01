(*s: micro/compiler/Prims.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The code generator's primitives (Compile): an external is its
 * instructions, inline, each argument made the word it wants; and the
 * code that allocates a block.
 *)

(*****************************************************************************)
(* The primitives *)
(*****************************************************************************)

(*s: type [[Prims.word]] *)
(* What a word on the stack is to u-ML. *)
type word =
  | Value  (* a value: a block's address, or an int n as 2n+1 *)
  | N  (* the number n itself *)
  | N2  (* its double, 2n: the int without its low bit *)
  | Nothing  (* no word, for an instruction that pushes none *)
(*e: type [[Prims.word]] *)

(*s: constant [[Prims.prims]] *)
(* The primitives: the words their instructions want as arguments (a
 * Value is untagged to them, untag()), the instructions, the word these
 * leave (made a value again, tag()). So a + b is A + 2b, and a * b is
 * 2a * b with its low bit set. A comparison leaves the machine's 0 or
 * 1, which cond() jumps on.
 *
 * makeref and alloc have no instructions here: prim() makes them. *)
let prims : (string * (word list * (Opcode.t * int) list * word)) list =
  (*s: [[Prims.prims]] arithmetic *)
  [ ("add", ([ Value; N2 ], [ (Opcode.Add, 0) ], Value));
    ("sub", ([ Value; N2 ], [ (Opcode.Sub, 0) ], Value));
    ("mul", ([ N2; N ], [ (Opcode.Mul, 0) ], N2));
    ("div", ([ N; N ], [ (Opcode.Div, 0) ], N));
    ("mod", ([ N2; N2 ], [ (Opcode.Mod, 0) ], N2));
    (* -(2n+1) + 2 *)
    ("neg",
     ([ Value ], [ (Opcode.Neg, 0); (Opcode.Const, 2); (Opcode.Add, 0) ],
      Value));
    ("land", ([ Value; Value ], [ (Opcode.And, 0) ], Value));
    ("lor", ([ Value; Value ], [ (Opcode.Or, 0) ], Value));
    ("lxor", ([ Value; Value ], [ (Opcode.Xor, 0) ], N2));
    ("lsl", ([ N2; N ], [ (Opcode.Lsl, 0) ], N2));
    (* (the low bit is one of n's, or the tag: set in any case) *)
    ("lsr", ([ Value; N ], [ (Opcode.Lsr, 0) ], N2));
    ("asr", ([ Value; N ], [ (Opcode.Asr, 0) ], N2));
    ("eq", ([ Value; Value ], [ (Opcode.Eq, 0) ], N));
    ("ne", ([ Value; Value ], [ (Opcode.Ne, 0) ], N));
    ("lt", ([ Value; Value ], [ (Opcode.Lt, 0) ], N));
    ("le", ([ Value; Value ], [ (Opcode.Le, 0) ], N));
    ("gt", ([ Value; Value ], [ (Opcode.Gt, 0) ], N));
    ("ge", ([ Value; Value ], [ (Opcode.Ge, 0) ], N));
    (* 4 - 3 is 1, 4 - 1 is 3 *)
    ("not",
     ([ Value ], [ (Opcode.Neg, 0); (Opcode.Const, 4); (Opcode.Add, 0) ],
      Value));
  (*e: [[Prims.prims]] arithmetic *)
    (*s: [[Prims.prims]] identity and raise *)
    ("identity", ([ Value ], [], Value));
    ("magic", ([ Value ], [], Value));
    ("raise", ([ Value ], Emit.raise_code, Value));
    (*e: [[Prims.prims]] identity and raise *)
    (*s: [[Prims.prims]] blocks *)
    (* blocks; a string's bytes are after its length's word *)
    ("makeref", ([ Value ], [], Value));
    ("alloc", ([ Value; Value ], [], Value));
    ("isint", ([ Value ], [ (Opcode.Const, 1); (Opcode.And, 0) ], N));
    ("tag", ([ Value ], Emit.header_tag, N));
    ("size",
     ([ Value ], [ (Opcode.Load, -4); (Opcode.Const, 10); (Opcode.Lsr, 0) ],
      N));
    ("field0", ([ Value ], [ (Opcode.Load, 0) ], Value));
    ("setfield0", ([ Value; Value ], [ (Opcode.Store, 0) ], Nothing));
    ("getidx", ([ Value; N ], [ (Opcode.Loadx, 0) ], Value));
    ("setidx", ([ Value; N; Value ], [ (Opcode.Storex, 0) ], Nothing));
    ("getbyte", ([ Value; N ], [ (Opcode.Loadb, 4) ], N));
    ("setbyte", ([ Value; N; N ], [ (Opcode.Storeb, 4) ], Nothing));
    (*e: [[Prims.prims]] blocks *)
    (*s: [[Prims.prims]] memory by address *)
    (* Mem's, on addresses; pokeb's byte is at an index from 0, which
     * push_prim() pushes first *)
    ("peek", ([ N ], [ (Opcode.Load, 0) ], N));
    ("poke", ([ N; N ], [ (Opcode.Store, 0) ], Nothing));
    ("peekb", ([ N ], [ (Opcode.Const, 0); (Opcode.Loadb, 0) ], N));
    ("pokeb", ([ N; N ], [ (Opcode.Storeb, 0) ], Nothing));
    ("obj", ([ N ], [], Value));
    ("addr", ([ Value ], [], N));
    ("sp", ([ Value ], [ (Opcode.Pop, 1); (Opcode.Sp, 0) ], N));
    (*e: [[Prims.prims]] memory by address *)
    (*s: [[Prims.prims]] stacks and traps *)
    (* Mem.switch: the stack left for the one at its sp, the argument,
     * which the same switch left: fp and the innermost handler kept on
     * the stack left, the word of the exception raised the scratch (no
     * exception is on its way here); the result is the stack left's sp,
     * on the stack taken *)
    ("switch",
     ([ N ],
      [ (Opcode.Fp, 0); (Opcode.Global, Emit.trap_word); (Opcode.Sp, 0);
        (Opcode.Setglobal, Emit.exn_word); (Opcode.Sp, 0); (Opcode.Load, 8);
        (Opcode.Setsp, 0); (Opcode.Setglobal, Emit.trap_word);
        (Opcode.Setfp, 0);
        (Opcode.Pop, 1); (Opcode.Global, Emit.exn_word) ],
      N));
    (* a trap's handler (Mem.set_handler) ended: its frame dropped, then
     * the three words of the trap, the code interrupted going on *)
    ("resume", ([ Value ], [ (Opcode.Leave, 0); (Opcode.Ret, 2) ], Value));
    (*e: [[Prims.prims]] stacks and traps *)
    ("io", ([ N; N; N; N ], Emit.device, N)) ]
(*e: constant [[Prims.prims]] *)

(*s: functions [[Prims]] untag and tag *)
(* A value on top made the word w. opti: the word n that tag() just made
 * a value is taken back as it was, by no instruction: a byte copied by
 * LOADB then STOREB, say. *)
let untag (st : Emit.state) (w : word) : unit =
  match (w, st.code) with
  | N, Ins (Opcode.Or, Num 1) :: Ins (Opcode.Lsl, Num 1) :: rest ->
      st.code <- rest
  | N, _ -> Emit.emits st [ (Opcode.Const, 1); (Opcode.Asr, 0) ]
  | N2, _ -> Emit.emits st [ (Opcode.Const, 1); (Opcode.Sub, 0) ]
  | (Value | Nothing), _ -> ()

(* The word w on top made a value; Nothing, () pushed. *)
let tag (st : Emit.state) (w : word) : unit =
  match w with
  | N ->
      Emit.emits st
        [ (Opcode.Const, 1); (Opcode.Lsl, 0); (Opcode.Const, 1);
          (Opcode.Or, 0) ]
  | N2 -> Emit.emits st [ (Opcode.Const, 1); (Opcode.Or, 0) ]
  | Value -> ()
  | Nothing -> Emit.emit st Opcode.Const Emit.unit_word
(*e: functions [[Prims]] untag and tag *)

(*s: constants [[Prims]] words of the header *)
(* Four more words of the header (assemble, finish): the collector, a
 * closure of an int (the bytes wanted), set by the kernel's Heap; hp,
 * where the next block goes, and hl, the end of the range it goes in;
 * the address of allocate's code. *)
let collector_word : int = 8
let hp_word : int = 28
let hl_word : int = 32
let allocate_word : int = 36
(*e: constants [[Prims]] words of the header *)

(*s: function [[Prims.allocate]] *)
(* The code that allocates, one for the image, called with the bytes of
 * a block (an int, so that the collector sees no other word), which it
 * drops: hp is moved past them, so the block ends at hp. When that
 * passes hl, the collector is called, which makes room or stops the
 * machine, and the bytes are asked again. The values the block will
 * hold are on the stack, so the collector sees them. *)
let allocate (st : Emit.state) : unit =
  let full = Emit.new_label st in
  Emit.label st "allocate";
  (* the bytes are under CALL's return address, and hp *)
  Emit.emits st
    [ (Opcode.Global, hp_word); (Opcode.Sp, 0); (Opcode.Load, 8);
      (Opcode.Asr, 1); (Opcode.Add, 0); (Opcode.Dup, 0);
      (Opcode.Setglobal, hp_word); (Opcode.Global, hl_word); (Opcode.Gt, 0) ];
  Emit.emit_lab st Opcode.Jumpnz full;
  Emit.emit st Opcode.Ret 1;
  Emit.label st full;
  Emit.emits st
    [ (Opcode.Sp, 0); (Opcode.Load, 4); (Opcode.Global, collector_word) ];
  Emit.call st;
  Emit.emit st Opcode.Pop 1;
  Emit.emit_lab st Opcode.Jump "allocate"
(*e: function [[Prims.allocate]] *)

(*s: constant [[Prims.bump]] *)
(* The call of allocate, the block's bytes, an int, on top; then the
 * block's end. *)
let bump : (Opcode.t * int) list =
  [ (Opcode.Global, allocate_word); (Opcode.Call, 0);
    (Opcode.Global, hp_word) ]
(*e: constant [[Prims.bump]] *)

(*s: function [[Prims.alloc]] *)
(* A block of the n values in the slots from d, the first its field 0;
 * the block left in slot d. *)
let alloc (st : Emit.state) (d : int) (n : int) (tag : int) : unit =
  Emit.emit_int st Opcode.Const (4 * (n + 1));
  Emit.emits st bump;
  Emit.emits st
    [ (Opcode.Dup, 0); (Opcode.Const, Emit.header n tag);
      (Opcode.Store, -4 * (n + 1)) ];
  for i = 0 to n - 1 do
    Emit.emits st
      [ (Opcode.Dup, 0); (Opcode.Local, d + i); (Opcode.Store, 4 * (i - n)) ]
  done;
  if n > 0 then Emit.emits st [ (Opcode.Sub, 4 * n); (Opcode.Setlocal, d) ];
  if n > 1 then Emit.emit st Opcode.Pop (n - 1)
(*e: function [[Prims.alloc]] *)

(*s: function [[Prims.prim_row]] *)
(* A primitive's row in prims. *)
let prim_row (st : Emit.state) (p : string)
    : word list * (Opcode.t * int) list * word =
  try List.assoc p prims with Not_found -> Emit.error st ("no primitive " ^ p)
(*e: function [[Prims.prim_row]] *)

(*s: function [[Prims.prim]] *)
(* The primitive p, its arguments pushed from the slot d, the first
 * deepest, each the word it wants; its value left on the stack. *)
let prim (st : Emit.state) (d : int) (p : string) : unit =
  match p with
  | "makeref" -> alloc st d 1 0
  (* alloc bytes header: a block, its fields not set (Stdlib). The
   * header is untagged only after bump, which may call the collector. *)
  | "alloc" ->
      Emit.emit st Opcode.Local d;
      Emit.emits st bump;
      Emit.emit st Opcode.Local d;
      untag st N;
      Emit.emits st [ (Opcode.Sub, 0); (Opcode.Dup, 0); (Opcode.Local, d + 1) ];
      untag st N;
      Emit.emits st
        [ (Opcode.Store, 0); (Opcode.Add, 4); (Opcode.Setlocal, d);
          (Opcode.Pop, 1) ]
  | _ ->
      let _, ops, result = prim_row st p in
      Emit.emits st ops;
      tag st result
(*e: function [[Prims.prim]] *)

(*s: function [[Prims.arity]] *)
let rec arity (t : Tree.ty) : int =
  match t with Tree.Tyarrow (_, r) -> 1 + arity r | _ -> 0
(*e: function [[Prims.arity]] *)
(*e: micro/compiler/Prims.ml *)
