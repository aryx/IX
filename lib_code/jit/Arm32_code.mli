(* Arm's 32-bit instructions as a JIT writes them: a program's own code
 * made while it runs, each instruction a value, then a word. A JIT
 * translates a block into a list of these and puts the bytes where they
 * run (Code_memory). tiny-machine's JIT (TinyMachineJitArm) and
 * micro-machine's (micro/machine/jit/arm32/) use it.
 *
 *     a block of the machine's code
 *       |   the JIT: emit g (Load (Word, 0, 9, 4)), dp g Add 0 0 (Reg 1)...
 *     ins list                       labels, not addresses
 *       |   assemble
 *     bytes, little-endian           E5990004  E0800001
 *       |   Code_memory.region       run
 *
 * design:
 * - Only the few forms a JIT needs, each one word: data processing (the
 *   second operand an immediate, a register, or one shifted), the
 *   multiply, a word or a byte loaded or stored at a register plus an
 *   offset or another register, and the branches. All are in the oldest
 *   arm ix runs on, the Pi 1's (ARMv6): no divide, no movw.
 * - Each has two outputs: its word, which the JIT runs, and Plan 9's
 *   text, which mini-asm and mini-ld encode too, so that a JIT can
 *   compare the two (check). The text alone would do, but reading and
 *   linking it costs 6 microseconds an instruction on a 2.2 GHz Neoverse
 *   N1, a block 1.7 ms: too slow for the 20,000 blocks of a session.
 *   mini-asm and mini-ld are given to check as a function, so that a
 *   JIT that does not check links neither.
 * - The code is position-independent: a branch is relative to its own
 *   place, and a jump out of the block goes through a register.
 *
 * others:
 * mini-ld has the whole encoder (linker/, Arm), and mini-dotnet's JIT
 * goes through it. LuaJIT's DynASM and GNU lightning are libraries for
 * the same work, the first by preprocessing assembly in the C, the
 * second by macros for an abstract machine. *)

(*****************************************************************************)
(* The instructions *)
(*****************************************************************************)

type size = Byte | Word

(* HS, LO, HI and LS: unsigned, at least, below, above and at most; GE,
 * LT, GT and LE: signed; AL: always *)
type cond = EQ | NE | HS | LO | HI | LS | GE | LT | GT | LE | AL

type shift = Lsl | Lsr | Asr | Ror

(* A second operand: a register is its number. An immediate is one that
 * arm encodes ([rotated]). (Shift_imm's Lsr and Asr by 0 mean by 32, as
 * arm's: a shift by 0 is Reg.) *)
type op2 =
  | Imm of int
  | Reg of int
  | Shift_imm of int * shift * int
  | Shift_reg of int * shift * int

type dop = And | Eor | Sub | Rsb | Add | Cmp | Orr | Mov | Bic | Mvn

type ins =
  | Dp of cond * dop * int * int * op2  (* rd, rn (Mov, Mvn: none) *)
  | Mul of int * int * int              (* rd = rn * rm, rd not rn (ARMv5) *)
  | Load of size * int * int * int      (* rd, off(rn) *)
  | Store of size * int * int * int     (* rd to off(rn) *)
  | Load_index of size * int * int * int    (* rd, at rn + rm *)
  | Store_index of size * int * int * int   (* rd to rn + rm *)
  | Branch of cond * int                (* to the label *)
  | Jump of int                         (* to the register's address *)
  | Label of int

(* [rotated v]: v as arm's immediate, 8 bits rotated right by an even
 * amount, in the instruction's 12 bits; -1 when v is not one *)
val rotated : int -> int

(*****************************************************************************)
(* The code as it is written *)
(*****************************************************************************)

(* a block's code: its instructions, the last first, and how many labels
 * it has *)
type gen = { mutable code : ins list; mutable labels : int }

val emit : gen -> ins -> unit
(* a new label, to be placed by a Label *)
val label : gen -> int

(* [dp g op rd rn o]: a data processing instruction, always run *)
val dp : gen -> dop -> int -> int -> op2 -> unit

(* [const g r v]: R(r) = v, in 1 to 5 instructions *)
val const : gen -> int -> int -> unit

(* [add_const g r k]: R(r) += k. It may use R3 for k, so r is not 3 *)
val add_const : gen -> int -> int -> unit

(*****************************************************************************)
(* Its bytes *)
(*****************************************************************************)

(* The instructions, in their order, as bytes *)
val assemble : ins list -> string

(* [text name code]: their text in Plan 9's assembly, a function called
 * name, to read or to assemble *)
val text : string -> ins list -> string

(* [check encode name code bytes]: fails, both words said on stderr,
 * when bytes, [assemble code], is not what [encode] (mini-asm's and
 * mini-ld's) makes of the code's text, [text name code] *)
val check : (string -> string) -> string -> ins list -> string -> unit
