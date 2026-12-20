(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* The stack machine Lower compiles to, as types: an expression pushes
 * its value, an operation pops its operands, statements are labels and
 * jumps. Nothing here knows the machine: an integer is an ML integer
 * (Gen tags it), a static block is a symbol (Gen adds a word for its
 * value), and a frame's slots are numbers. Arguments are pushed from
 * the last, as OCaml evaluates them, so an operation's first operand
 * is on top. Opti rewrites this code, Ssa reads it, Gen and Emit write
 * its assembly.
 *
 * Here is a function's code, as mini-ml -dir prints it (slot 0 is the
 * closure, slots 1 and 2 are the parameters, and the others are the
 * function's own):
 *
 *     let rec loop i acc = if i = 0 then acc else loop (i - 1) (acc + i)
 *
 *     Int 0; Get 1; Op (Cmp Eq); Jz 3      i = 0? (i pushed last: on top)
 *     Get 2; Ret                           acc
 *     Label 3
 *     Get 1; Get 2; Op Add; Set 3          acc + i, the last argument first
 *     Int 1; Get 1; Op Sub; Set 4          i - 1
 *     Block "cf3_loop<>"; Set 5            loop's closure, a static block
 *     Call (Direct "f3_loop<>", [5; 4; 3], true)   a tail call
 *
 * There are two things to see. A call's operands are not on the stack
 * but in slots, which the call names: at a call nothing is left in a
 * register (Gen.mli says why: the collector). And = is [Cmp Eq], the
 * integers' comparison, because the type checker saw an int
 * (Lower.immediates);
 * at a type it did not know, or with -unsafe-types, it is [Poly Eq],
 * which tests at run time whether both are integers and calls compare
 * for the others (Opti's eqs sees a constant, and makes it [Cmp Eq]).
 *
 * design:
 * A stack machine needs no decision from the compiler that makes its
 * code: there is no register to choose and no temporary to name, and
 * one construct of the tree is one sequence of instructions whatever
 * is around it. The decisions are put off to Gen, which makes few
 * (depth i of the stack is register i). mini-cc's simple back end
 * uses the same form (its Ir), as do TinyC and tiny-ml; Ssa is what
 * one moves to when one wants to decide better.
 *
 * cs-history:
 * A stack machine between a compiler's two halves is as old as
 * Pascal's P-code (Zurich, the 1970s), which carried the language to
 * dozens of machines: the compiler made P-code, and a new machine
 * needed only its interpreter. Caml Light's ZINC and OCaml's
 * bytecode, Java's (1995) and WebAssembly (2017) are stack machines
 * for the same reason, compact and easy to make code for. Here the
 * code is not interpreted and never leaves the compiler. *)

(* -dir's printers (show, show_op) are derived (dune: ppx_deriving;
 * mini-ml: mlpp), ppx_deriving's text: (Ir.Call ((Ir.Direct "f"), [1],
 * false)); these are what a compiler without deriving is left with, as
 * xix does *)
let show_op _ = "NO DERIVING"
[@@warning "-32"]
let show _ = "NO DERIVING"
[@@warning "-32"]

type rel = Eq | Ne | Lt | Le | Gt | Ge [@@deriving show]

type op =
  | Add | Sub | Mul | Div | Mod | And | Or | Xor | Lsl | Lsr | Asr
  | Cmp of rel          (* integers *)
  | Poly of rel         (* compare's: inlined on integers, else the runtime's *)
  | Neg | Not | IsInt | Tag | Size
[@@deriving show]

(* a float's -x and abs x (Float1) *)
type float1 = Fneg | Fabs [@@deriving show]

type target = Direct of string | Code of int
[@@deriving show]

type t =
  | Int of int                        (* an ML integer, tagged by Gen *)
  | Block of string                   (* a static block's value: its symbol + a word *)
  | Sym of string                     (* a symbol's address: a function's code *)
  | Get of int | Set of int           (* a slot of the function's frame on the value stack *)
  | GetG of string | SetG of string   (* a global *)
  | Field of int                      (* a block by its field *)
  | SetField of int * bool            (* the value below the block stored in its field *)
  | Index                             (* a block, an index (ML) by the field; bounds checked *)
  | SetIndex of bool                  (* a block, an index, a value; bounds checked *)
  (* (the stores' bool: the value an immediate, an int, a char...: no
   * write barrier, the runtime's generations; Lower.immediates) *)
  (* a string's byte read and written in place, and its length
   * (Lower.strings_in_place; calls of the runtime otherwise); true: the
   * index checked, the safe accessors' *)
  | ByteGet of bool                   (* a string, an index by the byte there *)
  | ByteSet of bool                   (* a string, an index, a byte *)
  | StrLen                            (* a string by its length *)
  (* two floats by a new one, their sum, difference, product or
   * quotient; an integer by its float; a float by its integer: the
   * processor's instructions (Lower.floats_in_place); the runtime's
   * function that does the same (Lower.runtime_function: caml_addfloat...)
   * called otherwise, and when there is no room for the new float.
   * old: Float2 "caml_addfloat"..., the runtime's name for the operation *)
  | Float2 of op                      (* x, y by x op y: Add, Sub, Mul, Div *)
  | Float1 of float1                  (* x by -x, or by its absolute value *)
  | FloatOfInt
  | IntOfFloat
  | FloatCmp of rel                   (* x, y by x rel y, two floats (Lower.floats) *)
  (* a float of a Float.Array, its doubles in the block (the runtime's
   * Double_array_tag); true: the index checked. A call of the runtime
   * (ml_floatarray_get...) but in ssa's code on doubles (Unbox), where
   * it is a load and a store of the processor's *)
  | FloatIndex of bool                (* a float array, an index by the float there *)
  (* x by its floor, or its ceiling (true): the runtime's floor_float and
   * ceil_float, which ssa's Unbox makes the processor's (no call) *)
  | FloatRound of bool
  (* a function of C's math library on floats (exp, pow...): the
   * runtime's on blocks (exp_float), called in simple's code; C's on
   * doubles (exp), which ssa's Unbox calls; its arity *)
  | FloatCall of string * string * int
  (* an int32's operation by the processor's, a block taken from the
   * heap for its result (Lower.ints_in_place); the runtime's function
   * that does the same (int32_add...) called in simple's code, and when
   * there is no room. Int32ToInt's an int, no block.
   * old: Int32 ("int32_add", 2)..., the runtime's name and the arity *)
  | Int32 of op                       (* Add Sub Mul And Or Xor Lsl Asr Lsr Neg *)
  | Int32OfInt
  | Int32ToInt
  (* the bits of two ints' product above an int's (Wide.mul_high): the
   * runtime's ml_mul_high in simple's code, the processor's long
   * multiplication in ssa's (Lower.ints_in_place) *)
  | MulHigh
  (* a string's (or bytes') little-endian integer of n bytes (2 or 4) at
   * an index, checked: the 16 bits an int, the 32 an int32's block;
   * read, or written (the value below the index). Ir's own, a load or
   * a store in place in ssa's code, the runtime's caml_bytes_get16...
   * in simple's *)
  | BytesGet of int
  | BytesSet of int
  (* the same in a Bigarray.Array1 of chars (lib_core's Bigarray), n 1
   * (a char) or 4: the index checked against the record's length, its
   * field 1, the bytes those of its field 0, a block whose header may
   * not hold its size (the runtime's bigarray.c) *)
  | BigGet of int
  | BigSet of int
  | FloatSetIndex of bool             (* a float array, an index, a float *)
  | Alloc of int * int                (* a tag, n values by the block, the top its field 0 *)
  | Op of op
  | Call of target * int list * bool  (* the slots of the closure then of the arguments; a tail call *)
  | CallC of string * int             (* the runtime's function of n arguments *)
  | Label of int | Jmp of int
  | Jz of int | Jnz of int            (* false is the ML 0 *)
  (* the top, an integer k from 0, by a jump to the k-th label: a jump
   * table (Lower.switches), CASE and BCASE as 5c's switch *)
  | Switch of int list
  | Drop
  | Ret
  | Raise                             (* the top raised; its place taken by the result, never seen *)
  (* a handler's that matched none of its cases: the exception raised
   * again, where it was first raised kept for a trace (OCaml's reraise) *)
  | Reraise
  | TryEnter of int * int             (* the k-th handler of the function, its code *)
  | TryExit of int
  | Catch of int                      (* the handler's entry: the exception pushed *)
  (* the .ml's line of the statement that follows (Lower: a sequence's
   * part, a let's, a branch's...), no code: the pc/line table's
   * (plan_debugger.md's stage 1b), "// line n" in the assembly *)
  | Line of int
  (* the call that follows is the source's application whose function
   * is at this span (Ast.span), no code: mini-analyze's, to name a call
   * of the SSA as its own facts name it (Lower.sites) *)
  | Site of int * int
[@@deriving show]

(* line: the line of its body in the .ml, what the pc/line table says
 * of its prologue and of what has no Line; 0 for the compiler's own
 * (a curry, a unit's start) *)
type func = { name : string; nparams : int; nslots : int; code : t list; line : int }

(* the static data *)
type data =
  | String of string * string         (* a string block: symbol, bytes *)
  | Float of string * string          (* a float's block: symbol, the literal *)
  | Boxed_int of string * int * string    (* an int32's or int64's block: symbol, 32 or 64, the literal *)
  | Closure of string * string * string   (* symbol: [entry code; n-ary code] *)
  | Exception of string * string      (* an exception: symbol, its name's string symbol *)
  | Global of string * string option  (* a global, statically a block's value *)
  | Roots of string * string list     (* the unit's globals, for the collector *)

type unit_ = { funcs : func list; data : data list }
