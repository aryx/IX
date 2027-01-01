(*s: micro/compiler/Emit.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The code generator's first part (Compile's header tells the scheme):
 * what it emits, the instructions and the image's words, into its
 * state; the frame's slots and the handlers' words; the static blocks;
 * the global names, which Types qualified.
 *)

(*****************************************************************************)
(* What is emitted *)
(*****************************************************************************)

(*s: type [[Emit.operand]] *)
(* A word of the image: a number, an int (its word is 2n+1), up to four
 * bytes of a string, or a label's address. The int and the bytes are
 * kept apart from Num because on micro-machine micro-ml's own ints have
 * 30 bits: 2n+1 needs 31 and four bytes 32, so they are written to the
 * image byte by byte (assemble()). *)
type operand = Num of int | Int of int | Chars of string | Lab of string
(*e: type [[Emit.operand]] *)

(*s: type [[Emit.item]] *)
type item =
  | Label of string
  | Ins of Opcode.t * operand
  | Word of operand
(*e: type [[Emit.item]] *)

(*s: types [[Emit]] known functions and global values *)
(* A function known where it is called: the label of its code and how
 * many arguments this code takes at once (apply). *)
type known = string * int

(* What a global name is: a slot (its label), holding a known function
 * or any value, or a primitive of the machine (its name, its arity). *)
type value = Gslot of string * known option | Gprim of string * int
(*e: types [[Emit]] known functions and global values *)

(*s: types [[Emit]] constructors and fields *)
(* A constructor: its tag (its rank among the constant ones, or among
 * those with arguments), its arity; for an exception, the label of its
 * identity and, if it has no argument, of its value (a static block). *)
type cinfo = { ctag : int; carity : int; cexn : string; cvalue : string }

(* A record's field: its index, the record's size. *)
type finfo = { findex : int; fsize : int }
(*e: types [[Emit]] constructors and fields *)

(*s: type [[Emit.state]] *)
type state = {
  mutable modname : string;
  mutable file : string;
  mutable code : item list;  (* the current function's, reversed *)
  mutable funs : item list;  (* the functions done, reversed *)
  mutable data : item list;  (* reversed *)
  mutable globals : item list;  (* the slots, reversed *)
  mutable nlabel : int;
  (*s: [[Emit.state]] global names fields *)
  (* what the global names, the constructors and the fields are, by
   * qualified name *)
  values : (string, value) Hashtbl.t;
  constrs : (string, cinfo) Hashtbl.t;
  fields : (string, finfo) Hashtbl.t;
  (*e: [[Emit.state]] global names fields *)
  (*s: [[Emit.state]] loader fields *)
  addrs : (string, int) Hashtbl.t;  (* the labels placed, by place() *)
  mutable exports : string list;
    (* the module's labels that another module's code may name: its
     * values', its exceptions' (Compile.forget()) *)
  (*e: [[Emit.state]] loader fields *)
  (*s: [[Emit.state]] profiling fields *)
  (* For a profile (micro-machine -profile): each function's label with
   * the toplevel name it is part of, M.f, the one being compiled
   * (current); an inner function counts as its toplevel's. *)
  mutable current : string;
  mutable names : (string * string) list;
  (*e: [[Emit.state]] profiling fields *)
  (*s: [[Emit.state]] inlining fields *)
  (* opti: the small functions made where they are called (inline()),
   * by qualified name, and the ones being made, so that none is made in
   * itself *)
  mutable inlines : (string, string list * Tree.expr) Hashtbl.t;
  mutable inlining : string list;
  (*e: [[Emit.state]] inlining fields *)
}
(*e: type [[Emit.state]] *)

(*s: type [[Emit.var]] *)
(* A local name: a slot of the frame, the argument of this rank, a free
 * variable (its field in the closure), or the function itself; and one
 * of these that holds a known function. *)
type var =
  | Vlocal of int
  | Varg of int
  | Venv of int
  | Vself
  | Vknown of known * var
(*e: type [[Emit.var]] *)

(*s: type [[Emit.env]] *)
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
(*e: type [[Emit.env]] *)

(*s: functions [[Emit]] create and error *)
(* An error: the file, what is wrong. *)
exception Error of string * string

let create () : state =
  {
    modname = ""; file = ""; code = []; funs = []; data = []; globals = [];
    nlabel = 0;
    (*s: [[Emit.create()]] global names *)
    values = Hashtbl.create 1024; constrs = Hashtbl.create 1024;
    fields = Hashtbl.create 1024;
    (*e: [[Emit.create()]] global names *)
    (*s: [[Emit.create()]] loader *)
    addrs = Hashtbl.create 1024; exports = [];
    (*e: [[Emit.create()]] loader *)
    (*s: [[Emit.create()]] profiling *)
    current = ""; names = [];
    (*e: [[Emit.create()]] profiling *)
    (*s: [[Emit.create()]] inlining *)
    inlines = Hashtbl.create 256; inlining = [];
    (*e: [[Emit.create()]] inlining *)
  }

let error (st : state) (msg : string) : 'a = raise (Error (st.file, msg))
(*e: functions [[Emit]] create and error *)

(*s: function [[Emit.binary]] *)
(* The instructions that take their second operand from the stack, or
 * have it, when it is not 0 (machine.md). *)
let binary (op : Opcode.t) : bool =
  match op with
  | Opcode.Add | Opcode.Sub | Opcode.Mul | Opcode.Div | Opcode.Mod | Opcode.And
  | Opcode.Or | Opcode.Xor | Opcode.Lsl | Opcode.Lsr | Opcode.Asr | Opcode.Eq
  | Opcode.Ne | Opcode.Lt | Opcode.Le | Opcode.Gt | Opcode.Ge | Opcode.Call ->
      true
  | _ -> false
(*e: function [[Emit.binary]] *)

(*s: function [[Emit.emit]] *)
(* opti: CONST n; ADD is ADD n, and so on: 10% fewer instructions. *)
let emit (st : state) (op : Opcode.t) (x : int) : unit =
  match st.code with
  | Ins (Opcode.Const, o) :: rest
    when x = 0 && o <> Num 0 && binary op ->
      st.code <- Ins (op, o) :: rest
  | code -> st.code <- Ins (op, Num x) :: code
(*e: function [[Emit.emit]] *)

(*s: functions [[Emit]] other ways to emit *)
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
(*e: functions [[Emit]] other ways to emit *)

(*s: constants [[Emit]] slots of a frame *)
let unit_word : int = 1

(* A frame's words above fp, as LOCAL's slots (machine.md): the
 * arguments, the last the deepest, and the closure, which the caller
 * pushed, CALL's return address and ENTER's fp. *)
let arg_slot (i : int) : int = -4 - i
let clo_slot : int = -3
let ret_slot : int = -2
let fp_slot : int = -1
(*e: constants [[Emit]] slots of a frame *)

(*s: function [[Emit.return]] *)
(* The return of a function of n words (from the top: the closure,
 * the argument), the result on top: it takes the last one's slot,
 * the frame and the others are dropped. *)
let return (st : state) (n : int) : unit =
  emits st [ (Opcode.Setlocal, -2 - n); (Opcode.Leave, 0); (Opcode.Ret, n - 1) ]
(*e: function [[Emit.return]] *)

(*s: function [[Emit.call]] *)
(* The call of the closure on top, its argument under it: CALL jumps
 * to the closure's code, its field 0. *)
let call (st : state) : unit =
  emit st Opcode.Dup 0;
  field st 0;
  emit st Opcode.Call 0
(*e: function [[Emit.call]] *)

(*s: constant [[Emit.device]] *)
(* A device's call, its message on the stack (the device, the operation,
 * two arguments, pushed in this order): the message's address, sp, is
 * stored in the mailbox, and the answer is left on top. *)
let device : (Opcode.t * int) list =
  [ (Opcode.Sp, 0); (Opcode.Setglobal, Opcode.mailbox); (Opcode.Pop, 3) ]
(*e: constant [[Emit.device]] *)

(*s: function [[Emit.exit_code]] *)
(* The machine stopped with this status: the console's operation 0. *)
let exit_code (status : int) : (Opcode.t * int) list =
  [ (Opcode.Const, 0); (Opcode.Const, 0); (Opcode.Const, status);
    (Opcode.Const, 0) ] @ device
(*e: function [[Emit.exit_code]] *)

(*s: constants [[Emit]] words of the exceptions *)
(* Two words of the image's header (assemble): sp at the innermost
 * handler, 0 if none, and the exception raised, until its handler
 * pushes it. At fixed addresses, so that a module compiled in u-IX
 * reaches them as the image does. *)
let trap_word : int = 20
let exn_word : int = 24
(*e: constants [[Emit]] words of the exceptions *)

(*s: function [[Emit.push_trap]] *)
(* A handler pushed: its code's address, fp, and the handler under it;
 * it is the innermost, three words at the top. *)
let push_trap (st : state) (handler : string) : unit =
  emit_lab st Opcode.Const handler;
  emits st
    [ (Opcode.Fp, 0); (Opcode.Global, trap_word); (Opcode.Sp, 0);
      (Opcode.Setglobal, trap_word) ]
(*e: function [[Emit.push_trap]] *)

(*s: constant [[Emit.raise_code]] *)
(* The exception on top raised: the stack cut back to the innermost
 * handler, which is popped, its fp restored, and its code jumped to. *)
let raise_code : (Opcode.t * int) list =
  [ (Opcode.Setglobal, exn_word); (Opcode.Global, trap_word);
    (Opcode.Setsp, 0); (Opcode.Setglobal, trap_word); (Opcode.Setfp, 0);
    (Opcode.Jumpi, 0) ]
(*e: constant [[Emit.raise_code]] *)

(*s: constant [[Emit.header_tag]] *)
(* A block's tag, from its address: the low byte of the word under it.
 * Blocks are laid out as machine.md says, and the machine itself knows
 * nothing of them. *)
let header_tag : (Opcode.t * int) list =
  [ (Opcode.Load, -4); (Opcode.Const, 0xff); (Opcode.And, 0) ]
(*e: constant [[Emit.header_tag]] *)

(*s: functions [[Emit]] environments *)
(* The toplevel's. *)
let nowhere () : env =
  { vars = []; outer = []; captured = ref []; depth = 0; words = 2 }

let push (env : env) : env = { env with depth = env.depth + 1 }
let pushn (env : env) (n : int) : env = { env with depth = env.depth + n }
(*e: functions [[Emit]] environments *)

(*****************************************************************************)
(* Data *)
(*****************************************************************************)

(*s: functions [[Emit]] static blocks *)
let header (size : int) (tag : int) : int = (size * 1024) + tag

(* A static block: its header, then its words; its label the first's. *)
let block (st : state) (tag : int) (words : operand list) : string =
  let l = new_label st in
  st.data <- Label l :: Word (Num (header (List.length words) tag)) :: st.data;
  List.iter (fun w -> st.data <- Word w :: st.data) words;
  l
(*e: functions [[Emit]] static blocks *)

(*s: functions [[Emit]] static strings *)
(* [chars s i]: s's bytes from i, four to a word. *)
let rec chars (s : string) (i : int) : operand list =
  let n = String.length s in
  if i >= n then []
  else Chars (String.sub s i (min 4 (n - i))) :: chars s (i + 4)

let string_words (s : string) : operand list =
  Int (String.length s) :: chars s 0

let string_block (st : state) (s : string) : string =
  block st 252 (string_words s)
(*e: functions [[Emit]] static strings *)

(*****************************************************************************)
(* Names *)
(*****************************************************************************)

(*s: functions [[Emit]] looking up a global name *)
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
(*e: functions [[Emit]] looking up a global name *)

(*s: functions [[Emit]] declarations *)
(* [add_constr st i (c, args)]: c, the i-th constant constructor or the
 * i-th with arguments. *)
let add_constr (st : state) (i : int) ((c, args) : string * Tree.ty list)
    : unit =
  Hashtbl.replace st.constrs (st.modname ^ "." ^ c)
    { ctag = i; carity = List.length args; cexn = ""; cvalue = "" }

let register_type (st : state) (d : Tree.tydef) : unit =
  match d.tkind with
  | Tree.Variant cs ->
      List.iteri (add_constr st) (List.filter (fun (_, a) -> a = []) cs);
      List.iteri (add_constr st) (List.filter (fun (_, a) -> a <> []) cs)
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
  st.exports <- id :: value :: st.exports;
  Hashtbl.replace st.constrs (st.modname ^ "." ^ c)
    { ctag = 0; carity = List.length args; cexn = id; cvalue = value }
(*e: functions [[Emit]] declarations *)
(*e: micro/compiler/Emit.ml *)
