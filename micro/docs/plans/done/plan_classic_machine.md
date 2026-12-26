# Plan: micro-machine as a classic machine (`micro/machine/`)

Status: proposed, 2026-12-09; started 2026-12-11 (step 0); done
2026-12-12, steps 0 to 7, then loads and stores and x86's calls;
registers not taken (step 8). Extended 2026-12-26 with steps 9 to 13,
closer to a real machine at little cost in speed, all done the same day
(step 13 before step 12). What could come next is at the end. To start after stage 6 of `plan_micro_ix.md` and before stage 7's
applications.

The author (2026-12-09): "for the machine, the opcodes looks very
similar to the OCaml bytecode ... and quite different from what one
would expect from a machine. [...] I wonder if it's possible to make
the u-IX machine closer to a real machine [...] while still not
requiring an extra language". Then: "start a plan document for the
possible transition". The analysis, and the comparison with Lilith,
Ceres and RISC5, is `../../notes/notes_machine.md`.

## The goal

A machine that knows words, not ML: tagged ints, allocation, closures,
blocks' headers and exceptions move out of micro-machine into
micro-ml's code generator and into u-ML code over Mem. Not a second
language: micro-ml emits every word, as now. Option 1 of the notes,
a stack processor of some 25 instructions; option 2, registers after
RISC5, is decided after it, option 1 being its first half.

## Rules

- **Each step keeps everything passing**: the corpus under OCaml and
  micro-ml, the errors, the boot, the screen's scenarios (their
  screens unchanged), and the fixpoint (`tests/self.sh`, in `make
  test`). A step that breaks the fixpoint is not done.
- **Old and new side by side within a step**: a new instruction comes
  in, the compiler moves to it, then the old one goes, in the same
  step and commit.
- **Measured before and after**, by a script kept in the repo
  (`micro/tests/measure.sh`, step 0): the lines of the machine and of
  micro-ml, the instructions run by the corpus, `self.sh`'s and the
  screen scenarios' times.
- The collector's roots stay exact: at any call, and so at any
  allocation, the stack holds only values (tagged ints and block
  addresses) and words outside the heap. The compiler untags into a
  temporary only between two calls.

## Steps

0. **Measures.** `micro/tests/measure.sh`: an instruction count by
   opcode (micro-machine `-count`, a few lines), the corpus's total,
   the times of self.sh and of the scenario system, the lines. The
   baseline is recorded in this plan.
   Done (2026-12-11), the author: "I'm tempted to do 3; the opcodes
   are too close to a Zinc", and "I accept slower click for a while".
   `-count` now says each opcode's count too (`Machine.counted`).
   The baseline:

   | | |
   |---|---:|
   | Machine.ml, Compile.ml | 460, 887 lines |
   | the corpus (16 programs) | 42,575,845 instructions |
   | the boot to the screen | 535,712,055 |
   | the speed session (speed.sh) | 612,355,736 |
   | self.sh (micro-ml compiling itself in u-IX) | 17 s |

   The most run, boot and session: ENV 183 M, ARG 146 M, CONST 144 M,
   CALL and RET 86 M each, JUMPF 75 M, LOCAL 68 M, ALLOC 61 M, GLOBAL
   50 M, EQ 39 M, LT 29 M, FIELD 21 M, ADD 19 M: calls and their
   frames, more than arithmetic.
1. **Ints untagged by the machine.** ADD, SUB, MUL, DIV, MOD, NEG and
   the comparisons work on words; micro-ml emits the tagging (`a + b
   - 1`, `(a - 1) * (b asr 1) + 1`...) and compares words directly
   (tagging keeps the order). CONST takes a word. JUMPF tests the
   word of false. The largest change in instructions run; measured.
   Done (2026-12-11). The machine's ADD ... ASR, NEG and the
   comparisons are on words, a comparison giving the word 1 or 0, and
   JUMPF and JUMPT are JUMPZ and JUMPNZ, tests of 0: the machine has
   no more false. ISINT gives the low bit, as step 2 has it. micro-ml
   makes each argument the word the instruction wants once pushed
   (`Compile.untag`: n by an asr, 2n by a sub), then tags the result:
   a + b is A + (B - 1), a * b is (A - 1) * (B asr 1) lor 1. A
   condition (`Compile.cond`: if, while, a guard) jumps on a
   comparison's 0 or 1, through not, && and || (the parser's ifs of
   true and false), so a bool is made only as a value; JUMPF's 75 M
   became JUMPZ's 65 M and JUMPNZ's 18 M. The measures:

   | | before | after | |
   |---|---:|---:|---:|
   | Machine.ml, Compile.ml | 460, 887 | 461, 982 | +96 lines |
   | the corpus | 42.6 M | 51.5 M | +21% |
   | the boot | 535.7 M | 570.8 M | +6.5% |
   | the speed session | 612.4 M | 695.3 M | +13.5% |
   | self.sh | 17 s | 19 s | |
   | micro-ml's image | 239,264 bytes | 256,996 | +7.4% |

   The corpus pays most (garbage.ml and tailcalls.ml count in loops).
   micro-ml has taken 96 of the plan's 250 lines, the machine none
   of its -120 yet: steps 2 to 6 remove instructions from it.
2. **Blocks' headers.** TAG, SIZE, ISINT become a load of the header
   (FIELD -1), a mask and a shift, and `land 1`. GETIDX, SETIDX,
   GETBYTE, SETBYTE take a raw index, computed by the compiler.
   Done (2026-12-12). TAG, SIZE and ISINT are gone: micro-ml reads a
   tag as FIELD -1, AND 255, a size as FIELD -1, LSR 10, and tests an
   int by AND 1. GETIDX, SETIDX, GETBYTE, SETBYTE and FILL take a
   base, an index and their operand, all words: the address b + 4(i +
   k), or b + i + k for a byte, s.[i] being GETBYTE 4 (the string's
   length word), its byte then tagged. The rule of exact roots also
   showed a hole left by step 1: an argument untagged under a later
   one that calls (`f x * g y`'s 2f(x) while g runs) could be taken
   for a block's address. micro-ml untags such an argument in its slot
   once all are pushed (`Compile.push_prim`, `Compile.simple`). The
   measures:

   | | step 1 | step 2 | |
   |---|---:|---:|---:|
   | Machine.ml, Compile.ml | 461, 982 | 459, 1033 | +49 lines |
   | the corpus | 51.5 M | 58.2 M | +13% |
   | the boot | 570.8 M | 738.7 M | +29% |
   | the speed session | 695.3 M | 728.0 M | +4.7% |
   | self.sh | 19 s | 24 s | |
   | micro-ml's image | 256,996 bytes | 273,740 | +6.5% |

   The boot pays for its lexing: GETBYTE's 17 M each untag the index
   and tag the byte (6 instructions more), and a constructor's test
   reads the header (3 more). micro-ml has taken 146 of its 250 lines.
3. **Mem as loads and stores.** PEEK, POKE, PEEKB, POKEB are the
   machine's loads and stores of step 2; OBJ and ADDR vanish (the
   compiler emits nothing); SP becomes the register's read.
   Done (2026-12-12). PEEK, POKE, PEEKB, POKEB, OBJ and ADDR are gone.
   micro-ml untags Mem's addresses and words: Mem.peek a is FIELD 0
   of a, Mem.poke SETFIELD 0, Mem.peek_byte and poke_byte GETBYTE 0
   and SETBYTE 0 of the base 0 (pushed before the arguments), each
   result tagged; Mem.obj is the untag alone, Mem.addr the tag. SP
   pushes the register's word, and IO and BLIT take and give words
   too, so that no instruction but HALT, MAKE and MAKESTR (step 6)
   reads an int. The measures, with a new one: the instructions of
   self.sh's run, since the host was too loaded to time it (24 to 34
   s for the same build):

   | | step 2 | step 3 | |
   |---|---:|---:|---:|
   | Machine.ml, Compile.ml | 459, 1033 | 449, 1051 | +8 lines |
   | the corpus | 58.2 M | 58.2 M | |
   | the boot | 738.7 M | 743.7 M | +0.7% |
   | the speed session | 728.0 M | 728.0 M | |
   | self.sh's run | 1,954 M | 1,969 M | +0.7% |
   | micro-ml's image | 273,740 bytes | 279,256 | +2% |

   micro-ml has taken 164 of its 250 lines, the machine 21 of its
   -120 back.
4. **Calls.** CALL jumps to an address and pushes the return address;
   the compiler reads a closure's code from its field 0, keeps the
   closure and the argument in the frame itself (ARG, CLO, ENV become
   LOCAL and FIELD), and TAILCALL becomes the frame's words moved then
   a jump. RET pops to the return address.
   Done (2026-12-12). ARG, CLO, ENV and TAILCALL are gone, JUMPI (pop
   an address, jump there) is new. CALL pops a code address, pushes
   the return address and fp, and jumps: micro-ml calls a closure by
   `DUP; FIELD 0; CALL` (`Compile.call`). The callee reads its argument
   and closure as LOCAL -4 and -3, a free variable as LOCAL -3, FIELD
   k. A tail call stores the new argument and closure in those slots,
   pops the caller's locals (micro-ml knows how many: the env's depth),
   and jumps by `LOCAL -3; FIELD 0; JUMPI`. RET 2 drops the argument
   and the closure; the hook's callback still makes a frame itself
   (step 6). The measures:

   | | step 3 | step 4 | |
   |---|---:|---:|---:|
   | Machine.ml, Compile.ml | 449, 1051 | 440, 1076 | +16 lines |
   | the corpus | 58.2 M | 70.7 M | +21% |
   | the boot | 743.7 M | 942.4 M | +27% |
   | the speed session | 728.0 M | 996.6 M | +37% |
   | self.sh's run | 1,969 M | 2,529 M | +28% |
   | micro-ml's image | 279,256 bytes | 368,184 | +32% |

   The dearest step yet: each call is three instructions where it was
   one, a free variable two, a tail call six. From the baseline, the
   boot is 1.76 times, the session 1.63. A mitigation for later, in the
   compiler: a call of a known function (a toplevel's, a let rec's)
   to its code's label, without the FIELD 0, as compilers for real
   machines do. micro-ml has taken 189 of its 250 lines, the machine
   30 of its -120 back.
5. **Exceptions.** The innermost handler's address in a global word
   (`trap`, as the machine's register is now); PUSHTRAP and POPTRAP
   compiled as pushes and stores; RAISE as the handler's sp and fp
   restored, then a jump: a few instructions emitted, or a function of
   u-ML's runtime called. An uncaught exception: the runtime prints it
   and halts, as the machine does now.
   Done (2026-12-12). PUSHTRAP, POPTRAP and RAISE are gone, and the
   trap register with them (a state has 9 registers); FP, SETFP and
   SETSP are new, a real machine's moves of its registers. The chain's
   word and the exception raised are the header's words 5 and 6, at
   fixed addresses, so that a module compiled in u-IX reaches them as
   the image does. micro-ml pushes a handler by `CONST h; FP; GLOBAL
   20; SP; SETGLOBAL 20`, pops it by reloading the chain's word and a
   slide, and raises by `SETGLOBAL 24; GLOBAL 20; SETSP; SETGLOBAL 20;
   SETFP; JUMPI` (`Compile.push_trap`, `Compile.raise_`), the handler
   then pushing `GLOBAL 24`. An image's code runs under a handler of
   last resort, `Stdlib.uncaught_`, which prints the name and exits
   with 2, as the machine did; the collector's hook must not raise. The
   measures:

   | | step 4 | step 5 | |
   |---|---:|---:|---:|
   | Machine.ml, Compile.ml | 440, 1076 | 414, 1125 | +23 lines |
   | the corpus | 70.7 M | 70.7 M | |
   | the boot | 942.4 M | 951.6 M | +1.0% |
   | the speed session | 996.6 M | 996.6 M | |
   | self.sh's run | 2,529 M | 2,591 M | +2.5% |
   | micro-ml's image | 368,184 bytes | 384,976 | +4.6% |

   micro-ml has taken 238 of its 250 lines, the machine 56 of its
   -120 back. Step 6 will pass the 250, not the 375 of the rule.
6. **Allocation.** hp and hl in global words of the image (or
   registers read and set, decided in the step); the compiler emits
   the bump and the test, and past hl a call of Heap.refill, now an
   ordinary function. ALLOC, MAKE, MAKESTR, the hook, `callback` and
   `in_hook` go; the image's header loses its hook. The collector's
   rule that it never allocates stays, checked by a test rather than
   by the machine.
   Done (2026-12-12). ALLOC, MAKE and MAKESTR are gone, and with them
   hp, hl, the hook, `callback` and `in_hook`; HALT takes a word, so no
   instruction knows ints. hp and hl are the header's words 7 and 8,
   the collector a closure in word 2, and word 9 the address of
   allocate, code the image holds once (`Compile.allocate`): called
   with a block's bytes, it moves hp past them, calling the collector
   first past hl, and returns the old hp, where micro-ml's code stores
   the header and the fields from their slots (`Compile.alloc`). The
   image's code sets hl to the machine's limit and the collector to
   `Stdlib.out_of_memory_` at its start; Heap's init makes it
   `Heap.refill`, an ordinary function, which stops the machine when
   the block still does not fit, or when called again before it
   returns: the collector's rule, checked in u-ML. Array.make and the
   strings are u-ML over a primitive alloc of a block's bytes and
   header (`Stdlib.alloc_`).

   The step showed that the measures until now left out the collector:
   the machine ran it by `callback`, outside `-count`'s loop. garbage.ml
   ran 283 M instructions at step 5, not the 39.5 M counted. Step 5
   counted again with every instruction (a machine changed for it):

   | | step 5, all | step 6 | |
   |---|---:|---:|---:|
   | Machine.ml, Compile.ml | 414, 1125 | 327, 1203 | -9 lines |
   | the corpus | 314.6 M | 371.3 M | +18% |
   | the boot | 1,055.8 M | 1,994.7 M | +89% |
   | the speed session | 1,274.2 M | 2,644.5 M | +108% |
   | self.sh's run | 4,608 M | 9,001 M | +95% |
   | micro-ml's image | 384,976 bytes | 634,696 | +65% |

   An allocation of n fields was one instruction and is 26 + 3n now:
   the call of allocate and its 16, the header's store, each field's
   DUP, LOCAL and SETFIELD, the slide. Inlined, as compilers for real
   machines inline the bump and call out only past hl, it would be some
   8 fewer and the image larger (the first try, all inline, made it
   986 KB). The machine is 327 lines from 460, past its -120; micro-ml
   has taken 316 lines, past the 250, short of the 375 of the rule.

   After step 6, the author: "let's do those two fixes", the two
   mitigations above, in micro-ml alone. Both were measured:

   | | step 6 | known calls | and allocation inline |
   |---|---:|---:|---:|
   | the corpus | 371.3 M | 363.1 M (-2%) | 348.8 M (-6%) |
   | the boot | 1,994.7 M | 1,968.5 M (-1%) | 2,108.1 M (+6%) |
   | the speed session | 2,644.5 M | 2,626.4 M (-1%) | 2,362.6 M (-11%) |
   | self.sh's run | 9,001 M | 8,857 M (-2%) | 10,991 M (+22%) |
   | micro-ml's image | 634,696 bytes | 625,352 | 842,864 |

   Known calls (done, 2026-12-12): a call of the function itself or
   of a toplevel function of the module, whose slot keeps its static
   closure, is `CONST code; CALL`, a tail call `JUMP code`
   (`Compile.callee`), one instruction fewer, two for a tail call: a
   small gain everywhere, +34 lines. The allocation inline (hp's test
   and bump at each block, the collector called past hl) is not kept:
   the programs run faster (the session -11%), but the code is a third
   larger, and micro-ml, which compiles the boot and itself, keeps
   that much more in its heap, its collections dearer: the boot +6%,
   self.sh +22%. The author's choice, between the screen's speed and
   the compiler's. micro-ml has taken 350 lines, close to the 375.
7. **The instruction's word.** Optional: an opcode and its operand in
   one word (8 bits and 24), as real instruction sets encode, instead
   of two words; the text form unchanged.

   Done (2026-12-12): 8 bits of opcode, 23 of signed operand; a label
   or a bigger operand takes an EXT's word first, its top 8 bits
   (machine.md). The text form is unchanged; micro-machine's assembler
   sizes an instruction as micro-ml's (Compile.fits). Counted as one
   instruction with its EXT:

   | | known calls | step 7 |
   |---|---:|---:|
   | the corpus | 363.1 M | 363.5 M |
   | the boot | 1,968.5 M | 1,929.6 M (-2%) |
   | the speed session | 2,626.4 M | 2,616.6 M |
   | self.sh's run | 8,857 M | 8,639 M (-2%) |
   | micro-ml's image | 625,352 bytes | 362,080 (-42%) |

   The smaller code makes micro-ml's heap smaller and its collections
   cheaper. The machine is 346 lines (+19), micro-ml 1,270 (+383 from
   the baseline): past the 375, and the author raised the budget
   ("commit, raise budget").

   Then (2026-12-12) the memory instructions renamed as a real
   machine's loads and stores: FIELD k is LOAD 4k, an offset in bytes
   as RISC5's LDW has, SETFIELD STORE; GETIDX and SETIDX are LOADX and
   STOREX, a base + 4 index + offset as x86 addresses; GETBYTE and
   SETBYTE LOADB and STOREB. The same instructions run; Compile.field
   and setfield keep micro-ml's words.

   Then (2026-12-12, the author: "let's do the call convention") the
   call as x86's: CALL pushes only the return address; the callee's
   ENTER pushes fp and sets it, LEAVE drops the frame, RET n pops the
   return address and n words. The result, which x86 keeps in a
   register, is stored in the argument's slot before LEAVE
   (Compile.return); a tail call is LEAVE then a jump, the closure
   read under the return address. The frame's slots are unchanged.
   A call costs 3 instructions more (ENTER, SETLOCAL, LEAVE):

   | | loads and stores | x86's call |
   |---|---:|---:|
   | the corpus | 363.5 M | 399.1 M (+10%) |
   | the boot | 1,923.3 M | 2,173.7 M (+13%) |
   | the speed session | 2,616.6 M | 2,950.6 M (+13%) |
   | self.sh's run | 8,639 M | 9,931 M (+15%) |
   | micro-ml's image | 362,180 bytes | 375,596 |

   The machine knows no closure now, nor what a frame holds. The
   machine is 348 lines, micro-ml 1,287 (+400).
8. **Decision: registers?** With the numbers of steps 1 to 7, the
   author decides whether to go on to option 2 (RISC5's registers as
   an expression stack) or to stop at a stack processor. Its own plan
   if so.

   Decided (2026-12-12), the author: "let's not move to registers but
   we can add the possibility in the plan". The machine stays a stack
   processor; registers are below, under what could come next.

## Closer to a real machine (2026-12-26)

The author: "now that we have JIT for web and a bit for tiny-machine
/dev/microcpu maybe can get closer to a real RISC machine and further
away from a still a bit zinc-like abstract machine without losing
perf? Analyze and report", then of the report: "ok I like this plan;
we used to have a plan for classic micro machine or something; we can
probably extend it with those new plans".

What the machine still has that no real one does: operands on a stack,
the instructions IO and HALT, jumps to absolute addresses that take
two words, blocks of memory filled, copied and compared by one
instruction, words of 31 bits, and no timer. (Steps 9 to 13 did all but
the stack and the 31 bits.)

### What was measured

On the Linux arm64 machine (Ampere Altra), 2026-12-26. The boot runs
600 M instructions: 17 s by the interpreter, 2.3 s by arm's JIT.

**Registers would not make it faster.** `micro/tests/registers.sh`
counts how often the boot runs each address, and estimates the same
code on a RISC like tiny-cpu (16-bit immediates, a branch that
compares). It is a model, not a compiler:

| the code generator | instructions | code size (before step 9) |
|---|---:|---:|
| Wirth's: an expression's operands in registers, fp kept | +20% | +7% |
| without fp, the locals known in registers within a block | -1% | -6% |
| and leaf functions without a frame, stores put off past branches | -9% | -12% |

ENTER, LEAVE, RET n and an operand such as `ADD 2` already do much in
one instruction. Two existing machines agree with this: five small
programs, by micro-ml on micro-machine and by tiny-ml -O3 on tiny-cpu,
ran 38% to 124% more instructions on tiny-cpu for four of them, and
34% fewer for the fifth (a sieve). The compilers and the runtimes
differ too, so this is only a hint. An instruction interpreted costs
47 ns there and 28 ns here. With a JIT the difference is small, since
arm's keeps the stack's words in registers within a block. Without one
(the Mac, whose processor does not run arm32's code, and t-IX's own
interpreter, `/dev/microcpu` included), u-IX would be slower.

**The JIT loses its time where it stops.** A tight loop runs at some
0.7 ns an instruction, and the boot at 4 ns on average. The boot
leaves the JIT's code 2.15 M times for an instruction that is not
translated, at about 450 ns each, so about 1 s of its 2.3 s (an
estimate from the cost of one exit):

| CMP | IO | MOD | BLIT | FILL | DIV |
|---:|---:|---:|---:|---:|---:|
| 1,080 k | 324 k | 270 k | 236 k | 199 k | 42 k |

**Words of 32 bits** would save the JIT 5% of the boot and 10% to 20%
of the loops, but the ints of tiny-ml and of js_of_ocaml need the 31
bits. They stay.

### Steps

9. **Jumps relative to pc.** The operand of JUMP, JUMPZ and JUMPNZ is
   the distance from the instruction to its target, as in every RISC,
   in words, so that it reaches 16 MB. (In bytes it would reach 4 MB,
   less than the code area of a machine of 64 MB, which a long session
   of modules loaded again can fill.)
   It fits in the instruction, so the EXT before each of them goes
   away: 10% of the boot's instructions have one. CALL keeps an
   absolute address, because a function's code also has to be a value.
   A prototype, on the boot and the session: the image 3.6% smaller,
   the interpreter 1.1% slower, arm's JIT 1% faster, which is within
   the noise, and the same screens.
10. **The devices in memory, IO and HALT gone.** A device's call has
   four words: the device, the operation, and two arguments. If each
   were a register to store into, each store would leave the JIT's
   code. So the device takes one store, as the mailbox by which a
   Raspberry Pi's processor speaks to its GPU: the four words are a
   message in memory, here on the stack, and the program stores the
   message's address at the address -4, the last word of the address
   space, where RISC5 has its devices too. The device writes its
   answer in the message. This costs nothing to the other stores:
   the address -4 already fails the check of the memory's end, in the
   interpreter and in both JITs. HALT becomes the console's operation
   0, which exits already.

   Steps 9 and 10 done (2026-12-26), in the interpreter, both JITs, the
   assembler, and tiny-machine's `/dev/microcpu`. HALT and IO are gone,
   47 instructions left. An operand -4 is one word, so a device's call
   is `SP; SETGLOBAL -4; POP 3`, two instructions more than IO. The
   boot and the session (speed.sh's), before and after, the best of 3
   runs for the interpreter and of 5 for the JIT, taken in turn:

   | | before | after | |
   |---|---:|---:|---:|
   | the boot's image | 393,548 bytes | 379,732 | -3.5% |
   | instructions | 711.1 M | 713.5 M | +0.3% |
   | the interpreter | 20.5 s | 20.2 s | -1.5% |
   | arm's JIT | 3.07 s | 2.68 s | -12.5% |

   The screens and the consoles are the same. The JIT gains more than
   the prototype of step 9 did, and the reason was not looked for. The
   web's JIT was not timed against the old one.
11. **CMP, FILL, BLIT, DIV and MOD without leaving arm's JIT.** This
   is the largest gain known for the JIT, up to 0.8 s of the boot's
   2.3 s. FILL and BLIT could then become a device that copies memory,
   as a real machine's DMA.

   Done (2026-12-26). Each of the five is a routine in arm's code, made
   once (`machine/jit/arm32/Routines.ml`, 236 lines, which the budget
   does not count). A block writes its stack's words in memory and
   jumps to the routine, which jumps to the next block. The best of 5
   runs, taken in turn:

   | arm's JIT | step 10 | step 11 | |
   |---|---:|---:|---:|
   | the boot | 2.15 s | 1.28 s | -41% |
   | the boot and the session | 2.65 s | 1.67 s | -37% |
   | the code left, both | 2.51 M times | 0.51 M | -80% |

   What still leaves the code is mostly the devices' calls. The web's
   JIT still leaves for BLIT, FILL and CMP: not measured. FILL and
   BLIT are still instructions.
12. **A timer, and the traps.** Its interrupt stops a loop that never
   ends, which hung u-IX. The author (2026-12-26): "one nice test would
   be to have in the Tool pane a function that loop indefinitely and see
   how before it would hang the whole thing but after the time interrupt
   and some of it handled in the kernel [...] it would instead display
   an error after some time in the Log".

   Done (2026-12-26), after step 13. The machine calls the kernel's
   handler when its timer, a count of instructions, reaches 0, and for a
   fault: a bad address, a full stack, a division by zero
   (`docs/machine.md`, "The traps"). `kernel/Trap.ml` makes an exception
   of each, raised in the command, and keeps the timer off the collector,
   a file's write and the compiler. The Launcher has the test:
   `Utils.forever ()` held u-IX until it was killed (60 s waited), and
   now gives `exception Trap.Too_long` in the Log after 200 million
   instructions; `Utils.deep 0` gives `exception Stack_overflow`. The
   phrases clicked after them run (`micro/tests/screen/forever`).

   An exception between any two instructions is the hard part, so
   `micro/tests/traps.sh` stops the same work after 1 instruction, then
   2, and so on to its end, and runs it whole after each. The JITs stop at
   the interpreter's instruction: half of `random_test.py`'s programs now
   hash the pc of each trap (5,000 programs, no difference).

   | the boot and the session | step 13 | step 12 | |
   |---|---:|---:|---:|
   | instructions | 748.1 M | 766.0 M | +2.4% |
   | arm's JIT | 1.75 s | 1.80 s | +2.9% |
   | the web's JIT, under node | 21.3 s | 21.4 s | +0.5% |

   The instructions are the boot's, which compiles 2.6% more source. The
   interpreter took 3 to 9% longer on a busy host. The times are the best
   of 12 runs for arm (CPU time) and 2 for the web. The threads are not
   preempted: the timer only ends one that runs too long.
13. **No BLIT, FILL or CMP.** The author (2026-12-26): "does it make
   sense to have a BLIT opcode? or CMP? or FILL? does RISC have such
   instructions?" It has none: they are loops of loads and stores, and
   a DMA controller copies what is large.

   Done (2026-12-26): 44 instructions. The three are loops in
   `Stdlib`, and from 16 bytes a copy or a fill asks the copier,
   devices 8 and 9 (`docs/machine.md`). A LOAD gives 31 bits of its
   word, so a loop cannot copy any four bytes at a time; the collector
   copies the words of a block of values by a loop, since these are of
   31 bits. The routines of step 11 for the three are gone
   (`Routines.ml`, 236 lines to 106).

   In the boot and the session, before: CMP ran 1.08 M times, 84% of
   them decided at the first byte; BLIT 0.28 M times and FILL 0.33 M,
   95% of them on fewer than 32 bytes. Plain loops took 16.3% more
   instructions. Three changes brought that to 4.9%: `=` on strings
   looks at the lengths, then the first byte; make_string_ no longer
   fills what its callers write; micro-ml does not tag a word that it
   untags at once (`Prims.untag`).

   | the boot and the session | step 11 | step 13 | |
   |---|---:|---:|---:|
   | instructions | 713.5 M | 748.2 M | +4.9% |
   | the interpreter | 20.0 s | 21.2 s | +6.0% |
   | arm's JIT | 1.65 s | 1.74 s | +5.8% |
   | arm's JIT, the boot alone | 1.26 s | 1.30 s | +3.2% |
   | the web's JIT, under node | 22.5 s | 20.9 s | -7.1% |

   The times are the best of 7
   runs (3 for the web, 1 for the interpreter), old and new in turn or
   side by side.

Registers, if they are wanted later for their own sake, should be
tiny-cpu's instruction set rather than a new one: u-IX could then
perhaps use t-IX's two JITs instead of its own (about 1,500 lines),
for a new code generator (+400 lines was the estimate).

## What is measured, and the budgets

The machine is 844 lines now (decision 12 kept it); the estimate is
about -120 for it and +250 for micro-ml (`notes_machine.md`, 3), with
the instructions run by a u-ML program 2 to 3 times as many. The
emulator's speed is then the risk: drawing (0.7 s for a whole screen
now) and self-compilation (59 s) slow down in proportion. Mitigations,
after the steps and measured: superinstructions in the emulator
alone (a tagged add recognised and run as one step), keeping the
instruction set classic.

## Risks

- **Exact roots.** An untagged int or an address into the middle of a
  block left on the stack at a call would be taken for a value or
  moved wrongly by the collector. Rule above; a test of the collector
  under each step (`garbage.ml`, `tailcalls.ml`, self.sh).
- **Exceptions and tail calls** are where the frame layout is most
  delicate: steps 4 and 5 run the corpus's `exceptions.ml`,
  `tailcalls.ml`, and the fixpoint.
- **The kernel's Mem** changes meaning (step 3): Heap, Disk, Screen,
  Command and Toplevel rely on it; the screen's scenarios check them.
- **Size.** If micro-ml grows past the estimate by more than half,
  the step stops and the author decides.

## What could come next

Not started; the author decides each. The machine now knows words,
loads and stores, jumps and x86's calls; what is left of a host's
convenience is its devices, and what is left to win is speed.

1. **Memory-mapped devices.** IO pops a device, an operation and two
   words and calls the host, and HALT stops it with a status: no real
   processor has either. RISC5, ARM and MIPS reach their devices by
   loads and stores at reserved addresses, the top of memory on
   RISC5. IO and HALT would go, and the registers width, height and
   screen become device words, leaving pc, sp and fp; Mem and
   micro-ml's start code would LOAD and STORE there. The cost: a test
   of the address in every load and store, one comparison at best.
   The author (2026-12-12): "let's not do 1 for now". Taken up again
   on 2026-12-26 as step 10, which costs the other stores nothing.

2. **Speed.** Since step 5 the boot went from 1,056 M instructions to
   2,174 M, the speed session from 1,274 M to 2,951 M: ML out of the
   machine, then x86's calls. A count of the boot and the session
   (5,124 M instructions; each pc's count, a pair counted by its
   first instruction when it does not jump) says where they go:

   | | instructions | share |
   |---|---:|---:|
   | the allocate routine (65 M calls, 19 each) | 1,232 M | 24.1% |
   | CONST n then ADD, ASR, OR, SUB, LSL, AND, EQ... | 504 M | 9.8% |
   | of which CONST 1; ASR, an untag | 220 M | 4.3% |
   | x86's calls: ENTER, SETLOCAL and LEAVE, 187 M calls | about 560 M | 11% |
   | LOCAL -3; LOAD k, a free variable or allocate's bytes | 192 M | 3.7% |
   | DUP; LOCAL k; STORE k, a block's field set | 184 M | 3.6% |

   So, by gain (the first two done 2026-12-14, the boot from 1,796 M
   instructions to 1,496 M: allocate makes no frame and untags its bytes
   once, the caller reading the block's end at hp; and an instruction's
   operand, when not 0, is its second one):
   - **The allocate routine.** It takes its bytes as an int, so it
     untags them twice; its bytes as a word would do (a small number
     is outside the heap, a root the collector skips), tagged only on
     the way to the collector: 4 instructions of its 19. Inline, the
     fast path saved the calls but grew micro-ml's code by a third
     and its collections with it (the measures above, after step 6):
     only for blocks of one or two fields, perhaps.
   - **Immediate operands**, as RISC5's ADD r, r, imm: `CONST n; ADD`
     becomes `ADD n`, each arithmetic instruction and comparison
     taking its second operand from the instruction when the operand
     is not 0 (or by a bit of the opcode). A peephole in
     Compile.emit, which sees the CONST it follows (a label between
     them stops it); some 10% of the instructions.
   - **Known calls** (done 2026-12-15, not in the count above): `f a
     b` made a closure for `f a`, 95% of the blocks the boot
     allocated. A function of n parameters now has code that takes
     them at once, called directly when the compiler knows the
     function and the call gives all n (`Compile.apply`), as OCaml's
     compiler does. The boot from 1,550 M instructions to 631 M, for
     about 110 lines in Compile.ml.

     What is left of it, counted after (the boot and Help.md opened,
     631 M instructions): 1.7 M blocks allocated, of which 346 k (20%)
     are closures that a call returns at once, `f a` on the way to `f
     a b` when f is not known, and 206 k other closures; 12.8 M calls
     are direct, 0.67 M through a closure. In the source, 39 partial
     applications of a known function, about 140 known functions
     passed as values, 32 calls of 2 arguments or more of a function
     not known (16 in List), 289 anonymous `fun a b ->`, which stay
     curried. So OCaml's caml_applyN, the closure keeping its
     function's arity and a call of n arguments checking it, would
     save some 14 M instructions (2%), for 20 to 40 lines; forbidding
     partial application, about as many lines and no speed. Neither
     was done. What the boot runs now is mostly the frame: LOCAL 163 M
     (26%), SETLOCAL 51 M, and ENTER, LEAVE and RET for each call.
   - **The calls**: a function that calls nothing and has no handler
     needs no frame if its slots are read from sp (`SP; LOAD`), as
     compilers for x86 omit the frame pointer; more lines in micro-ml
     for a depth that moves with each push.
   - The emulator's superinstructions (above, the budgets): the
     machine unchanged, the emulator running a frequent sequence as
     one step; no gain in instructions, only in the emulator's time.

3. **Registers** (option 2 of `../../notes/notes_machine.md`, step 8):
   RISC5's 16 registers used as an expression stack, as Wirth's
   compiler does; values in registers, a call saving them. Closest to
   t-IX's machine, a new code generator with register allocation, its
   own plan; the author (2026-12-12) did not take it.

4. **After the traps** (step 12, 2026-12-26). A key that stops
   the running command, ^C, is done (the same day, gap 8 of
   `../plan_micro_fundamentals.md`). What is left:
   - The web page's test (`micro/tests/MicroMachineWeb_test.py`) run by
     CI: step 9 broke the page, and nothing said so until the test was
     run by hand. It needs Chrome, and takes about a minute.
   - arm's JIT timed on a real Pi 1 or 2: it was only timed on an arm64
     host.
   - Threads that the timer interrupts to run another: possible now, but
     the code relies on a thread keeping the machine until it yields, so
     what threads share would need locks. Not before a program needs
     it.

