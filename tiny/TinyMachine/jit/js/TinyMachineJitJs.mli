(* tiny-machine's JIT for the web page (docs/plans/done/plan_web_speed.md):
 * runs of tiny-cpu's instructions reached often become JavaScript
 * functions, which the browser's own JIT compiles to the host's code.
 * For tiny-machine built by js_of_ocaml (TinyMachineWeb, the page; the
 * node benchmark, tests/TinyMachine_bench.sh -jit). It is the ARM32
 * JIT's twin (../arm32/TinyMachineJitArm.mli): the same hook
 * (TinyMachineDevices.jit), the same blocks, the same contract, with
 * JavaScript text where that one has ARM's words. The interpreter is
 * untouched and runs everything else.
 *
 *     ticks, at each step: jit mc lo hi off top k
 *       E.run, in JavaScript:  the place counted; hot, its block made
 *                              (E.miss, here); the blocks that follow,
 *                              run while the budget covers them
 *       none                   0, the interpreter's step
 *
 *     addi r1, r1, -1          R[1] = (R[1] + -1) | 0;
 *     ldw  r2, 8(r3)           i = (((R[3] + 8) & am) - lo) >>> 0;
 *                              if (i >= size) { leave before it }
 *                              R[2] = M32[(base + i) >> 2];
 *
 * terminology:
 * As the ARM JIT's: a block is straight code from a place reached
 * often to a jal or a jalr, a branch, an instruction the interpreter
 * must do, or 64 instructions; a taken branch leaves it. The window is
 * the stretch's: the addresses [lo, hi) that reach memory below the
 * devices, moved by off. R is the registers' Int32Array (their
 * Bigarray's data), M8 and M32 the memory's bytes and words.
 *
 * design:
 * - Instruction for instruction what the interpreter does
 *   (TinyMachineCPU.step_in): the same console and screens with or
 *   without it. A block is entered only when the budget covers all of
 *   it; it leaves before an access outside the window and before what
 *   it does not translate (sys, the machine's own instructions).
 * - A block's function begins by comparing the memory's words with
 *   the words it was made from (literals in its text): a program
 *   loaded where another was, or writing over its code, makes it
 *   stale, and it is made again. So one function serves every place
 *   with the same words (a program loaded again elsewhere).
 * - The loop that goes from block to block is JavaScript too (E.run):
 *   a call from OCaml for a whole stretch, not one a block.
 *
 * others:
 * mini-qemu's page translates ARM to JavaScript the same way
 * (machine/raspberry/jit/js/Jit.ml): text made into a function by
 * new Function, the table of blocks and the hot counts in JavaScript. *)

(* from now, ticks runs the blocks (TinyMachineDevices.jit): the page
 * calls it, unless its address says jit=0 *)
val start : unit -> unit

(* [attach caps ~checked], start for a front end's -jit: linking this
 * unit sets TinyMachineDevices.jit_attach to it (the node benchmark's
 * tiny-machine). [checked] is the ARM JIT's -jit-check, which has no
 * meaning here: refused. *)
val attach : < Cap.open_in > -> checked:bool -> unit

(* blocks made, entered from the interpreter, found stale *)
val stats : unit -> int * int * int
