(* tiny-machine's JIT (plan_nested_emulators_speed.md, step 2): runs of
 * tiny-cpu's instructions reached often become arm's code, which the
 * host runs itself. For tiny-machine built by mini-ml for arm: on
 * mini-9pi (the Pi 1, the Pi 2, QEMU, mini-qemu), and on a Linux arm
 * host. The interpreter (TinyMachineCPU.step_in, TinyMachineDevices's
 * ticks) is untouched and runs everything else; ticks asks here before
 * each step (TinyMachineDevices.jit).
 *
 *     ticks, at each step: jit mc lo hi off top k
 *       a block starts at the pc --> enter: the registers to the area,
 *                                    the block's code, the blocks that
 *                                    follow it, natively
 *       none                     --> 0, the interpreter's step; a pc
 *                                    reached 32 times is translated
 *
 *     addi r1, r1, -1         MOVW  4(R9), R0        r1, from the area
 *                             MOVW  $-1, R1
 *                             ADD   R1, R0, R0
 *                             MOVW  R0, 4(R9)        r1 written back
 *     ldw  r2, 8(r3)          the address, r3 + 8, in the window or
 *                             out: lo <= a < hi, a + off below top,
 *                             else out before it; the word of memory
 *
 * terminology:
 * A block is straight code from a place reached by the interpreter
 * often to a jal or a jalr, to an instruction the interpreter must do,
 * or to 64 instructions; a conditional branch inside it leaves when
 * taken, to the block of its target. The area is a Bigarray of the JIT's
 * own, out of the collector's heap so that the code reaches it at a
 * fixed address: the registers, the pc, the budget of instructions,
 * the window, and the table of the blocks by their physical address.
 *
 * design:
 * - Instruction for instruction what the interpreter does, so that a
 *   run with -jit gives the same console and disks as without: a block
 *   is entered only when the budget (what is left of the stretch's k)
 *   covers all its instructions, and the code leaves, the pc and the
 *   budget written, before what it does not do: an access outside the
 *   window (a device, a fault: the interpreter's), sys, div and rem
 *   (arm's division is the Pi 2's, not the Pi 1's), the machine's own
 *   instructions (csrr, wfi...). The time (mc.now) is ticks's.
 * - A block's code is kept by its physical address, and checks its
 *   words against memory when entered: a program loaded later where
 *   another was, or a program writing over its code, makes the block
 *   stale, and it is translated again.
 * - The registers live in the area while the code runs: R9 the area,
 *   R8 the memory, R7 R6 R5 the window's lo, size and off, R4 the
 *   budget, R0-R3 an instruction's work; R10 (mini-ml's value stack),
 *   R12 and R13 untouched.
 * - The code is a few forms of arm's instructions, encoded here, and
 *   written into one region of 16 MB that runs (Code_memory.region: a
 *   segment on Plan 9); when it is full every block is forgotten, as
 *   QEMU's tb_flush does, and translated again. Each is also Plan 9's
 *   text, which -jit-check has mini-asm's parser and mini-ld's encoder
 *   (Parser_asm, Link, Arm) encode, as mini-dotnet's JIT does (Jit_run),
 *   and compares. The text through them costs 1.7 ms a block, the
 *   words here next to nothing.
 * - Only the window of a stretch: the kernel's, a program's in one
 *   segment. The pages and the split segments (a shared text) have no
 *   window (TinyMachineDevices.window): their steps stay the
 *   interpreter's.
 *
 * others:
 * QEMU's TCG (Bellard, USENIX 2005) translates blocks through its own
 * intermediate code and chains them; mini-qemu's page (raspberry/web/jit)
 * translates ARM to JavaScript. *)

(* [attach caps ~checked]: from now, ticks runs the blocks
 * (TinyMachineDevices.jit), each block's words compared with mini-asm's
 * when checked. Linking this unit sets TinyMachineDevices.jit_attach to
 * it, which a front end's -jit and -jit-check call; where mini-ml cannot
 * run code it made (Code_memory.available), it says so and the
 * interpreter runs alone *)
val attach : < Cap.open_in > -> checked:bool -> unit

(* blocks translated, entered from the interpreter, and found stale *)
val stats : unit -> int * int * int
