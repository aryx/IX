(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Compile.mli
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

(* What a global name is: a slot (its label), or a primitive of the
 * machine (its name, its arity). *)
type value = Gslot of string | Gprim of string * int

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
  mutable values : (string * value) list;
  mutable constrs : (string * cinfo) list;
  mutable fields : (string * finfo) list;
  addrs : (string, int) Hashtbl.t;  (* the labels placed, by place() *)
  known : (string, string) Hashtbl.t;
      (* a toplevel function's slot, and its code's label *)
}

(* A local name: a slot of the frame, the argument, a free variable (its
 * field in the closure), or the function itself, its code's label. *)
type var = Vlocal of int | Varg | Venv of int | Vself of string

(* The names in scope: the function's own (vars), then those of the
 * functions around it (outer), of which the ones used so far are
 * captured, each a field of the closure; and how many words the frame
 * has pushed. *)
type env = {
  vars : (string * var) list;
  outer : string list;
  captured : (string * var) list ref;
  depth : int;
}

exception Error of string * string

let error (st : state) (msg : string) : 'a = raise (Error (st.file, msg))

let emit (st : state) (op : Opcode.t) (x : int) : unit =
  st.code <- Ins (op, Num x) :: st.code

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
 * argument and the closure, which the caller pushed, CALL's return
 * address and ENTER's fp. *)
let arg_slot : int = -4
let clo_slot : int = -3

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

(* A global name, qualified by Types. *)
let lookup (st : state) (l : (string * 'a) list) (name : string) (what : string)
    : 'a =
  try List.assoc name l
  with Not_found -> error st ("unbound " ^ what ^ " " ^ name)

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

(* The code that goes to fail unless the value at a matches p; it binds
 * nothing (bindings: below). *)
let rec test (st : state) (p : Tree.pat) (a : access) (fail : string) : unit =
  match p with
  | Tree.Pany | Tree.Pvar _ -> ()
  | Tree.Ptyped (p, _) -> test st p a fail
  | Tree.Pint n -> compare_to st a n fail
  | Tree.Pchar n -> compare_to st a n fail
  | Tree.Pstring s ->
      emit_lab st Opcode.Const (string_block st s);
      load st a;
      emit_lab st Opcode.Global (global_slot st "Stdlib.=");
      call st;
      call st;
      emits st [ (Opcode.Const, 1); (Opcode.Asr, 0) ];
      emit_lab st Opcode.Jumpz fail
  | Tree.Pconstr (c, ps) ->
      let ci = constr st c in
      if ci.cexn <> "" then begin
        load st a;
        field st 0;
        emit_lab st Opcode.Const ci.cexn;
        emit st Opcode.Eq 0;
        emit_lab st Opcode.Jumpz fail;
        test_args st ps a 1 fail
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
        emit_lab st Opcode.Jumpz fail;
        test_args st ps a 0 fail
      end
  | Tree.Ptuple ps -> List.iteri (fun i p -> test st p (sub a i) fail) ps
  | Tree.Precord fs ->
      List.iter (fun (f, p) -> test st p (sub a (field_of st f).findex) fail) fs
  | Tree.Por (p1, p2) ->
      let alt = new_label st and ok = new_label st in
      test st p1 a alt;
      emit_lab st Opcode.Jump ok;
      label st alt;
      test st p2 a fail;
      label st ok

and compare_to (st : state) (a : access) (n : int) (fail : string) : unit =
  load st a;
  emit_int st Opcode.Const n;
  emit st Opcode.Eq 0;
  emit_lab st Opcode.Jumpz fail

and test_args (st : state) (ps : Tree.pat list) (a : access)
    (first : int) (fail : string) : unit =
  List.iteri (fun i p -> test st p (sub a (first + i)) fail) ps

and global_slot (st : state) (name : string) : string =
  match lookup st st.values name "value" with
  | Gslot l -> l
  | Gprim _ -> error st (name ^ " is a primitive")

(* The names p binds, each with where its value is. *)
let rec bindings (st : state) (p : Tree.pat) (a : access)
    : (string * access) list =
  match p with
  | Tree.Pvar x -> [ (x, a) ]
  | Tree.Ptyped (p, _) -> bindings st p a
  | Tree.Pconstr (c, ps) ->
      let ci = constr st c in
      let first = if ci.cexn <> "" then 1 else 0 in
      List.concat
        (List.mapi
           (fun i p -> bindings st p (sub a (first + i))) ps)
  | Tree.Ptuple ps ->
      List.concat (List.mapi (fun i p -> bindings st p (sub a i)) ps)
  | Tree.Precord fs ->
      List.concat
        (List.map
           (fun (f, p) -> bindings st p (sub a (field_of st f).findex)) fs)
  | Tree.Por _ | Tree.Pany | Tree.Pint _ | Tree.Pchar _ | Tree.Pstring _ -> []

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
 * a block (an int, so that the collector sees no other word): hp
 * moved past them, the block's header's address returned. When they
 * pass hl, the collector is called first, which makes room or stops
 * the machine. The values the block will hold are on the stack, so the
 * collector sees them. *)
let allocate (st : state) : unit =
  let ok = new_label st in
  (* called by CALL, not as a closure: the bytes are fp + 8 *)
  let hp_plus_bytes : (Opcode.t * int) list =
    [ (Opcode.Global, hp_word); (Opcode.Local, clo_slot); (Opcode.Const, 1);
      (Opcode.Asr, 0); (Opcode.Add, 0) ]
  in
  label st "allocate";
  emit st Opcode.Enter 0;
  emits st hp_plus_bytes;
  emits st [ (Opcode.Global, hl_word); (Opcode.Gt, 0) ];
  emit_lab st Opcode.Jumpz ok;
  emits st [ (Opcode.Local, clo_slot); (Opcode.Global, collector_word) ];
  call st;
  emit st Opcode.Pop 1;
  label st ok;
  emit st Opcode.Global hp_word;
  emits st hp_plus_bytes;
  emit st Opcode.Setglobal hp_word;
  return st 1

(* The call of allocate, the block's bytes, an int, on top. *)
let bump : (Opcode.t * int) list =
  [ (Opcode.Global, allocate_word); (Opcode.Call, 0) ]

(* A block of the n values in the slots from d, the first its field 0;
 * the block left in slot d. *)
let alloc (st : state) (d : int) (n : int) (tag : int) : unit =
  emit_int st Opcode.Const (4 * (n + 1));
  emits st bump;
  emits st
    [ (Opcode.Dup, 0); (Opcode.Const, header n tag); (Opcode.Store, 0) ];
  for i = 0 to n - 1 do
    emits st
      [ (Opcode.Dup, 0); (Opcode.Local, d + i); (Opcode.Store, 4 * (i + 1)) ]
  done;
  emits st [ (Opcode.Const, 4); (Opcode.Add, 0) ];
  if n > 0 then emit st Opcode.Setlocal d;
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
  (* alloc bytes header: a block, its fields not set (Stdlib.mli). The
   * header is untagged only after bump, which may call the collector. *)
  | "alloc" ->
      emit st Opcode.Local d;
      emits st bump;
      emits st [ (Opcode.Dup, 0); (Opcode.Local, d + 1) ];
      untag st N;
      emits st
        [ (Opcode.Store, 0); (Opcode.Const, 4); (Opcode.Add, 0);
          (Opcode.Setlocal, d); (Opcode.Pop, 1) ]
  | _ ->
      let _, ops, result = prim_row st p in
      emits st ops;
      tag st result

let rec arity (t : Tree.ty) : int =
  match t with Tree.Tyarrow (_, r) -> 1 + arity r | _ -> 0

(*****************************************************************************)
(* Expressions *)
(*****************************************************************************)

let rec find (x : string) (vars : (string * var) list) : var option =
  match vars with
  | [] -> None
  | (y, v) :: rest -> if x = y then Some v else find x rest

(* The local x, None for a global. A name of a function around this one
 * is captured the first time it is met: the closure's next field. So
 * the closure's fields are known once its code is compiled, without a
 * pass for the free variables (as Lua's compiler does). *)
let find_var (x : string) (env : env) : var option =
  match find x (env.vars @ !(env.captured)) with
  | None when List.mem x env.outer ->
      let v = Venv (List.length !(env.captured) + 1) in
      env.captured := !(env.captured) @ [ (x, v) ];
      Some v
  | v -> v

(* The primitive e calls with all its arguments, and these. *)
let full_prim (st : state) (env : env) (e : Tree.expr)
    : (string * Tree.expr list) option =
  match e with
  | Tree.Apply (Tree.Var x, es) when find_var x env = None -> (
      match lookup st st.values x "value" with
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
  | Tree.Fun _ -> ignore (closure st env "" e [])
  | Tree.Annot (e, _) -> expr st env e tail
  | Tree.Let (false, bs, body) ->
      let d = env.depth in
      push_all st env (List.map snd bs);
      let vars = List.mapi (fun i (x, _) -> (x, Vlocal (d + i))) bs in
      let n = List.length bs in
      let vars = List.rev vars @ env.vars in
      expr st { env with vars; depth = d + n } body tail;
      slide st d (n - 1)
  | Tree.Let (true, bs, body) -> let_rec st env bs body tail
  | Tree.Match (e, cs, ln) ->
      expr st env e false;
      cases st (push env) env.depth cs tail (fun () ->
          match_failure st (env.depth + 1) ln)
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
  | Tree.For (x, a, up, b, body) ->
      let loop = new_label st and fin = new_label st in
      let d = env.depth in
      expr st env a false;
      expr st (push env) b false;
      label st loop;
      emits st [ (Opcode.Local, d); (Opcode.Local, d + 1) ];
      emit st (if up then Opcode.Gt else Opcode.Lt) 0;
      emit_lab st Opcode.Jumpnz fin;
      let vars = (x, Vlocal d) :: env.vars in
      expr st { env with vars; depth = d + 2 } body false;
      emits st [ (Opcode.Pop, 1); (Opcode.Local, d); (Opcode.Const, 2) ];
      emit st (if up then Opcode.Add else Opcode.Sub) 0;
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
  match find_var x env with
  | Some (Vlocal k) -> emit st Opcode.Local k
  | Some Varg -> emit st Opcode.Local arg_slot
  | Some (Venv i) ->
      emit st Opcode.Local clo_slot;
      field st i
  | Some (Vself _) -> emit st Opcode.Local clo_slot
  | None -> (
      match lookup st st.values x "value" with
      | Gslot l -> emit_lab st Opcode.Global l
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
  let p, code = callee st env f in
  match p with
  | Some (p, n) when List.length args >= n ->
      let now = List.filteri (fun i _ -> i < n) args in
      let later = List.filteri (fun i _ -> i >= n) args in
      if later = [] then begin
        push_prim st env p now;
        prim st env.depth p
      end
      else begin
        push_all st env (List.rev later);
        push_prim st (pushn env (List.length later)) p now;
        prim st (env.depth + List.length later) p;
        calls st (List.length later) tail None
      end
  | _ ->
      push_all st env (List.rev args);
      expr st (pushn env (List.length args)) f false;
      calls st (List.length args) tail code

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
  | Tree.Annot (e, _) -> simple st env e
  | Tree.Field (e, _) -> simple st env e
  | Tree.Var x -> (
      match find_var x env with
      | Some _ -> true
      | None -> (
          match lookup st st.values x "value" with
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
  match strip c with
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

(* n calls, the last a tail call if tail: the callee takes the
 * caller's place, its argument and closure in their slots, the frame
 * dropped by LEAVE, and the code jumped to with the return address
 * on top, the closure under it (SP; LOAD 4). *)
and calls (st : state) (n : int) (tail : bool) (code : string option)
    : unit =
  for i = 1 to n do
    let code = if i = 1 then code else None in
    if tail && i = n then begin
      emit st Opcode.Setlocal clo_slot;
      emit st Opcode.Setlocal arg_slot;
      emit st Opcode.Leave 0;
      match code with
      | Some l -> emit_lab st Opcode.Jump l
      | None ->
          emits st [ (Opcode.Sp, 0); (Opcode.Load, 4) ];
          field st 0;
          emit st Opcode.Jumpi 0
    end
    else
      match code with
      | Some l ->
          emit_lab st Opcode.Const l;
          emit st Opcode.Call 0
      | None -> call st
  done

(* What f names: a primitive, with its arity, or a known function's
 * code's label: the function itself, or a toplevel function compiled
 * here, whose slot keeps its static closure. A call of a known
 * function jumps there, not through the closure's field 0, as
 * compilers for real machines call one. *)
and callee (st : state) (env : env) (f : Tree.expr)
    : (string * int) option * string option =
  match f with
  | Tree.Var x -> (
      match find_var x env with
      | Some (Vself code) -> (None, Some code)
      | Some _ -> (None, None)
      | None -> (
          match lookup st st.values x "value" with
          | Gprim (p, n) -> (Some (p, n), None)
          | Gslot l ->
              if Hashtbl.mem st.known l then
                (None, Some (Hashtbl.find st.known l))
              else (None, None)))
  | _ -> (None, None)

and strip (e : Tree.expr) : Tree.expr =
  match e with Tree.Annot (e, _) -> strip e | _ -> e

(* A closure of f (a Fun) pushed; self, its own name, if it is
 * recursive. Its free variables named in later are not defined yet: a
 * placeholder for each, and their fields returned, to be set. *)
and closure (st : state) (env : env) (self : string) (f : Tree.expr)
    (later : string list) : (int * string) list =
  let x, body =
    match strip f with
    | Tree.Fun (x, _, b) -> (x, b)
    | _ -> error st "let rec of a value"
  in
  let code = new_label st in
  let outer = later @ List.map fst env.vars @ env.outer in
  let fvs = lambda st self outer x body code in
  emit_lab st Opcode.Const code;
  List.iteri
    (fun i y ->
      let env = pushn env (i + 1) in
      if List.mem y later then emit st Opcode.Const unit_word else var st env y)
    fvs;
  alloc st env.depth (List.length fvs + 1) 247;
  List.concat
    (List.mapi
       (fun i y -> if List.mem y later then [ (i + 1, y) ] else []) fvs)

(* The code of a function, compiled apart, at the label code; the names
 * it captured of those around it, outer, in their fields' order. *)
and lambda (st : state) (self : string) (outer : string list) (x : string)
    (body : Tree.expr) (code : string) : string list =
  let saved = st.code in
  st.code <- [ Label code ];
  emit st Opcode.Enter 0;
  let vars = (x, Varg) :: (if self = "" then [] else [ (self, Vself code) ]) in
  let captured = ref [] in
  expr st { vars; outer; captured; depth = 0 } body true;
  return st 2;
  st.funs <- st.code @ st.funs;
  st.code <- saved;
  List.map fst !captured

and let_rec (st : state) (env : env) (bs : (string * Tree.expr) list)
    (body : Tree.expr) (tail : bool) : unit =
  let d = env.depth in
  let n = List.length bs in
  let names = List.map fst bs in
  let patches =
    List.mapi (fun i (x, f) -> closure st (pushn env i) x f names) bs
  in
  let vars = List.mapi (fun i x -> (x, Vlocal (d + i))) names in
  let env = { env with vars = List.rev vars @ env.vars; depth = d + n } in
  List.iteri
    (fun i fields ->
      List.iter
        (fun (k, y) ->
          emit st Opcode.Local (d + i);
          var st (push env) y;
          setfield st k)
        fields)
    patches;
  expr st env body tail;
  slide st d (n - 1)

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

(* Match_failure raised, d the stack's depth. *)
and match_failure (st : state) (d : int) (ln : int) : unit =
  emit_lab st Opcode.Const (constr st "Stdlib.Match_failure").cexn;
  emit_lab st Opcode.Const (string_block st st.file);
  emit_int st Opcode.Const ln;
  emit_int st Opcode.Const 0;
  alloc st (d + 1) 3 0;
  alloc st d 2 0;
  emits st raise_

(*****************************************************************************)
(* Toplevel *)
(*****************************************************************************)

let register_type (st : state) (d : Tree.tydef) : unit =
  match d.tkind with
  | Tree.Variant cs ->
      let consts = List.filter (fun (_, args) -> args = []) cs in
      let blocks = List.filter (fun (_, args) -> args <> []) cs in
      let add (i : int) ((c, args) : string * Tree.ty list) : unit =
        st.constrs <-
          ( st.modname ^ "." ^ c,
            { ctag = i; carity = List.length args; cexn = ""; cvalue = "" } )
          :: st.constrs
      in
      List.iteri add consts;
      List.iteri add blocks
  | Tree.Recordty fs ->
      let n = List.length fs in
      List.iteri
        (fun i (f, _, _) ->
          st.fields <-
            (st.modname ^ "." ^ f, { findex = i; fsize = n }) :: st.fields)
        fs
  | Tree.Abstract | Tree.Alias _ -> ()

let register_exn (st : state) (c : string) (args : Tree.ty list) : unit =
  let name = if st.modname = "Stdlib" then c else st.modname ^ "." ^ c in
  let id = string_block st name in
  let value = if args = [] then block st 0 [ Lab id ] else "" in
  st.constrs <-
    ( st.modname ^ "." ^ c,
      { ctag = 0; carity = List.length args; cexn = id; cvalue = value } )
    :: st.constrs

let rec is_fun (e : Tree.expr) : bool =
  match e with Tree.Fun _ -> true | Tree.Annot (e, _) -> is_fun e | _ -> false

(* A toplevel function: a static closure, its slot holding it. *)
let static_fun (st : state) (x : string) (f : Tree.expr) : unit =
  match strip f with
  | Tree.Fun (a, _, body) ->
      let code = new_label st in
      let clo = block st 247 [ Lab code ] in
      let slot = List.assoc (st.modname ^ "." ^ x) st.values in
      (match slot with
       | Gslot l ->
           Hashtbl.replace st.known l code;
           st.globals <- Word (Lab clo) :: Label l :: st.globals
       | Gprim _ -> ());
      ignore (lambda st "" [] a body code)
  | _ -> ()

let new_slot (st : state) (x : string) : string =
  let l = new_label st in
  st.values <- (st.modname ^ "." ^ x, Gslot l) :: st.values;
  l

let item (st : state) (it : Tree.item) : unit =
  let env = { vars = []; outer = []; captured = ref []; depth = 0 } in
  match it with
  | Tree.Itype ds -> List.iter (register_type st) ds
  | Tree.Iexn (c, args) -> register_exn st c args
  | Tree.Iext (x, t, p) ->
      st.values <- (st.modname ^ "." ^ x, Gprim (p, arity t)) :: st.values
  | Tree.Ival _ -> ()
  | Tree.Ilet (_, bs, _) when List.for_all (fun (_, e) -> is_fun e) bs ->
      List.iter (fun (x, _) -> ignore (new_slot st x)) bs;
      List.iter (fun (x, f) -> static_fun st x f) bs
  | Tree.Ilet (_, bs, _) ->
      List.iter
        (fun (x, e) ->
          expr st env e false;
          if x = "_" then emit st Opcode.Pop 1
          else begin
            let l = new_label st in
            st.globals <- Word (Num unit_word) :: Label l :: st.globals;
            emit_lab st Opcode.Setglobal l;
            st.values <- (st.modname ^ "." ^ x, Gslot l) :: st.values
          end)
        bs

let create () : state =
  { modname = ""; file = ""; code = []; funs = []; data = [];
    globals = []; nlabel = 0; values = []; constrs = []; fields = [];
    addrs = Hashtbl.create 1024; known = Hashtbl.create 256 }

let compile_module (st : state) (file : string) (modname : string)
    (items : Tree.item list) : unit =
  st.file <- file;
  st.modname <- modname;
  List.iter (item st) items

(* The program, under a handler of last resort: an exception no
 * handler of the program catches is said by Stdlib.uncaught_, which
 * exits. Its fp is the handler's own sp, so that the program's local 0
 * is right above it. *)
let finish (st : state) : item list =
  let uncaught = new_label st in
  emits st [ (Opcode.Const, 0); (Opcode.Halt, 0) ];
  label st uncaught;
  emit st Opcode.Global exn_word;
  emit_lab st Opcode.Global (global_slot st "Stdlib.uncaught_");
  call st;
  emits st [ (Opcode.Const, 2); (Opcode.Halt, 0) ];
  allocate st;
  let code = List.rev st.code in
  st.code <- [ Label "main" ];
  (* hl is the machine's limit, and the collector, until the kernel's,
   * says the memory is out *)
  List.iter (fun x -> emit st Opcode.Const x) [ 1; 2; 0; 0 ];
  emits st [ (Opcode.Io, 0); (Opcode.Setglobal, hl_word) ];
  emit_lab st Opcode.Global (global_slot st "Stdlib.out_of_memory_");
  emit st Opcode.Setglobal collector_word;
  push_trap st uncaught;
  emits st [ (Opcode.Sp, 0); (Opcode.Setfp, 0) ];
  List.rev st.code @ code @ List.rev st.funs @ List.rev st.data
  @ (Label "globals" :: List.rev st.globals) @ [ Label "globals_end" ]

let link (st : state) : item list * string * string * string =
  let init = new_label st and gl = new_label st and gl_end = new_label st in
  emit_int st Opcode.Const 0;
  return st 2;
  let clo = block st 247 [ Lab init ] in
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

let size (items : item list) : int =
  List.fold_left (fun n i -> n + size_of i) 0 items

let address (st : state) (l : string) : int = Hashtbl.find st.addrs l

let place (st : state) (at : int) (items : item list) : string =
  ignore (place_labels st.addrs at items);
  let b = Buffer.create 4096 in
  write st.addrs b items;
  Buffer.contents b

(* Four bytes as a number: only the host prints the text, its ints
 * holding 32 bits. *)
let rec chars_word (s : string) (k : int) : int =
  if k < 0 then 0
  else
    chars_word s (k - 1)
    + ((if k < String.length s then Char.code s.[k] else 0) lsl (8 * k))

let show_operand (o : operand) : string =
  match o with
  | Num n -> string_of_int n
  | Int n -> "$" ^ string_of_int n
  | Chars s -> string_of_int (chars_word s 3)
  | Lab l -> l

(* The items as micro-machine's text. *)
let text (items : item list) : string =
  String.concat ""
    (List.map
       (fun i ->
         match i with
         | Label l -> l ^ ":\n"
         | Ins (op, o) -> "  " ^ Opcode.name op ^ " " ^ show_operand o ^ "\n"
         | Word o -> "  .word " ^ show_operand o ^ "\n")
       items)

let global (st : state) (name : string) : int =
  match List.assoc name st.values with
  | Gslot l -> address st l
  | Gprim _ -> raise Not_found
