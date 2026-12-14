(* tiny-ml's stack machine and its code generator. A function's code is
 * a list of instructions on a stack of values, and this module turns it
 * into tiny-machine's assembly: the values of the stack live in
 * registers r1 to r11, and the frames live on the value stack, whose
 * top is in r12. This module also makes the static blocks in the data
 * section: strings, closures, exceptions. Everything is made as
 * TinyLibMachine.mli's lines, then printed. Read
 * TinyMachine/TinyMachineCPU.mli for the instructions, and
 * runtime/ml/ml.c for the blocks. *)

type rel = Eq | Ne | Lt | Le | Gt | Ge
type op =
  | Add | Sub | Mul | Div | Mod | And | Or | Xor | Lsl | Lsr | Asr
  | Cmp of rel
  | Neg | Lnot | Not
  | IsInt                             (* an integer, not a block *)
  | Tag                               (* a block's tag *)
  | Shift of op * int                 (* Lsl, Lsr or Asr by a constant,
                                       * 1 to 30 (Opti's shift) *)

(* A label in the assembly: a function's code, a static block, a
 * string. *)
type sym = string

(* A function's n-ary code, or a field of the closure (Indirect, not
 * Code, which tiny-ml would take for Exit.Code: one name space for the
 * constructors), or a closure of an arity not known (Apply): its code
 * given the n arguments at once when its arity is n, else each in
 * turn. *)
type target = Direct of sym | Indirect of int | Apply

type label = int                      (* a place in a function's code *)
(* Slot 0 of a frame is the closure, then the parameters and variables. *)
type slot = int

(* A binary operation's first operand is on top: arguments are pushed
 * from the last, as OCaml evaluates them. *)
type ir =
  | Imm of int64                      (* a word, an integer already tagged *)
  | Addr of sym                       (* a static block, whose address is
                                       * its value *)
  | Get of slot
  | Set of slot
  | GetG of sym * int                 (* a unit's table and an index in it *)
  | SetG of sym * int
  | Field of int                      (* replaces the block by its field *)
  | SetField of int                   (* stores the value below the block *)
  | Alloc of int * int                (* tag and n: makes a block of n
                                       * values, the top becoming field 0 *)
  | Blank of int * int                (* tag and n: n fields, each () *)
  | Op of op
  | Call of target * int * bool       (* the closure and n arguments; true
                                       * for a tail call *)
  | CallC of sym * int                (* a runtime function of n arguments *)
  | Label of label
  | Jmp of label
  | Jz of label                       (* false is 1, the tagged 0 *)
  | Jrel of rel * label               (* pops a, then b: jumps when a r b,
                                       * two integers or two addresses *)
  | Jnz of label
  | Switch of int * label list        (* nconst, a label per constructor:
                                       * pops a constructor's value, jumps
                                       * to the label of a constant one's
                                       * number, or of nconst plus a
                                       * block's tag *)
  | Drop
  | Ret
  | Raise                             (* raises the top *)
  | TryEnter of int * label           (* the k-th handler and its code *)
  | TryExit of int
  | Catch of int                      (* the handler's entry, with the
                                       * exception pushed *)
  | Hold                              (* the stack's values kept in the
                                       * frame, the stack then empty, as a
                                       * call spills them: around a
                                       * function's body made where it is
                                       * called (Compile's inline) *)
  | Unhold                            (* the top pushed back above them *)

val label : unit -> label

(* The lowering to tiny-machine's code, of a function at a time. *)

(* a line as it is made: known, or made of the frame's sizes (f, m, c),
 * known at the end *)
type made =
  | Known of TinyLibMachine.line
  | Framed of (int -> int -> int -> TinyLibMachine.line)

(* A function's code as it is made. Its lines, the last first; the
 * stack machine's depth (its top register) and the deepest; the
 * handlers and the words of C's arguments, the most of a call; dead
 * after a jump, until a label; the depth at each label jumped to, and
 * at each handler. The registers' spill slots start after those of the
 * values held (mbase), and the number held by each Hold not undone. *)
type state = {
  mname : sym;
  mslots : int;
  mutable mlines : made list;
  mutable msp : int;
  mutable mmaxsp : int;
  mutable mbase : int;
  mutable mheld : int list;
  mutable mtries : int;
  mutable mcargs : int;
  mutable mdead : bool;
  mdepth_at : (label, int) Hashtbl.t;
  mcatch_at : (int, int) Hashtbl.t;
}

(* An instruction made simply: a block by the runtime's ml_alloc, each
 * primitive a call of the runtime. Opti.instruction() makes some
 * inline, by the steps below. *)
val instruction : state -> ir -> unit

(* The steps: the registers by their roles (the value stack's top, the
 * scratch and the result; lr a scratch one too, sp the C stack); a line
 * or an instruction added; a label's symbol; a tagged integer from the
 * register's; a block from the runtime, in r13 (alloc_c), then filled
 * with the stack's n top values, or with (); a call of the runtime's
 * f with n arguments. *)
val vsp : int
val r13 : int
val lr : int
val sp : int
val emit : state -> TinyLibMachine.line -> unit
val ins : state -> TinyLibMachine.instr -> unit
val lab : label -> sym
val tag_int : state -> int -> unit
val alloc_c : state -> int -> int -> unit
val filled : state -> int -> unit
val blanked : state -> int -> unit
val call_c : state -> sym -> int -> unit

(* [machine lower f nparams nslots code]: f's assembly, each instruction
 * by lower (instruction, or Opti's). The parameters come first after the
 * closure in the nslots slots. *)
val machine :
  (state -> ir -> unit) -> sym -> int -> int -> ir list ->
  TinyLibMachine.line list

(* The program's ml_start, called from C, and ml_raise. *)
val start : TinyLibMachine.line list

(* A unit's assembly, or the program's, as it is made, each list with
 * the last line first. *)
type asm = {
  mutable text : TinyLibMachine.line list;
  mutable data : TinyLibMachine.line list;
}
(* The new current assembly, which add_text, add_data and the static
 * blocks below add to. *)
val start_asm : unit -> asm
val add_text : TinyLibMachine.line list -> unit
val add_data : TinyLibMachine.line list -> unit
(* The code, then .data; written as an object, or as text with -S. *)
val lines : asm -> TinyLibMachine.line list

(* DCode is the label of some code, and DVal the label of a block. *)
type dword = DNum of TinyLibMachine.word | DCode of sym | DVal of sym

val words : sym -> dword list -> unit
(* [block g header ws]: g is the static block's value. *)
val block : sym -> TinyLibMachine.word -> dword list -> unit
val header : int -> int -> TinyLibMachine.word   (* n fields, tag *)
val closure_tag : int
val static_string : string -> sym     (* made once per string *)

(* The arities whose curry functions the unit needs. *)
val arities : int list ref
(* [curry n k]: for arity n, after k arguments. *)
val curry : int -> int -> sym
(* [entry n f]: what a closure of f, of n parameters, runs when called
 * with one argument. *)
val entry : int -> sym -> sym
val closure_sym : sym -> sym
val static_closure : sym -> int -> sym
(* [exn_id unit c], where unit declares c; exn_const is for a constant
 * c. *)
val exn_id : string -> string -> sym
val exn_const : string -> string -> sym
val tagged : int -> int64
