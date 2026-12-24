(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The code generator: a module's items to the machine's instructions,
 * whole program (the modules one after the other, the library's first,
 * in one state), then the image. It reads the items Types checked: no
 * type is needed, every global name, constructor and field being
 * qualified.
 *
 * The scheme, with micro/docs/machine.md:
 * - a local is a slot of the frame, found by the words the frame has
 *   pushed (env's depth); a let pushes its value and, the body done,
 *   slides the result into its slot (SETLOCAL);
 * - a function is a closure: a code's label, then its free variables;
 *   fun a b -> e has code that takes its two arguments at once, and at
 *   the closure's field 0 code that takes one (one_by_one);
 * - a toplevel function is a static closure in the image; any other
 *   toplevel value is a slot that the module's code fills;
 * - a call pushes the arguments, the last first, then the function;
 *   then, if the function is known (a toplevel one, or a local one
 *   named) and given all its arguments, CALL its code, else one CALL
 *   an argument; in tail position, a jump;
 * - a match keeps the value in a slot and tries the cases in order,
 *   each pattern tests then loads its names; none: Match_failure;
 * - a primitive (an external) is its instructions, inline.
 *
 * dropped:
 * Against tiny-ml's back end (TinyML's Compile, Machine, Opti and
 * Link): the registers, which hold the top of tiny-ml's stack, and the
 * shadow stack of values beside the machine's; Opti's other
 * optimizations, such as erase, a capability here being passed as the
 * int 0; and separate compilation, a unit and its .tmi then tiny-lk's
 * link.
 *)

(*****************************************************************************)
(* What is emitted *)
(*****************************************************************************)

(* A word of the image: a number, an int (its word is 2n+1), up to four
 * bytes of a string, or a label's address. The int and the bytes are
 * kept apart from Num because on micro-machine micro-ml's own ints have
 * 30 bits: 2n+1 needs 31 and four bytes 32, so they are written to the
 * image byte by byte (assemble()). *)
type operand = Num of int | Int of int | Chars of string | Lab of string

type item =
  | Label of string
  | Ins of Opcode.t * operand
  | Word of operand

(* A function known where it is called: the label of its code and how
 * many arguments this code takes at once (apply). *)
type known = string * int

(* What a global name is: a slot (its label), holding a known function
 * or any value, or a primitive of the machine (its name, its arity). *)
type value = Gslot of string * known option | Gprim of string * int

(* A constructor: its tag (its rank among the constant ones, or among
 * those with arguments), its arity; for an exception, the label of its
 * identity and, if it has no argument, of its value (a static block). *)
type cinfo = { ctag : int; carity : int; cexn : string; cvalue : string }

(* A record's field: its index, the record's size. *)
type finfo = { findex : int; fsize : int }

type state = {
  mutable modname : string;
  mutable file : string;
  mutable code : item list;  (* the current function's, reversed *)
  mutable funs : item list;  (* the functions done, reversed *)
  mutable data : item list;  (* reversed *)
  mutable globals : item list;  (* the slots, reversed *)
  mutable nlabel : int;
  values : (string, value) Hashtbl.t;
  constrs : (string, cinfo) Hashtbl.t;
  fields : (string, finfo) Hashtbl.t;
  addrs : (string, int) Hashtbl.t;  (* the labels placed, by place() *)
  (* For a profile (micro-machine -profile): each function's label with
   * the toplevel name it is part of, M.f, the one being compiled
   * (current); an inner function counts as its toplevel's. *)
  mutable current : string;
  mutable names : (string * string) list;
  (* opti: the small functions made where they are called (inline()),
   * by qualified name, and the ones being made, so that none is made in
   * itself *)
  mutable inlines : (string, string list * Tree.expr) Hashtbl.t;
  mutable inlining : string list;
}

(* A local name: a slot of the frame, the argument of this rank, a free
 * variable (its field in the closure), or the function itself; and one
 * of these that holds a known function. *)
type var =
  | Vlocal of int
  | Varg of int
  | Venv of int
  | Vself
  | Vknown of known * var

(* The names in scope: the function's own (vars), then those of the
 * functions around it (outer), of which the ones used so far are
 * captured, each a field of the closure; and how many words the frame
 * has pushed (depth). *)
type env = {
  vars : (string * var) list;
  outer : (string * var) list;
  captured : (string * var) list ref;
  depth : int;
  words : int;  (* what the caller pushed: the arguments, the closure *)
}

(* An error: the file, what is wrong. *)
exception Error of string * string

let error (st : state) (msg : string) : 'a = raise (Error (st.file, msg))

(* The instructions that take their second operand from the stack, or
 * have it, when it is not 0 (machine.md). *)
let binary (op : Opcode.t) : bool =
  match op with
  | Opcode.Add | Opcode.Sub | Opcode.Mul | Opcode.Div | Opcode.Mod | Opcode.And
  | Opcode.Or | Opcode.Xor | Opcode.Lsl | Opcode.Lsr | Opcode.Asr | Opcode.Eq
  | Opcode.Ne | Opcode.Lt | Opcode.Le | Opcode.Gt | Opcode.Ge | Opcode.Call ->
      true
  | _ -> false

(* opti: CONST n; ADD is ADD n, and so on: 10% fewer instructions. *)
let emit (st : state) (op : Opcode.t) (x : int) : unit =
  match st.code with
  | Ins (Opcode.Const, o) :: rest
    when x = 0 && o <> Num 0 && binary op ->
      st.code <- Ins (op, o) :: rest
  | code -> st.code <- Ins (op, Num x) :: code

let emits (st : state) (ops : (Opcode.t * int) list) : unit =
  List.iter (fun (op, x) -> emit st op x) ops

(* A block's word k, its byte offset 4k (k = -1, its header). *)
let field (st : state) (k : int) : unit = emit st Opcode.Load (4 * k)
let setfield (st : state) (k : int) : unit = emit st Opcode.Store (4 * k)

let emit_int (st : state) (op : Opcode.t) (n : int) : unit =
  st.code <- Ins (op, Int n) :: st.code

let emit_lab (st : state) (op : Opcode.t) (l : string) : unit =
  st.code <- Ins (op, Lab l) :: st.code

let label (st : state) (l : string) : unit = st.code <- Label l :: st.code

let new_label (st : state) : string =
  st.nlabel <- st.nlabel + 1;
  "L" ^ string_of_int st.nlabel

let unit_word : int = 1

(* A frame's words above fp, as LOCAL's slots (machine.md): the
 * arguments, the last the deepest, and the closure, which the caller
 * pushed, CALL's return address and ENTER's fp. *)
let arg_slot (i : int) : int = -4 - i
let clo_slot : int = -3
let ret_slot : int = -2
let fp_slot : int = -1

(* The return of a function of n words (from the top: the closure,
 * the argument), the result on top: it takes the last one's slot,
 * the frame and the others are dropped. *)
let return (st : state) (n : int) : unit =
  emits st [ (Opcode.Setlocal, -2 - n); (Opcode.Leave, 0); (Opcode.Ret, n - 1) ]

(* The call of the closure on top, its argument under it: CALL jumps
 * to the closure's code, its field 0. *)
let call (st : state) : unit =
  emit st Opcode.Dup 0;
  field st 0;
  emit st Opcode.Call 0

(* Two words of the image's header (assemble): sp at the innermost
 * handler, 0 if none, and the exception raised, until its handler
 * pushes it. At fixed addresses, so that a module compiled in u-IX
 * reaches them as the image does. *)
let trap_word : int = 20
let exn_word : int = 24

(* A handler pushed: its code's address, fp, and the handler under it;
 * it is the innermost, three words at the top. *)
let push_trap (st : state) (handler : string) : unit =
  emit_lab st Opcode.Const handler;
  emits st
    [ (Opcode.Fp, 0); (Opcode.Global, trap_word); (Opcode.Sp, 0);
      (Opcode.Setglobal, trap_word) ]

(* The exception on top raised: the stack cut back to the innermost
 * handler, which is popped, its fp restored, and its code jumped to. *)
let raise_ : (Opcode.t * int) list =
  [ (Opcode.Setglobal, exn_word); (Opcode.Global, trap_word);
    (Opcode.Setsp, 0); (Opcode.Setglobal, trap_word); (Opcode.Setfp, 0);
    (Opcode.Jumpi, 0) ]

(* A block's tag, from its address: the low byte of the word under it.
 * Blocks are laid out as machine.md says, and the machine itself knows
 * nothing of them. *)
let header_tag : (Opcode.t * int) list =
  [ (Opcode.Load, -4); (Opcode.Const, 0xff); (Opcode.And, 0) ]

(* The toplevel's. *)
let nowhere () : env =
  { vars = []; outer = []; captured = ref []; depth = 0; words = 2 }

let push (env : env) : env = { env with depth = env.depth + 1 }
let pushn (env : env) (n : int) : env = { env with depth = env.depth + n }

(*****************************************************************************)
(* Data *)
(*****************************************************************************)

let header (size : int) (tag : int) : int = (size * 1024) + tag

(* A static block: its header, then its words; its label the first's. *)
let block (st : state) (tag : int) (words : operand list) : string =
  let l = new_label st in
  st.data <- Label l :: Word (Num (header (List.length words) tag)) :: st.data;
  List.iter (fun w -> st.data <- Word w :: st.data) words;
  l

let string_words (s : string) : operand list =
  let n = String.length s in
  let rec words (i : int) : operand list =
    if i >= n then []
    else Chars (String.sub s i (min 4 (n - i))) :: words (i + 4)
  in
  Int n :: words 0

let string_block (st : state) (s : string) : string =
  block st 252 (string_words s)

(*****************************************************************************)
(* Names *)
(*****************************************************************************)

(* A global name, qualified by Types.
 * opti: tables, not lists: a module names hundreds of values, and
 * Stdlib's, its operators among them, were the last of the list. The
 * boot runs 22% fewer instructions. *)
let lookup (st : state) (l : (string, 'a) Hashtbl.t) (name : string)
    (what : string) : 'a =
  try Hashtbl.find l name
  with Not_found -> error st ("unbound " ^ what ^ " " ^ name)

let global_value (st : state) (name : string) : value =
  lookup st st.values name "value"

let constr (st : state) (c : string) : cinfo =
  match c with
  | "false" | "()" | "[]" -> { ctag = 0; carity = 0; cexn = ""; cvalue = "" }
  | "true" -> { ctag = 1; carity = 0; cexn = ""; cvalue = "" }
  | "::" -> { ctag = 0; carity = 2; cexn = ""; cvalue = "" }
  | _ -> lookup st st.constrs c "constructor"

(*****************************************************************************)
(* Patterns *)
(*****************************************************************************)

(* Where a part of the value matched is: a slot, then fields. *)
type access = { aslot : int; apath : int list }

let load (st : state) (a : access) : unit =
  emit st Opcode.Local a.aslot;
  List.iter (fun i -> field st i) a.apath

let sub (a : access) (i : int) : access = { a with apath = a.apath @ [ i ] }

let field_of (st : state) (f : string) : finfo = lookup st st.fields f "field"

(* The parts of the value that p's own patterns match, each with its
 * field's index: an exception's arguments come after its identity. *)
let parts (st : state) (p : Tree.pat) : (int * Tree.pat) list =
  match p with
  | Tree.Pconstr (c, ps) ->
      let first = if (constr st c).cexn <> "" then 1 else 0 in
      List.mapi (fun i p -> (first + i, p)) ps
  | Tree.Ptuple ps -> List.mapi (fun i p -> (i, p)) ps
  | _ -> []

(* The code that goes to fail unless the value at a matches p; it binds
 * nothing (bindings: below). *)
let rec test (st : state) (p : Tree.pat) (a : access) (fail : string) : unit =
  (match p with
  | Tree.Pany | Tree.Pvar _ | Tree.Ptuple _ | Tree.Ptyped _ -> ()
  | Tree.Pint n -> compare_to st a n fail
  | Tree.Pchar n -> compare_to st a n fail
  | Tree.Pstring s ->
      emit_lab st Opcode.Const (string_block st s);
      load st a;
      call_global st "Stdlib.=";
      emits st [ (Opcode.Const, 1); (Opcode.Asr, 0) ];
      emit_lab st Opcode.Jumpz fail
  | Tree.Pconstr (c, _) ->
      let ci = constr st c in
      if ci.cexn <> "" then begin
        load st a;
        field st 0;
        emit_lab st Opcode.Const ci.cexn;
        emit st Opcode.Eq 0;
        emit_lab st Opcode.Jumpz fail
      end
      else if ci.carity = 0 then compare_to st a ci.ctag fail
      else begin
        load st a;
        emits st [ (Opcode.Const, 1); (Opcode.And, 0) ];
        emit_lab st Opcode.Jumpnz fail;
        load st a;
        emits st header_tag;
        emit st Opcode.Const ci.ctag;
        emit st Opcode.Eq 0;
        emit_lab st Opcode.Jumpz fail
      end
  | Tree.Por (p1, p2) ->
      let alt = new_label st and ok = new_label st in
      test st p1 a alt;
      emit_lab st Opcode.Jump ok;
      label st alt;
      test st p2 a fail;
      label st ok);
  List.iter (fun (i, p) -> test st p (sub a i) fail) (parts st p)

and compare_to (st : state) (a : access) (n : int) (fail : string) : unit =
  load st a;
  emit_int st Opcode.Const n;
  emit st Opcode.Eq 0;
  emit_lab st Opcode.Jumpz fail

(* The call of a toplevel function, its arguments pushed. *)
and call_global (st : state) (name : string) : unit =
  match global_value st name with
  | Gslot (l, Some (code, _)) ->
      emit_lab st Opcode.Global l;
      emit_lab st Opcode.Call code
  | _ -> error st (name ^ " is not a function")

(* The names p binds, each with where its value is. *)
let rec bindings (st : state) (p : Tree.pat) (a : access)
    : (string * access) list =
  match p with
  | Tree.Pvar x -> [ (x, a) ]
  | _ ->
      List.concat
        (List.map (fun (i, p) -> bindings st p (sub a i)) (parts st p))

(*****************************************************************************)
(* The primitives *)
(*****************************************************************************)

(* What a word on the stack is to u-ML: a value (a block's address, or
 * an int n as 2n+1), or what the machine computes with, n itself or
 * 2n; Nothing for an instruction that pushes no word. *)
type word = Value | N | N2 | Nothing

(* The primitives: the words their instructions want as arguments (a
 * Value is untagged to them, untag()), the instructions, the word these
 * leave (made a value again, tag()). So a + b is A + 2b, and a * b is
 * 2a * b with its low bit set. A comparison leaves the machine's 0 or
 * 1, which cond() jumps on.
 *
 * makeref and alloc have no instructions here: prim() makes them. *)
let prims : (string * (word list * (Opcode.t * int) list * word)) list =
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
    ("identity", ([ Value ], [], Value));
    ("magic", ([ Value ], [], Value));
    ("raise", ([ Value ], raise_, Value));
    (* blocks; a string's bytes are after its length's word *)
    ("makeref", ([ Value ], [], Value));
    ("alloc", ([ Value; Value ], [], Value));
    ("isint", ([ Value ], [ (Opcode.Const, 1); (Opcode.And, 0) ], N));
    ("tag", ([ Value ], header_tag, N));
    ("size",
     ([ Value ], [ (Opcode.Load, -4); (Opcode.Const, 10); (Opcode.Lsr, 0) ],
      N));
    ("field0", ([ Value ], [ (Opcode.Load, 0) ], Value));
    ("setfield0", ([ Value; Value ], [ (Opcode.Store, 0) ], Nothing));
    ("getidx", ([ Value; N ], [ (Opcode.Loadx, 0) ], Value));
    ("setidx", ([ Value; N; Value ], [ (Opcode.Storex, 0) ], Nothing));
    ("getbyte", ([ Value; N ], [ (Opcode.Loadb, 4) ], N));
    ("setbyte", ([ Value; N; N ], [ (Opcode.Storeb, 4) ], Nothing));
    ("fill", ([ Value; N; N; N ], [ (Opcode.Fill, 4) ], Nothing));
    ("cmp", ([ Value; Value; N ], [ (Opcode.Cmp, 4) ], N));
    (* Mem's, on addresses; pokeb's byte is at an index from 0, which
     * push_prim() pushes first *)
    ("peek", ([ N ], [ (Opcode.Load, 0) ], N));
    ("poke", ([ N; N ], [ (Opcode.Store, 0) ], Nothing));
    ("peekb", ([ N ], [ (Opcode.Const, 0); (Opcode.Loadb, 0) ], N));
    ("pokeb", ([ N; N ], [ (Opcode.Storeb, 0) ], Nothing));
    ("blit", ([ N; N; N ], [ (Opcode.Blit, 0) ], Nothing));
    ("obj", ([ N ], [], Value));
    ("addr", ([ Value ], [], N));
    ("sp", ([ Value ], [ (Opcode.Pop, 1); (Opcode.Sp, 0) ], N));
    (* Mem.switch: the stack left for the one at its sp, the argument,
     * which the same switch left: fp and the innermost handler kept on
     * the stack left, the word of the exception raised the scratch (no
     * exception is on its way here); the result is the stack left's sp,
     * on the stack taken *)
    ("switch",
     ([ N ],
      [ (Opcode.Fp, 0); (Opcode.Global, trap_word); (Opcode.Sp, 0);
        (Opcode.Setglobal, exn_word); (Opcode.Sp, 0); (Opcode.Load, 8);
        (Opcode.Setsp, 0); (Opcode.Setglobal, trap_word); (Opcode.Setfp, 0);
        (Opcode.Pop, 1); (Opcode.Global, exn_word) ],
      N));
    ("io", ([ N; N; N; N ], [ (Opcode.Io, 0) ], N)) ]

(* A value on top made the word w. *)
let untag (st : state) (w : word) : unit =
  match w with
  | N -> emits st [ (Opcode.Const, 1); (Opcode.Asr, 0) ]
  | N2 -> emits st [ (Opcode.Const, 1); (Opcode.Sub, 0) ]
  | Value | Nothing -> ()

(* The word w on top made a value; Nothing, () pushed. *)
let tag (st : state) (w : word) : unit =
  match w with
  | N ->
      emits st
        [ (Opcode.Const, 1); (Opcode.Lsl, 0); (Opcode.Const, 1);
          (Opcode.Or, 0) ]
  | N2 -> emits st [ (Opcode.Const, 1); (Opcode.Or, 0) ]
  | Value -> ()
  | Nothing -> emit st Opcode.Const unit_word

(* Four more words of the header (assemble, finish): the collector, a
 * closure of an int (the bytes wanted), set by the kernel's Heap; hp,
 * where the next block goes, and hl, the end of the range it goes in;
 * the address of allocate's code. *)
let collector_word : int = 8
let hp_word : int = 28
let hl_word : int = 32
let allocate_word : int = 36

(* The code that allocates, one for the image, called with the bytes of
 * a block (an int, so that the collector sees no other word), which it
 * drops: hp is moved past them, so the block ends at hp. When that
 * passes hl, the collector is called, which makes room or stops the
 * machine, and the bytes are asked again. The values the block will
 * hold are on the stack, so the collector sees them. *)
let allocate (st : state) : unit =
  let full = new_label st in
  label st "allocate";
  (* the bytes are under CALL's return address, and hp *)
  emits st
    [ (Opcode.Global, hp_word); (Opcode.Sp, 0); (Opcode.Load, 8);
      (Opcode.Asr, 1); (Opcode.Add, 0); (Opcode.Dup, 0);
      (Opcode.Setglobal, hp_word); (Opcode.Global, hl_word); (Opcode.Gt, 0) ];
  emit_lab st Opcode.Jumpnz full;
  emit st Opcode.Ret 1;
  label st full;
  emits st
    [ (Opcode.Sp, 0); (Opcode.Load, 4); (Opcode.Global, collector_word) ];
  call st;
  emit st Opcode.Pop 1;
  emit_lab st Opcode.Jump "allocate"

(* The call of allocate, the block's bytes, an int, on top; then the
 * block's end. *)
let bump : (Opcode.t * int) list =
  [ (Opcode.Global, allocate_word); (Opcode.Call, 0);
    (Opcode.Global, hp_word) ]

(* A block of the n values in the slots from d, the first its field 0;
 * the block left in slot d. *)
let alloc (st : state) (d : int) (n : int) (tag : int) : unit =
  emit_int st Opcode.Const (4 * (n + 1));
  emits st bump;
  emits st
    [ (Opcode.Dup, 0); (Opcode.Const, header n tag);
      (Opcode.Store, -4 * (n + 1)) ];
  for i = 0 to n - 1 do
    emits st
      [ (Opcode.Dup, 0); (Opcode.Local, d + i); (Opcode.Store, 4 * (i - n)) ]
  done;
  if n > 0 then emits st [ (Opcode.Sub, 4 * n); (Opcode.Setlocal, d) ];
  if n > 1 then emit st Opcode.Pop (n - 1)

(* A primitive's row in prims. *)
let prim_row (st : state) (p : string)
    : word list * (Opcode.t * int) list * word =
  try List.assoc p prims with Not_found -> error st ("no primitive " ^ p)

(* The primitive p, its arguments pushed from the slot d, the first
 * deepest, each the word it wants; its value left on the stack. *)
let prim (st : state) (d : int) (p : string) : unit =
  match p with
  | "makeref" -> alloc st d 1 0
  (* alloc bytes header: a block, its fields not set (Stdlib). The
   * header is untagged only after bump, which may call the collector. *)
  | "alloc" ->
      emit st Opcode.Local d;
      emits st bump;
      emit st Opcode.Local d;
      untag st N;
      emits st [ (Opcode.Sub, 0); (Opcode.Dup, 0); (Opcode.Local, d + 1) ];
      untag st N;
      emits st
        [ (Opcode.Store, 0); (Opcode.Add, 4); (Opcode.Setlocal, d);
          (Opcode.Pop, 1) ]
  | _ ->
      let _, ops, result = prim_row st p in
      emits st ops;
      tag st result

let rec arity (t : Tree.ty) : int =
  match t with Tree.Tyarrow (_, r) -> 1 + arity r | _ -> 0

(*****************************************************************************)
(* Expressions *)
(*****************************************************************************)

(* The local x, None for a global. A name of a function around this one
 * is captured the first time it is met: the closure's next field. So
 * the closure's fields are known once its code is compiled, without a
 * pass for the free variables (as Lua's compiler does). *)
let find_var (x : string) (env : env) : var option =
  let v =
    match List.assoc_opt x env.vars with
    | None -> List.assoc_opt x !(env.captured)
    | v -> v
  in
  match v with
  | None when List.mem_assoc x env.outer ->
      let field = Venv (List.length !(env.captured) + 1) in
      let v =
        match List.assoc x env.outer with
        | Vknown (k, _) -> Vknown (k, field)
        | _ -> field
      in
      env.captured := !(env.captured) @ [ (x, v) ];
      Some v
  | v -> v

(* The function e names, when it is known. *)
let known (st : state) (env : env) (e : Tree.expr) : known option =
  match e with
  | Tree.Var x -> (
      match find_var x env with
      | Some (Vknown (k, _)) -> Some k
      | Some _ -> None
      | None -> (
          match global_value st x with Gslot (_, k) -> k | Gprim _ -> None))
  | _ -> None

(* The parameters of the function e, all it has before its body. *)
let rec params (e : Tree.expr) : string list * Tree.expr =
  match e with
  | Tree.Fun (x, _, b) ->
      let xs, body = params b in
      (x :: xs, body)
  | _ -> ([], e)

(* The primitive e calls with all its arguments, and these. *)
let full_prim (st : state) (env : env) (e : Tree.expr)
    : (string * Tree.expr list) option =
  match e with
  | Tree.Apply (Tree.Var x, es) when find_var x env = None -> (
      match global_value st x with
      | Gprim (p, n) when n = List.length es -> Some (p, es)
      | _ -> None)
  | _ -> None

(* fun _e1 ... _en -> p _e1 ... _en: a primitive as a value *)
let rec eta (x : string) (n : int) (i : int) (args : Tree.expr list)
    : Tree.expr =
  if i > n then Tree.Apply (Tree.Var x, List.rev args)
  else
    let a = "_e" ^ string_of_int i in
    Tree.Fun (a, None, eta x n (i + 1) (Tree.Var a :: args))

let rec expr (st : state) (env : env) (e : Tree.expr) (tail : bool) : unit =
  match e with
  | Tree.Int n -> emit_int st Opcode.Const n
  | Tree.Char n -> emit_int st Opcode.Const n
  | Tree.String s -> emit_lab st Opcode.Const (string_block st s)
  | Tree.Var x -> var st env x
  | Tree.Constr (c, es) -> construct st env c es
  | Tree.Apply (f, args) -> apply st env f args tail
  | Tree.Fun (x, _, b) ->
      let code = new_label st in
      make_closure st env code (lambda st env [] [ x ] b code)
  | Tree.Annot (e, _) -> expr st env e tail  (* none: Types removed them *)
  | Tree.Let (bs, body) ->
      let d = env.depth in
      let vars =
        List.mapi (fun i (x, e) -> (x, bound st (pushn env i) "" e)) bs
      in
      let n = List.length bs in
      let vars = List.rev vars @ env.vars in
      expr st { env with vars; depth = d + n } body tail;
      slide st d (n - 1)
  | Tree.Letrec (f, e, body) ->
      let d = env.depth in
      let vars = (f, bound st env f e) :: env.vars in
      expr st { env with vars; depth = d + 1 } body tail;
      slide st d 0
  | Tree.Match (e, cs, ln) ->
      expr st env e false;
      cases st (push env) env.depth cs tail (fun () ->
          let raise_it = Tree.Var "Stdlib.match_failure_" in
          let where = [ Tree.String st.file; Tree.Int ln ] in
          expr st (push env) (Tree.Apply (raise_it, where)) false)
  | Tree.Try (e, cs, _) ->
      let handler = new_label st and fin = new_label st in
      let d = env.depth in
      push_trap st handler;
      expr st (pushn env 3) e false;
      (* the handler popped, the result in its first slot *)
      emits st [ (Opcode.Local, d + 2); (Opcode.Setglobal, trap_word) ];
      slide st d 2;
      emit_lab st Opcode.Jump fin;
      label st handler;
      emit st Opcode.Global exn_word;
      cases st (push env) d cs tail (fun () ->
          emit st Opcode.Local d;
          emits st raise_);
      label st fin
  | Tree.If (c, a, b) ->
      let other = new_label st and fin = new_label st in
      cond st env c false other;
      expr st env a tail;
      emit_lab st Opcode.Jump fin;
      label st other;
      expr st env b tail;
      label st fin
  | Tree.Seq (a, b) ->
      expr st env a false;
      emit st Opcode.Pop 1;
      expr st env b tail
  | Tree.Tuple es ->
      push_all st env es;
      alloc st env.depth (List.length es) 0
  | Tree.Record fs ->
      let size = (field_of st (fst (List.hd fs))).fsize in
      let sorted =
        List.sort
          (fun (a, _) (b, _) ->
            compare (field_of st a).findex (field_of st b).findex)
          fs
      in
      if List.length fs <> size then error st "a record with fields missing";
      push_all st env (List.map snd sorted);
      alloc st env.depth size 0
  | Tree.With (r, fs) ->
      let size = (field_of st (fst (List.hd fs))).fsize in
      let t = env.depth in
      expr st env r false;
      for i = 0 to size - 1 do
        let env = pushn env (1 + i) in
        match List.filter (fun (f, _) -> (field_of st f).findex = i) fs with
        | (_, e) :: _ -> expr st env e false
        | [] ->
            emit st Opcode.Local t;
            field st i
      done;
      alloc st (t + 1) size 0;
      emit st Opcode.Setlocal t
  | Tree.Field (r, f) ->
      expr st env r false;
      field st (field_of st f).findex
  | Tree.Setfield (r, f, v) ->
      expr st env r false;
      expr st (push env) v false;
      setfield st (field_of st f).findex;
      emit st Opcode.Const unit_word
  | Tree.While (c, body) ->
      let loop = new_label st and fin = new_label st in
      label st loop;
      cond st env c false fin;
      expr st env body false;
      emit st Opcode.Pop 1;
      emit_lab st Opcode.Jump loop;
      label st fin;
      emit st Opcode.Const unit_word
  | Tree.For (x, a, b, body) ->
      let loop = new_label st and fin = new_label st in
      let d = env.depth in
      expr st env a false;
      expr st (push env) b false;
      label st loop;
      emits st [ (Opcode.Local, d); (Opcode.Local, d + 1) ];
      emit st Opcode.Gt 0;
      emit_lab st Opcode.Jumpnz fin;
      let vars = (x, Vlocal d) :: env.vars in
      expr st { env with vars; depth = d + 2 } body false;
      emits st [ (Opcode.Pop, 1); (Opcode.Local, d); (Opcode.Const, 2) ];
      emit st Opcode.Add 0;
      emit st Opcode.Setlocal d;
      emit_lab st Opcode.Jump loop;
      label st fin;
      emits st [ (Opcode.Pop, 2); (Opcode.Const, unit_word) ]

(* The values of es pushed, each a word deeper. *)
and push_all (st : state) (env : env) (es : Tree.expr list) : unit =
  List.iteri (fun i e -> expr st (pushn env i) e false) es

(* The result on top, the n words under it and the slot d's word
 * dropped: the result in slot d. *)
and slide (st : state) (d : int) (n : int) : unit =
  emit st Opcode.Setlocal d;
  if n > 0 then emit st Opcode.Pop n

and var (st : state) (env : env) (x : string) : unit =
  let rec load (v : var) : unit =
    match v with
    | Vlocal k -> emit st Opcode.Local k
    | Varg i -> emit st Opcode.Local (arg_slot i)
    | Venv i ->
        emit st Opcode.Local clo_slot;
        field st i
    | Vself -> emit st Opcode.Local clo_slot
    | Vknown (_, v) -> load v
  in
  match find_var x env with
  | Some v -> load v
  | None -> (
      match global_value st x with
      | Gslot (l, _) -> emit_lab st Opcode.Global l
      | Gprim (_, n) -> expr st env (eta x n 1 []) false)

and construct (st : state) (env : env) (c : string) (es : Tree.expr list)
    : unit =
  let ci = constr st c in
  if ci.cexn <> "" then
    if es = [] then emit_lab st Opcode.Const ci.cvalue
    else begin
      emit_lab st Opcode.Const ci.cexn;
      push_all st (push env) es;
      alloc st env.depth (ci.carity + 1) 0
    end
  else if ci.carity = 0 then emit_int st Opcode.Const ci.ctag
  else begin
    push_all st env es;
    alloc st env.depth ci.carity ci.ctag
  end

and apply (st : state) (env : env) (f : Tree.expr) (args : Tree.expr list)
    (tail : bool) : unit =
  let n = List.length args in
  match f with
  | Tree.Var x
    when Hashtbl.mem st.inlines x && not (List.mem x st.inlining)
         && List.length (fst (Hashtbl.find st.inlines x)) = n ->
      inline st env x args tail
  | _ -> called st env f args tail

(* opti: a small function made where it is called, as tiny-ml's inline:
 * its body under a let of its parameters, bound to the arguments the
 * last first, as a call evaluates them. Its names are its parameters
 * and globals, qualified, so the caller's locals cannot take them.
 * Web.wp "OCaml" ran 282 M instructions, 262 M with it. *)
and inline (st : state) (env : env) (x : string) (args : Tree.expr list)
    (tail : bool) : unit =
  let xs, body = Hashtbl.find st.inlines x in
  st.inlining <- x :: st.inlining;
  let pairs = List.rev (List.map2 (fun p a -> (p, a)) xs args) in
  (* opti: when the arguments are all locals of the caller, none is
   * copied: each parameter names its argument's slot (Stdlib.compare's
   * is_string_ a). *)
  let alias ((p, a) : string * Tree.expr) : (string * var) list =
    match a with
    | Tree.Var y -> (
        match List.assoc_opt y env.vars with Some v -> [ (p, v) ] | None -> [])
    | _ -> []
  in
  let aliases = List.concat (List.map alias pairs) in
  if List.length aliases = List.length pairs then
    expr st { env with vars = aliases @ env.vars } body tail
  else expr st env (Tree.Let (pairs, body)) tail;
  st.inlining <- List.tl st.inlining

and called (st : state) (env : env) (f : Tree.expr) (args : Tree.expr list)
    (tail : bool) : unit =
  let n = List.length args in
  match full_prim st env (Tree.Apply (f, args)) with
  | Some (p, es) ->
      push_prim st env p es;
      prim st env.depth p
  | None -> (
      push_all st env (List.rev args);
      expr st (pushn env n) f false;
      match known st env f with
      | Some (code, k) when k = n && tail ->
          replace_frame st env (n + 1);
          emit_lab st Opcode.Jump code
      | Some (code, k) when k <= n ->
          emit_lab st Opcode.Call code;
          calls st (pushn env (n - k)) (n - k) tail
      | _ -> calls st env n tail)

(* A primitive's arguments pushed, each made the word it wants. *)
and push_prim (st : state) (env : env) (p : string) (es : Tree.expr list)
    : unit =
  let env =
    if p = "pokeb" then begin
      emit st Opcode.Const 0;
      push env
    end
    else env
  in
  let words, _, _ = prim_row st p in
  let later = ref [] in
  List.iteri
    (fun i e ->
      expr st (pushn env i) e false;
      let rest = List.filteri (fun j _ -> j > i) es in
      let w = List.nth words i in
      if List.for_all (simple st env) rest then untag st w
      else if w <> Value then later := (i, w) :: !later)
    es;
  (* An argument under a later one that may call is untagged in its
   * slot once all are pushed: the collector must see only values. *)
  List.iter
    (fun (i, w) ->
      emit st Opcode.Local (env.depth + i);
      untag st w;
      emit st Opcode.Setlocal (env.depth + i))
    !later

(* An expression that neither calls nor allocates. *)
and simple (st : state) (env : env) (e : Tree.expr) : bool =
  match e with
  | Tree.Int _ | Tree.Char _ -> true
  | Tree.Field (e, _) -> simple st env e
  | Tree.Var x -> (
      match find_var x env with
      | Some _ -> true
      | None -> (
          match global_value st x with
          | Gslot _ -> true
          | Gprim _ -> false))
  | _ -> false

(* The code that jumps to l when c is on (true or false), else goes on.
 * A comparison jumps on the machine's 0 or 1, never made a bool; so do
 * not, and an if of them, && and || (the parser's ifs of true and
 * false). Any other bool is made the word 0 or 1. *)
and cond (st : state) (env : env) (c : Tree.expr) (on : bool) (l : string)
    : unit =
  let jump () : unit =
    emit_lab st (if on then Opcode.Jumpnz else Opcode.Jumpz) l
  in
  match c with
  | Tree.Constr (b, []) when b = "true" || b = "false" ->
      if (b = "true") = on then emit_lab st Opcode.Jump l
  | Tree.If (a, b, e) ->
      let other = new_label st and fin = new_label st in
      cond st env a false other;
      cond st env b on l;
      emit_lab st Opcode.Jump fin;
      label st other;
      cond st env e on l;
      label st fin
  | c -> (
      match full_prim st env c with
      | Some ("not", es) -> cond st env (List.hd es) (not on) l
      | Some (p, es) ->
          let _, ops, w = prim_row st p in
          push_prim st env p es;
          emits st ops;
          if w = Value then untag st N;
          jump ()
      | None ->
          expr st env c false;
          untag st N;
          jump ())

(* n calls of the closure on top, an argument each, the last a tail call
 * if tail: the callee's code jumped to, its closure under the return
 * address (SP; LOAD 4). *)
and calls (st : state) (env : env) (n : int) (tail : bool) : unit =
  for i = 1 to n do
    if tail && i = n then begin
      replace_frame st env 2;
      emits st [ (Opcode.Sp, 0); (Opcode.Load, 4) ];
      field st 0;
      emit st Opcode.Jumpi 0
    end
    else call st
  done

(* A tail call: the callee takes the caller's place. Its m words, on
 * top, go where the caller's n were, the deepest in the deepest's slot,
 * then the return address, on top; fp is the caller's caller's. *)
and replace_frame (st : state) (env : env) (m : int) : unit =
  let n = env.words in
  let deepest = -2 - n in
  if m <= n then begin
    if m < n then
      emits st
        [ (Opcode.Local, ret_slot); (Opcode.Setlocal, deepest + m) ];
    for i = 1 to m do emit st Opcode.Setlocal (deepest + m - i) done;
    emit st Opcode.Leave 0;
    if m < n then emit st Opcode.Pop (n - m)
  end
  else begin
    (* they go over the return address and fp, kept first above them,
     * with the new sp *)
    emits st [ (Opcode.Local, ret_slot); (Opcode.Fp, 0) ];
    if m - n > 1 then emit st Opcode.Sub (4 * (m - n - 1));
    emit st Opcode.Local fp_slot;
    for i = 0 to m do
      emits st
        [ (Opcode.Local, env.depth + i); (Opcode.Setlocal, deepest + i) ]
    done;
    emits st [ (Opcode.Setfp, 0); (Opcode.Setsp, 0) ]
  end

(* The value of e pushed, for a name: what the name is. self is the name
 * itself when e, a function, is recursive. *)
and bound (st : state) (env : env) (self : string) (e : Tree.expr) : var =
  let slot = Vlocal env.depth in
  match e with
  | Tree.Fun _ ->
      let xs, body = params e in
      let k = (new_label st, List.length xs) in
      let me = if self = "" then [] else [ (self, Vknown (k, Vself)) ] in
      let free = lambda st env me xs body (fst k) in
      make_closure st env (one_by_one st k "_f" [ ("_f", Vknown (k, Vself)) ])
        free;
      Vknown (k, slot)
  | _ ->
      expr st env e false;
      slot

(* The code at field 0 of a known function's closure, which takes one
 * argument as any closure's: its own code, or when this takes more, fun
 * _e1 ... _en -> f _e1 ... _en, f being the name of the function
 * there. *)
and one_by_one (st : state) ((code, n) : known) (f : string)
    (me : (string * var) list) : string =
  if n = 1 then code
  else begin
    let l = new_label st in
    (match eta f n 1 [] with
     | Tree.Fun (x, _, b) -> ignore (lambda st (nowhere ()) me [ x ] b l)
     | _ -> ());
    l
  end

(* A closure pushed: its code, then the variables free in it. *)
and make_closure (st : state) (env : env) (code : string) (free : string list)
    : unit =
  emit_lab st Opcode.Const code;
  List.iteri (fun i y -> var st (pushn env (i + 1)) y) free;
  alloc st env.depth (List.length free + 1) 247

(* The code of a function of the parameters xs, compiled apart, at the
 * label code; me, its own name, if any. The names it captured of those
 * around it, in their fields' order. *)
and lambda (st : state) (around : env) (me : (string * var) list)
    (xs : string list) (body : Tree.expr) (code : string) : string list =
  let saved = st.code in
  st.code <- [ Label code ];
  st.names <- (code, st.current) :: st.names;
  emit st Opcode.Enter 0;
  let vars = List.rev (List.mapi (fun i x -> (x, Varg i)) xs) @ me in
  let captured = ref [] in
  let words = List.length xs + 1 in
  let outer = around.vars @ around.outer in
  expr st { vars; outer; captured; depth = 0; words } body true;
  return st words;
  st.funs <- st.code @ st.funs;
  st.code <- saved;
  List.map fst !captured

(* The cases of a match or a handler: the value in slot s, on top. *)
and cases (st : state) (env : env) (s : int) (cs : Tree.case list) (tail : bool)
    (failure : unit -> unit) : unit =
  let fin = new_label st in
  List.iter
    (fun (c : Tree.case) ->
      let next = new_label st in
      let a = { aslot = s; apath = [] } in
      test st c.cpat a next;
      let bs = bindings st c.cpat a in
      List.iter (fun (_, a) -> load st a) bs;
      let k = List.length bs in
      let vars = List.mapi (fun i (x, _) -> (x, Vlocal (s + 1 + i))) bs in
      let vars = List.rev vars @ env.vars in
      let cenv = { env with vars; depth = s + 1 + k } in
      (match c.cguard with
       | Some g ->
           let ok = new_label st in
           cond st cenv g true ok;
           if k > 0 then emit st Opcode.Pop k;
           emit_lab st Opcode.Jump next;
           label st ok
       | None -> ());
      expr st cenv c.cbody tail;
      slide st s k;
      emit_lab st Opcode.Jump fin;
      label st next)
    cs;
  failure ();
  label st fin

(*****************************************************************************)
(* Toplevel *)
(*****************************************************************************)

let register_type (st : state) (d : Tree.tydef) : unit =
  match d.tkind with
  | Tree.Variant cs ->
      let consts = List.filter (fun (_, args) -> args = []) cs in
      let blocks = List.filter (fun (_, args) -> args <> []) cs in
      let add (i : int) ((c, args) : string * Tree.ty list) : unit =
        Hashtbl.replace st.constrs (st.modname ^ "." ^ c)
          { ctag = i; carity = List.length args; cexn = ""; cvalue = "" }
      in
      List.iteri add consts;
      List.iteri add blocks
  | Tree.Recordty fs ->
      let n = List.length fs in
      List.iteri
        (fun i (f, _, _) ->
          Hashtbl.replace st.fields (st.modname ^ "." ^ f)
            { findex = i; fsize = n })
        fs
  | Tree.Alias _ -> ()

let register_exn (st : state) (c : string) (args : Tree.ty list) : unit =
  let name = if st.modname = "Stdlib" then c else st.modname ^ "." ^ c in
  let id = string_block st name in
  let value = if args = [] then block st 0 [ Lab id ] else "" in
  Hashtbl.replace st.constrs (st.modname ^ "." ^ c)
    { ctag = 0; carity = List.length args; cexn = id; cvalue = value }

let is_fun (e : Tree.expr) : bool =
  match e with Tree.Fun _ -> true | _ -> false

(* A toplevel function: a static closure, its slot holding it. *)
let static_fun (st : state) (x : string) (f : Tree.expr) (l : string)
    (k : known) : unit =
  let name = st.modname ^ "." ^ x in
  st.current <- name;
  let xs, body = params f in
  ignore (lambda st (nowhere ()) [] xs body (fst k));
  let clo = block st 247 [ Lab (one_by_one st k name []) ] in
  st.globals <- Word (Lab clo) :: Label l :: st.globals

(* opti: inline()'s functions, as tiny-ml's but smaller: a body of 8
 * nodes at most (Heap.get, String.length, incr). tiny-ml's 35 made the
 * boot image 45% bigger and the boot 18% slower, compiling all that
 * code; 8 makes it 4% bigger and 2% faster. A function, a match or a
 * handler in a body counts as too many (a match's failure would say
 * the caller's file). *)
let rec nodes (e : Tree.expr) : int =
  let sum (l : Tree.expr list) : int = List.fold_left (fun n e -> n + nodes e) 1 l in
  match e with
  | Tree.Int _ | Tree.Char _ | Tree.String _ | Tree.Var _ -> 1
  | Tree.Constr (_, es) -> sum es
  | Tree.Tuple es -> sum es
  | Tree.Apply (f, es) -> sum (f :: es)
  | Tree.Let (bs, b) -> sum (b :: List.map snd bs)
  | Tree.If (a, b, c) -> sum [ a; b; c ]
  | Tree.Seq (a, b) -> sum [ a; b ]
  | Tree.While (a, b) -> sum [ a; b ]
  | Tree.For (_, a, b, c) -> sum [ a; b; c ]
  | Tree.Record fs -> sum (List.map snd fs)
  | Tree.With (e, fs) -> sum (e :: List.map snd fs)
  | Tree.Field (e, _) -> sum [ e ]
  | Tree.Setfield (e, _, v) -> sum [ e; v ]
  | Tree.Annot (e, _) -> nodes e
  | _ -> 1000

(* e ends by raising: an error's path, rarely run, which made where it
 * is called would only make the callers bigger (tiny-ml's raises) *)
let rec raises (e : Tree.expr) : bool =
  match e with
  | Tree.Apply (Tree.Var f, _) ->
      List.mem f [ "Stdlib.raise"; "Stdlib.failwith"; "Stdlib.invalid_arg" ]
  | Tree.Seq (_, b) -> raises b
  | Tree.Let (_, b) -> raises b
  | Tree.Annot (e, _) -> raises e
  | _ -> false

(* A body's nodes for inline(): a check that raises, if c then raise ...
 * else e, counts as e alone, so that String.get, Bytes.set and
 * Array.get are inlined. opti: Web.wp "OCaml" 2.9% fewer instructions,
 * speed.sh's session 1.2%; the boot image 1.4% bigger, the boot 0.7%
 * slower. The call was not most of String.get's cost: its check is. *)
let cost (e : Tree.expr) : int =
  match e with
  | Tree.If (_, a, b) when raises a -> nodes b
  | Tree.If (_, a, b) when raises b -> nodes a
  | _ -> nodes e

let item (st : state) (it : Tree.item) : unit =
  let env = nowhere () in
  (* A name defined again: a body inlined from then on would call the
   * new one where its function calls the old, so none is inlined any
   * more (the toplevel's phrases; the system's modules define each
   * name once). *)
  let define (x : string) (v : value) : unit =
    if Hashtbl.mem st.values (st.modname ^ "." ^ x) then st.inlines <- Hashtbl.create 16;
    Hashtbl.replace st.values (st.modname ^ "." ^ x) v
  in
  match it with
  | Tree.Itype ds -> List.iter (register_type st) ds
  | Tree.Iexn (c, args) -> register_exn st c args
  | Tree.Iext (x, t, p) ->
      define x (Gprim (p, arity t))
  | Tree.Ilet (r, bs, _) when List.for_all (fun (_, e) -> is_fun e) bs ->
      let fresh =
        List.for_all (fun (x, _) -> not (Hashtbl.mem st.values (st.modname ^ "." ^ x))) bs
      in
      let slots =
        List.map
          (fun (x, f) ->
            let k = (new_label st, List.length (fst (params f))) in
            (x, f, new_label st, k))
          bs
      in
      (* without rec, a body sees the name as defined before, if it was
       * (let h x = h x * 2); a new name is defined first, for the
       * calls the compiler makes (Stdlib.match_failure_ in Stdlib) *)
      let early (x, _, _, _) =
        r || not (Hashtbl.mem st.values (st.modname ^ "." ^ x)) in
      let late = List.filter (fun s -> not (early s)) slots in
      List.iter (fun (x, _, l, k) -> define x (Gslot (l, Some k)))
        (List.filter early slots);
      List.iter (fun (x, f, l, k) -> static_fun st x f l k) slots;
      List.iter (fun (x, _, l, k) -> define x (Gslot (l, Some k))) late;
      List.iter
        (fun (x, f) ->
          let xs, body = params f in
          if fresh && not r && cost body <= 8 && not (raises body) then
            Hashtbl.replace st.inlines (st.modname ^ "." ^ x) (xs, body))
        bs
  | Tree.Ilet (_, bs, _) ->
      List.iter
        (fun (x, e) ->
          st.current <- st.modname ^ "." ^ x;
          expr st env e false;
          if x = "_" then emit st Opcode.Pop 1
          else begin
            let l = new_label st in
            st.globals <- Word (Num unit_word) :: Label l :: st.globals;
            emit_lab st Opcode.Setglobal l;
            define x (Gslot (l, None))
          end)
        bs

let create () : state =
  { modname = ""; file = ""; code = []; funs = []; data = [];
    globals = []; nlabel = 0; values = Hashtbl.create 1024; constrs = Hashtbl.create 1024;
    fields = Hashtbl.create 1024;
    addrs = Hashtbl.create 1024; current = ""; names = [];
    inlines = Hashtbl.create 256; inlining = [] }

(* A state apart from st, which stays as it is, without the module m, to
 * load it again. No function is inlined any more: another module's body
 * would call the new m where its function calls the old. *)
let without (st : state) (m : string) : state =
  { st with values = Types.drop m st.values; constrs = Types.drop m st.constrs;
    fields = Types.drop m st.fields; inlines = Hashtbl.create 256 }

(* compile_module st file name items *)
let compile_module (st : state) (file : string) (modname : string)
    (items : Tree.item list) : unit =
  st.file <- file;
  st.modname <- modname;
  List.iter (item st) items

(* The whole program's items: its code (main first), then its data,
 * then its globals' slots, between the labels globals and globals_end:
 * the collector's roots. It runs under a handler of last resort: an
 * exception no handler of the program catches is said by
 * Stdlib.uncaught_, which exits. Its fp is the handler's own sp, so that the program's local 0
 * is right above it. *)
let finish (st : state) : item list =
  let uncaught = new_label st in
  emits st [ (Opcode.Const, 0); (Opcode.Halt, 0) ];
  label st uncaught;
  emit st Opcode.Global exn_word;
  call_global st "Stdlib.uncaught_";
  emits st [ (Opcode.Const, 2); (Opcode.Halt, 0) ];
  allocate st;
  let code = List.rev st.code in
  st.code <- [ Label "main" ];
  (* hl is the machine's limit, and the collector, until the kernel's,
   * says the memory is out *)
  List.iter (fun x -> emit st Opcode.Const x) [ 1; 2; 0; 0 ];
  emits st [ (Opcode.Io, 0); (Opcode.Setglobal, hl_word) ];
  (match global_value st "Stdlib.out_of_memory_" with
   | Gslot (l, _) -> emit_lab st Opcode.Global l
   | Gprim _ -> ());
  emit st Opcode.Setglobal collector_word;
  push_trap st uncaught;
  emits st [ (Opcode.Sp, 0); (Opcode.Setfp, 0) ];
  List.rev st.code @ code @ List.rev st.funs @ List.rev st.data
  @ (Label "globals" :: List.rev st.globals) @ [ Label "globals_end" ]

(* Separate loading, for the loader (Load): link st gives the items
 * compiled since the last link, as a module to load: its code, its
 * initialization a function of unit whose closure is at the first
 * label returned, then its globals' slots, between the two others.
 * place st at items: their bytes, to be written at the address at, the
 * labels of the modules placed before resolved. *)
let link (st : state) : item list * string * string * string =
  let init = new_label st and gl = new_label st and gl_end = new_label st in
  emit_int st Opcode.Const 0;
  return st 2;
  let clo = block st 247 [ Lab init ] in
  st.names <- (init, st.modname ^ ".(init)") :: st.names;
  let items =
    (Label init :: Ins (Opcode.Enter, Num 0) :: List.rev st.code)
    @ List.rev st.funs @ List.rev st.data
    @ (Label gl :: List.rev st.globals) @ [ Label gl_end ]
  in
  st.code <- [];
  st.funs <- [];
  st.data <- [];
  st.globals <- [];
  (items, clo, gl, gl_end)

(*****************************************************************************)
(* The image *)
(*****************************************************************************)

(* An instruction is a word: its opcode in the low 8 bits, its operand
 * in the 23 above, signed. An operand that does not fit, and a label's
 * (an address of the code area, high in memory), comes in an EXT's
 * word first, its top 8 bits, the instruction's then its low 23
 * (machine.md). Int n is the word 2n+1. *)
let fits (o : operand) : bool =
  match o with
  | Num n -> n >= -0x400000 && n < 0x400000
  | Int n -> n >= -0x200000 && n < 0x200000
  | _ -> false

let size_of (i : item) : int =
  match i with
  | Label _ -> 0
  | Ins (_, o) -> if fits o then 4 else 8
  | Word _ -> 4

let add_byte (b : Buffer.t) (n : int) : unit =
  Buffer.add_char b (Char.chr (n land 0xff))

(* A word w, its low byte first; w a 30-bit int sign-extended on
 * micro-machine, so asr, not lsr, gives its top byte. *)
let add_word (b : Buffer.t) (w : int) : unit =
  for k = 0 to 3 do add_byte b (w asr (8 * k)) done

(* The labels of items placed from the address at, in addrs; the
 * address after them. *)
let place_labels (addrs : (string, int) Hashtbl.t) (at : int)
    (items : item list) : int =
  List.fold_left
    (fun at i ->
      (match i with Label l -> Hashtbl.replace addrs l at | _ -> ());
      at + size_of i)
    at items

(* The items' bytes, their labels' addresses in addrs. *)
let write (addrs : (string, int) Hashtbl.t) (b : Buffer.t) (items : item list)
    : unit =
  let operand (o : operand) : unit =
    match o with
    | Num n -> add_word b n
    | Lab l -> add_word b (Hashtbl.find addrs l)
    | Int n ->
        add_byte b ((n * 2) + 1);
        for k = 1 to 3 do add_byte b (n asr ((8 * k) - 1)) done
    | Chars s ->
        for k = 0 to 3 do
          add_byte b (if k < String.length s then Char.code s.[k] else 0)
        done
  in
  (* the word of an opcode and 23 bits *)
  let ins (op : Opcode.t) (x : int) : unit =
    add_byte b (Opcode.code op);
    for k = 0 to 2 do add_byte b (x asr (8 * k)) done
  in
  List.iter
    (fun i ->
      match i with
      | Label _ -> ()
      | Ins (op, o) ->
          (* the operand's top bits, and the word; an Int's 2n+1 has
           * 31 bits, more than micro-machine's ints *)
          let hi, n =
            match o with
            | Num n -> (n asr 23, n)
            | Lab l -> (Hashtbl.find addrs l asr 23, Hashtbl.find addrs l)
            | Int n -> (n asr 22, (n * 2) + 1)
            | Chars _ -> failwith "Compile.write"
          in
          if fits o then ins op n
          else begin
            ins Opcode.Ext hi;
            ins op (n land 0x7fffff)
          end
      | Word o -> operand o)
    items

(* The image's bytes: its header (micro/docs/machine.md: its size,
 * where it starts, collector_word, where its globals start and end,
 * trap_word, exn_word, hp_word, the image's end, hl_word, set by
 * finish's code, and allocate_word), then its items, their labels
 * replaced by their addresses. *)
let assemble (items : item list) : string =
  let addrs = Hashtbl.create 1024 in
  let size = place_labels addrs 40 items in
  let b = Buffer.create size in
  let label (l : string) : int = try Hashtbl.find addrs l with Not_found -> 0 in
  List.iter (add_word b)
    [ size; label "main"; 0; label "globals"; label "globals_end"; 0; 0;
      size; 0; label "allocate" ];
  write addrs b items;
  Buffer.contents b

(* The items' size in bytes. *)
let size (items : item list) : int =
  List.fold_left (fun n i -> n + size_of i) 0 items

(* A label's address, once placed. *)
let address (st : state) (l : string) : int = Hashtbl.find st.addrs l

let place (st : state) (at : int) (items : item list) : string =
  ignore (place_labels st.addrs at items);
  let b = Buffer.create 4096 in
  write st.addrs b items;
  Buffer.contents b

(* The functions placed since the last call, each with its code's
 * address, for a profile (the loader's; micro-ml -map has an image's).
 * A label not placed, of a module whose compilation failed, is left
 * out. *)
let placed_names (st : state) : (int * string) list =
  let placed = List.filter (fun (lab, _) -> Hashtbl.mem st.addrs lab) st.names in
  st.names <- [];
  List.map (fun (lab, n) -> (Hashtbl.find st.addrs lab, n)) placed

(* global st name: the address of the slot of the toplevel name
 * (qualified, "M.x"), once placed. *)
let global (st : state) (name : string) : int =
  match Hashtbl.find st.values name with
  | Gslot (l, _) -> address st l
  | Gprim _ -> raise Not_found
