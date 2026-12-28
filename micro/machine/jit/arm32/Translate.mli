(* A run of u-IX's instructions as arm's: micro-machine's JIT's
 * translator (MicroMachineJitArm, which decides what is translated, and
 * enters it).
 *
 * A stack machine's code moves words more than it computes: LOCAL and
 * SETLOCAL are a third of the instructions u-IX runs. So a block keeps
 * the stack's words in registers, and knows at each instruction which
 * holds what:
 *
 *     LOCAL 0      ldr r2, [fp's]        the slots known after it:
 *     CONST 4                            local 0: r2, top: r2
 *     ADD          add r3, r2, #4        local 0: r2, top: r3
 *     SETLOCAL 1                         local 0: r2, local 1: r3, to
 *                                        be written
 *     JUMP l       str r3, [local 1's]   what is still to be written,
 *                  sp, fp, to l's block  then on
 *
 * What a block pushes and pops itself is never written in memory, the
 * one difference with the interpreter: the words below sp, popped, are
 * not those it leaves there. No code may read them (as x86's below its
 * esp, which a signal's handler writes over).
 *
 * design:
 * - The block's checks are made once, at its start: the stack's words
 *   it reads and pushes are in the stack, sp is a multiple of 4, and fp
 *   is as far from sp as when it was translated (so a LOCAL is a slot
 *   known; micro-ml's code always has the same distance at the same
 *   place, but after a function's first instructions, which use none).
 *   A block refused is the interpreter's this time, and forgotten.
 * - An instruction that would fail, or whose address is not a plain
 *   one, leaves the block before it, everything written: Machine.step
 *   runs it, and says the error. So does a device's call. A block ends
 *   at a DIV or a MOD, by a jump to its routine (Routines).
 * - An address given by a value (LOAD, STORE...) is below the stack for
 *   the heap and the code; one in the stack, the collector's, goes by a
 *   longer way, which leaves when the address is a slot in a register.
 *
 * others:
 * Keeping a stack machine's top in registers is stack caching (Ertl's
 * paper of that name, PLDI 1995); done by the translator, not at run
 * time, it is what the simple compilers of WebAssembly do (Liftoff in
 * V8, the baseline compiler of SpiderMonkey). *)

(*****************************************************************************)
(* The code's registers, and the area it shares with MicroMachineJitArm *)
(*****************************************************************************)

(* The instructions run, fp, the stack's limit in words, the table
 * (Word.table), the memory, the area, sp: fp and sp as the processor's
 * addresses. *)
val ran_r : int
val fp_r : int
val limit_r : int
val table_r : int
val mem_r : int
val area_r : int
val sp_r : int

(* The area's words, by their offsets in bytes: pc, sp, fp and the
 * instructions run, in and out; the memory's size and the stack's limit
 * in words; the stack's two ends as the processor's addresses; the way
 * out's address (R0 the pc there); mini-ml's registers, saved. *)
val pc_at : int
val sp_at : int
val fp_at : int
val ran_at : int
val size_at : int
val limit_words_at : int
val bottom_at : int
val end_at : int
val exit_at : int
val r10_at : int
val r12_at : int
val r14_at : int
(* the stack's lowest address in bytes (Machine.floor) *)
val floor_at : int
(* the address after the instruction, for its routine *)
val next_at : int
(* the instructions that a routine runs, not the block's own code
 * (Routines), and where in the area each routine's address is *)
val routines : (Opcode.t * int) list
val area_size : int

(* [word g r]: R(r) kept to 31 bits, signed, as Word.word *)
val word : Arm32_code.gen -> int -> unit

(*****************************************************************************)
(* The instructions *)
(*****************************************************************************)

(* An instruction: its address, opcode, operand, and the words it takes
 * (2 after an EXT). *)
type instr = { from : int; op : Opcode.t; x : int; words : int }

(* [decode mem limit pc]: the instruction at pc, None if it is not one
 * or is too near the stack's limit *)
val decode : Machine.Word.mem -> int -> int -> instr option

(* [plain limit pc]: whether a block can start there, a word's address
 * below the stack *)
val plain : int -> int -> bool

(*****************************************************************************)
(* A block *)
(*****************************************************************************)

(* a block's instructions at most *)
val longest : int
(* the instructions a block runs at most, some made two by two *)
val most : int

(* -jit-check: a block goes back to the interpreter's side at its end,
 * not on to the next one *)
val single : bool ref

(* [translate mem limit pc distance]: the block at pc, for fp at that
 * distance from sp: its code, and the end of its words; None if its
 * first instruction is not translated *)
val translate : Machine.Word.mem -> int -> int -> int ->
  (Arm32_code.ins list * int) option
