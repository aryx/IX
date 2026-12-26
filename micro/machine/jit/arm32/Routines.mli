(* The instructions that are a loop, in arm's code: CMP, FILL, BLIT, and
 * DIV and MOD, since the oldest arm ix runs on (the Pi 1's) has no
 * divide. There is one routine for each, made once beside the way in
 * and the way out (MicroMachineJit), and a block ends by a jump to it
 * (Translate.instruction).
 *
 *     a block                     the routine
 *     ...                         takes its words from the stack
 *     the stack's words written   checks its addresses: to the way out
 *     R0 pc, R2 x, R3 next          when one is wrong, pc unchanged
 *     to the routine ---------->  its loop
 *                                 the answer on the stack; to the block
 *                                 at next, or the way out if none is
 *
 * design:
 * - A block writes the words it holds in registers before the jump. A
 *   routine then has seven registers of its own, finds its words where
 *   Machine.step does, and may read or write any place of the memory,
 *   the stack's too. Writing them costs a few stores, where leaving
 *   the code cost some 450 ns.
 * - A routine leaves before it has changed anything, so Machine.step
 *   can run the whole instruction: when an address is out of the
 *   memory, the divisor is 0, or a word to be written is a block's
 *   (Word.table), which must then be forgotten. *)

(* [make single]: each routine's opcode and code; single: they always go
 * to the way out (-jit-check, which looks after each block) *)
val make : bool -> (Opcode.t * Arm32_code.ins list) list
