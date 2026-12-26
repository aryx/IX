# Notes: u-IX's machine, an ML machine, and how far from a real one

The author (2026-12-09): "for the machine, the opcodes looks very
similar to the OCaml bytecode ... and quite different from what one
would expect from a machine. Maybe Oberon had a more classic machine
target. I wonder if it's possible to make the u-IX machine closer to a
real machine (just analyze and report), while still not requiring an
extra language". Then: "let's write down this analysis and comparison
to lilith somewhere, maybe a notes, and start a plan document for the
possible transition" (`../plans/done/plan_classic_machine.md`).

These notes describe the machine as it was then. The plan is done
(2026-12-12): micro-machine now knows words, not ML. Its 48
instructions are CONST, LOCAL, GLOBAL and their stores; LOAD and
STORE at a byte offset, LOADX and STOREX (base + 4 index + offset),
LOADB and STOREB; arithmetic and comparisons on words; JUMP, JUMPZ,
JUMPNZ, JUMPI; x86's CALL, ENTER, LEAVE and RET; SP, FP and their
stores; IO, BLIT, FILL, HALT; and EXT, the prefix of a big operand,
an instruction being one word (`../machine.md`). Since 2026-12-26 a
jump's operand is a distance, and a store at the address -4 calls a
device, in the place of IO and HALT; BLIT, FILL and CMP are loops, or a
copier beside the processor; and a timer's interrupt and the faults call
the kernel. It has 44 instructions. Option 1 of section
3 below, a stack processor, was taken; option 2, registers, was not.

## 1. What the machine is

micro-machine (`../machine.md`) is a stack machine of 32-bit words
whose instructions are chosen for u-ML: an abstract machine for ML,
the small cousin of OCaml's bytecode (Leroy's ZINC machine, whose
`CLOSURE`, `ENVACC`, `MAKEBLOCK`, `PUSHTRAP` ours resemble). Being a
stack machine is not what sets it apart from a real one; knowing ML
is. Its 62 instructions by what they know:

| what the machine knows | instructions | on a machine that knows only words |
|---|---|---|
| tagged ints (n is the word 2n+1) | CONST of ints, ADD SUB MUL DIV MOD NEG, LT LE GT GE, JUMPF on the int 0 | the compiler tags and untags: a + b is a + b - 1, a < b compares words |
| allocation, and the collector | ALLOC, MAKE, MAKESTR; the machine calling Heap.refill itself, a nested loop of steps (`callback`) | compiled code bumps hp and, past hl, calls the collector, an ordinary function |
| closures and calls | ARG, CLO, ENV, CALL and TAILCALL of a closure, RET | a jump and link to an address; the closure's code read from its field 0; a calling convention the compiler keeps |
| blocks' headers | TAG, SIZE, ISINT | a load, a mask, a shift |
| exceptions | PUSHTRAP, POPTRAP, RAISE | a word holding the innermost handler; sp and fp restored by compiled code |
| types, for the kernel | OBJ and ADDR (nothing at run time), PEEK POKE PEEKB POKEB, SP | loads and stores; sp a register |
| what any machine has | LOCAL, SETLOCAL, GLOBAL, SETGLOBAL, POP, DUP, FIELD, SETFIELD, GETIDX, SETIDX, GETBYTE, SETBYTE, AND OR XOR, shifts, EQ NE, JUMP, JUMPT, IO, BLIT, FILL | the same |

That is a third of the instructions, and most of Machine.ml's logic
beyond decoding: `alloc` and `callback`, `call`, `raise_`, the tags'
`of_int` and `to_int` at every arithmetic step.

## 2. What Wirth's systems ran on

- **Lilith (ETH, 1980), M-code.** Wirth's workstation before Oberon
  was microprogrammed (bit slices) to run M-code, a byte-coded stack
  code made for Modula-2: its procedure calls kept Modula-2's frames
  and static links, as ours keep u-ML's closures. So Wirth's own
  precedent is the one micro-machine follows: a machine made for its
  language, a compiler kept short by a stack code. M-code knew
  Modula-2's calls; it knew no tagged values and no collector,
  Modula-2 having neither.
- **Ceres (ETH, from 1986).** Oberon's first machine was a commercial
  processor, the NS32032, a CISC: the compiler targeted a real
  machine.
- **RISC5 (Project Oberon, 2013).** Wirth's last machine, designed
  with the book and run on an FPGA: 16 registers, about twenty
  instructions (register arithmetic and shifts, load and store of a
  word or a byte, conditional branches, branch and link, and floats).
  Emulators of it are a few hundred lines of C. Its compiler (ORG) has
  no register allocator: the registers are the stack of an
  expression's operands, taken and given back in order, so that the
  code generator is hardly longer than a stack machine's.
- **Oberon's collector** is run from the central loop, between
  commands, when the stack is empty: its roots are the modules'
  globals, found through type descriptors, and the stack is never
  scanned. u-IX cannot do that: micro-ml compiling itself needs
  collections in the middle of a long computation, so u-IX scans the
  stack, which must hold only values and words outside the heap.

Others: the Lisp machines and Smalltalk's (Dorado, the Alto's
microcode) were made for their language, like Lilith; the
Transputer, the Burroughs B5000 and Forth chips such as the J1 were
stack machines in hardware that knew only words.

## 3. Two ways closer, neither with a second language

In both, micro-ml emits the machine's words, as now. What the machine
did for ML becomes either sequences the compiler emits or u-ML code
written over Mem, as Heap already is: no assembler, no C.

**1. A stack processor of words**, some 25 instructions: a constant;
load and store of a word or a byte at an address; load and store at
fp + k; arithmetic, shifts and comparisons on words; jump,
jump-if-zero, call (to an address on the stack, the return address
pushed) and return; sp and fp read and set; IO; BLIT and FILL, block
moves as many processors have. The compiler stays a generator of
stack code (decision 2's reason). What it gains:

- the machine knows nothing of ML, as Lilith knew nothing of
  collectors: the boundary between machine and language is where a
  real system has it;
- the oddest piece goes, the machine calling back into u-ML: the
  allocator, compiled code, calls the collector as a runtime does;
- Mem's instructions become loads and stores; OBJ and ADDR, types
  only, vanish into the compiler;
- the roots stay exact: the stack still holds values, return
  addresses and frame pointers, as long as the compiler never leaves
  a raw address or an untagged int on it across a call.

Estimated (not measured): micro-ml +250 lines (tags, allocation,
calls, exceptions, tail calls), the machine -120 (allocation, the
callback, calls, traps, tags); each u-ML operation 2 to 3 times the
instructions, so the emulator that much slower.

**2. A register machine after RISC5.** The most real: the same
machine could run on an FPGA board, as Project Oberon's does. A fixed
32-bit encoding with fields to decode; the code generator Wirth's,
the registers a stack of operands, saved around calls; at a point
that may collect, the live values on the stack so that the roots stay
exact. Perhaps +400 lines in micro-ml, and it reopens decision 2,
which set t-IX's ARM-like CPU aside for that very cost.

**Option 1 is the first half of option 2**: the ML taken out of the
machine is needed by both; registers can follow. Hence the plan's
order.

## 4. What the comparison says about u-IX

micro-machine is the Lilith of u-IX: a machine made for its language,
which makes its compiler short and its kernel shorter still (the
collector is called by the hardware). Its price is the one Wirth paid
with Lilith and left with Ceres and RISC5: the machine is part of the
language's implementation, not a machine one would build otherwise,
and what it does for ML is hidden from the reader of u-IX's code,
behind an instruction. A classic machine shows it: the tag in every
addition, the bump of hp, the frame of a call, the handler's chain,
written by the compiler where the reader can see them, as t-IX's and
m-IX's native compilers do.
