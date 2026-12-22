(* micro-machine's JIT for the web page (docs/plans/done/plan_web_speed.md,
 * step 3): runs of u-IX's instructions reached often become JavaScript
 * functions, which the browser's own JIT compiles to the host's code.
 * For micro-machine built by js_of_ocaml (MicroMachineWeb, the page;
 * MicroMachineBench, its measure under node). It is t-IX's page's JIT
 * (tiny/TinyMachine/web/jit/TinyMachineJitJs.mli) for a stack machine:
 * the same blocks, the same table, the same contract with the
 * interpreter (Machine.step), which runs everything else.
 *
 *     the host's loop        run mem regs k, after a jump: the
 *                            instructions it ran (0: one step of
 *                            Machine.step's)
 *     a block's function     the stack in memory as Machine's (sp and
 *                            fp in locals), each check before the
 *                            instruction that would fail it
 *
 *     LOCAL 2                a = fp - 12 | 0; if (a out) leave;
 *                            if (sp - 4 < lim) leave; sp = sp - 4 | 0;
 *                            W(sp, L(a));
 *
 * design:
 * - Instruction for instruction what Machine.step does, as js_of_ocaml
 *   compiles it (ints of 32 bits, words of 31): the same consoles and
 *   screens with or without it.
 * - An instruction that would fail (a bad address, the stack's limit,
 *   a division by zero) leaves the block before it: Machine.step runs
 *   it again and says the error. So do those the JIT does not
 *   translate: the devices (IO), HALT, BLIT, FILL and CMP.
 * - A block's function compares the memory's words with those it was
 *   made from: u-IX compiles and loads its modules while it runs.
 * - Only the memory and the registers: the module knows no Machine.t
 *   (each host makes its own Machine.ml), so the host's loop copies
 *   pc, sp and fp in and out. *)

(* from now, run works; false where there is no JavaScript *)
val start : unit -> bool

(* [run mem regs k]: from regs = [|pc; sp; fp; limit|], with mem the
 * machine's memory, the instructions of the blocks that follow each
 * other, k at most; regs' first three set as after them. 0: none ran,
 * the next instruction is Machine.step's. *)
val run : bytes -> int array -> int -> int

(* to find a wrong translation (MicroMachineBench -check): one block a
 * run; the instructions of the block at an address *)
val single : bool ref
val listing : bytes -> int -> string

(* blocks made, runs entered, blocks found stale, instructions run by
 * them *)
val stats : unit -> int * int * int * float
