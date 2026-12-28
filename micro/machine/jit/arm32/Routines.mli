(* The instructions that are a loop in arm's code: DIV and MOD, since the
 * oldest arm ix runs on (the Pi 1's) has no divide. There is one routine
 * for each, made once beside the way in and the way out
 * (MicroMachineJitArm), and a block ends by a jump to it
 * (Translate.instruction).
 *
 *     a block                     the routine
 *     ...                         takes its words from the stack
 *     the stack's words written   the divisor is 0: to the way out,
 *     R0 pc, R2 x, R3 next          pc unchanged
 *     to the routine ---------->  its loop
 *                                 the answer on the stack; to the block
 *                                 at next, or the way out if none is
 *
 * design:
 * - A block writes the words it holds in registers before the jump. A
 *   routine then has seven registers of its own, and finds its words
 *   where Machine.step does. Writing them costs a few stores, where
 *   leaving the code cost some 450 ns.
 * - A routine leaves, when the divisor is 0, before it has changed
 *   anything, so Machine.step can run the whole instruction. *)

(* [make single]: each routine's opcode and code; single: they always go
 * to the way out (-jit-check, which looks after each block) *)
val make : bool -> (Opcode.t * Arm32_code.ins list) list
