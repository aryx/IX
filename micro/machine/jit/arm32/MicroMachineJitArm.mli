(* micro-machine's JIT for arm: the runs of u-IX's instructions reached
 * often become arm's 32-bit code, which the processor runs, in
 * micro-machine-jit (this directory's mkfile; make run-jit in micro/).
 * It is the machine's second for speed, after the page's in JavaScript
 * (../js/MicroMachineJitJs.mli), and the counterpart of tiny-machine's
 * (tiny/TinyMachine/jit/arm32/TinyMachineJitArm.mli). The interpreter,
 * Machine.step, stays the reference: it runs what is reached seldom,
 * the devices, and every instruction that fails.
 *
 *     Machine.run_by     native m, Machine.step m, native m...
 *       native           a block at pc: entered. Else the place is
 *                        counted, and translated when hot
 *     a block            its checks, its instructions, then through the
 *                        table (Word.table) to the next one, or out
 *                        when there is none
 *
 * What a block's code is, the stack's words in registers, is Translate's
 * (Translate.mli); here the blocks: when one is made, where its code
 * goes, how it is entered and left, and forgotten.
 *
 * design:
 * - A write to a word that a block has is found when it is made, by the
 *   table's word for it: the code leaves, and Word.store calls written,
 *   which forgets the blocks there. The page's JIT and tiny-machine's
 *   compare each block's words at each entry instead; here most of the
 *   writes are pushes, which go above the code and need no look.
 * - No count of the instructions left: nothing interrupts this machine.
 * - The counts are of the interpreter's steps: a place it reached 50
 *   times is translated (its run's first instruction gets there first).
 *   No other rule is needed, since a run translated is not stepped.
 *
 * -jit-check finds a wrong translation at its block: a second machine
 * runs by the interpreter what each block ran, and the two must have
 * the same registers and top of the stack; when they do not, the block
 * is said, its instructions and arm's. It is slow: u-IX's boot takes
 * minutes. *)

(* Linked, the unit sets Machine.jit, which micro-machine's -jit asks
 * for; where there is no code to make (Code_memory.available), or on
 * another processor, -jit says so and the interpreter runs alone. The
 * counts that -count says: blocks made, entered from the interpreter,
 * refused at their start, forgotten because written over, and the
 * instructions they ran. *)
val counts : unit -> string
