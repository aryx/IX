(* A tiny C compiler for tiny-machine, with an intermediate language of
 * its own.
 *
 * A file goes through these steps, each with its own type:
 *
 *     file.c
 *        | tokens     with #includes inlined and #defines expanded
 *        | the parser recursive descent producing typed trees, [expr]
 *        |            and [stmt], with conversions made explicit; each
 *        |            declaration gives [def]s, functions or globals
 *        | lower      turns a function's tree into stack machine
 *        |            code, an [ir] list (what -ir prints)
 *        | machine    turns that list into assembly, keeping the
 *        |            stack depth d in register rd; also makes the
 *        |            data of globals
 *     file.o holds the assembly lines, encoded by TinyLibMachine's
 *     assemble, for tiny-lk, and then tiny-cpu runs the program; with
 *     -S, file.s holds them as text
 *
 * Each step is a module in TinyC/. Its .mli has its types and its
 * functions. In the order they are compiled, which is also the best
 * order to read them:
 *
 *     Types.mli     C's types ([ty]), their sizes on TinyCPU, and [sym]
 *     Lexer.mli     the tokens ([token]) and the preprocessor
 *     Tree.mli      the typed tree: [expr], [stmt], [def]
 *     Lower.mli     the stack machine: [ir], and lower_function
 *     Parser.mli    declaration: from tokens to a declaration's [def]s
 *     Opti.mli      the optimizations, -O3: a pass on [ir], and the
 *                        choices machine asks for
 *     Machine.mli   machine and global: from [ir] and data to assembly,
 *                        TinyLibMachine.line#
 *
 * This file is the program around them: compile runs a definition
 * through lower and machine, and main loops over the declarations.
 *
 * Here is one function, int f(int a, int b) { return a + b * 2; }, as
 * printed by -ir and by the back end:
 *
 *     the stack machine   its stack, after   TinyCPU
 *                                            f:  addi sp, sp, -8
 *                                                stw  lr, 0(sp)
 *     param 0             &a                 addi r1, sp, 8
 *     load 4              a                  ldw  r1, 0(r1)
 *     param 4             a &b               addi r2, sp, 12
 *     load 4              a b                ldw  r2, 0(r2)
 *     imm 2               a b 2              li   r3, 2
 *     op * 4              a b*2              mul  r2, r2, r3
 *     op + 4              a+b*2              add  r1, r1, r2
 *     ret value                              mov  r13, r1
 *                                            ldw  lr, 0(sp); addi sp, sp, 8; ret
 *
 * Every argument arrives in memory, above the frame, and the result
 * goes in r13. A variable is accessed by pushing its address and then
 * loading it; a register is already an int, so only a char or a short
 * is extended. The cost is visible too: nine instructions, where an
 * optimizing compiler with both arguments in registers would need only
 * one, an add with a shifted second operand. That is -O0's code, the
 * default. -O3 (Opti.mli) reads a and b into registers once, and the
 * body is li r3, 2; mul r2, r4, r3; add r1, r5, r2 (TinyCPU's mul
 * takes no immediate).
 *
 * twin:
 * mini-cc (languages/c/), ix's full-size compiler, is a faithful
 * byte-for-byte twin of Plan 9's 5c and 7c: it has their front end,
 * their trees, their code generator, and a record per machine. This
 * compiler is what is left when the code only needs to be correct.
 *
 * mini-cc also has a stack machine, its simple back end
 * (languages/c/simple/, printed by -dir as this one's is by -ir), whose
 * contract is the behavior, as here; but its main back end is 5c's and
 * 7c's, with what this one leaves out: 7c's trees rewritten using
 * Sethi and Ullman's numbers, addressing modes, a register allocator, a
 * peephole pass, and an object file format.
 *
 * kept:
 * The language supported:
 * - char, short, int, long (4 bytes, as in Plan 9), signed and
 *   unsigned; pointers, arrays, structs (members, . and ->, but not
 *   passed by value); enums; void;
 * - globals with initializers (numbers, strings, addresses, and arrays
 *   of them); static, extern, typedef;
 * - functions and prototypes, a call checked against its prototype
 *   (as many arguments, more only after a ...; () is (void), not C89's
 *   unknown parameters), and calls to variadic functions;
 * - function pointers (C's inside-out declarators, and calls through
 *   any expression, as needed by t6's system call table);
 * - every operator, including op=, ++, --, ?:, casts, sizeof and the
 *   comma, with constant expressions folded (for an array size or a
 *   case);
 * - if, while, do, for, switch, break, continue, return and blocks;
 * - #include "file" and #define of a name.
 *
 * dropped:
 * Each of these would cost too much here: floats, unions, bitfields,
 * structs by value, goto, macros with arguments, and #if. long long is
 * dropped too, because TinyCPU's registers are 32 bits: a 64-bit value
 * would take two registers in the stack machine, and calls to the
 * runtime for its multiplication and division. A variable declared
 * long long is refused; a constant too wide for an int, or with the
 * suffix ll, is computed in 32 bits.
 *
 * twist:
 * What makes it small while still being a C compiler, where 5c's and
 * 7c's trees go straight to instructions:
 *
 * - {b A stack machine in between} (Lower): expressions become
 *   pushes and operations on a stack, and statements become labels
 *   and jumps; [-ir] prints it. The compiler plan left open the
 *   question of what an intermediate language buys compared to
 *   emitting machine instructions directly. Here is the answer: the
 *   front end knows nothing about registers or instructions, the back
 *   end knows nothing about C (Machine is the whole machine),
 *   each can be read and tested on its own, and another machine is
 *   just another back end (there was one for arm64, with 7c's
 *   convention, until plan_tiny_self_hosting.md). The price is code
 *   quality: no Sethi-Ullman ordering, no addressing modes, and a load
 *   or store for every variable reference.
 * - {b The stack is in registers.} The back end keeps the stack
 *   machine's stack in r1..r12 (depth d in rd), so a push is a li or
 *   an addi and an operation is one instruction on two registers, as
 *   in Wirth's compilers. Only a call needs to save the live values
 *   below its arguments, into the frame. An expression deeper than 12
 *   is refused.
 * - {b Types at parse time, trees as variants.} Each expression is
 *   built already typed, with its conversions made explicit (a Conv
 *   node, scaled pointer arithmetic). Statements are a tree too
 *   ([stmt]), which [lower] turns into stack machine code, so parsing,
 *   lowering and code generation are three separate walks, each over
 *   its own type. The operators are variants, split so that every
 *   match is exhaustive; [&&], [||] and [!] are expressed with [?:],
 *   and [while] with [for].
 * - {b Its own calling convention}, simpler than 7c's. Every argument
 *   is in memory, 4 bytes each, starting at 0(sp) of the caller, so a
 *   variadic function such as print walks them from the address of its
 *   last named argument. The result is in r13. The callee may use every
 *   register except sp.
 *
 * context:
 * Its usage, with examples, is in [help] in TinyC.ml, which is what
 * tiny-cc -h prints. It reads one C file and writes its assembly for
 * TinyCPU (TinyMachineCPU.ml), whose words and pointers are 4 bytes.
 * Its runtime is in runtime/ (built by TinyKernel/steps/Makefile):
 * start.s holds the program start and the system calls, udivmod.s holds
 * the unsigned division, and the rest of libc is C compiled by tiny-cc.
 * The library uses Plan 9's names (print, exits) and ANSI's rules: the
 * tests compare tiny-cc with the host's cc (TinyC_tests/host.h).
 *
 * tiny-lk reads what tiny-cc writes. tiny-cc compiles TinyML's
 * runtime (whose collector and primitives are in C), TinyKernel's
 * programs, and t6, a kernel in C, together with its own programs.
 * TinyML's code generator has the same design, a stack machine kept in
 * registers, for another language.
 *
 * exercises:
 * Each is cheap because the stack machine sits between the front end and
 * the machine:
 * - a second back end: arm32 (with 5c's calling convention, for mini-5i
 *   and the Pi1), or x86-64; the one for TinyCPU took 100 lines;
 * - running the stack machine: a 60-line interpreter of its code would
 *   give a second semantics against which to compare the back end;
 * - peephole passes on the stack machine code, each one a match on a list
 *   (McKeeman's idea): folding an operation on two constants,
 *   following a jump to a jump, removing a load right after a store
 *   to the same place;
 * - Sethi and Ullman's ordering: evaluating the deeper operand of an
 *   operation first keeps the stack shallower (useful with only 12
 *   registers);
 * - long long, as a value in a pair of registers; floats, as a
 *   second register class on the same stack (started once, then
 *   abandoned).
 *
 * cs-history:
 * C was created by Dennis Ritchie (Bell Labs, 1972), out of Ken
 * Thompson's B (1969), which was itself Martin Richards's BCPL (1967)
 * cut down to fit a small machine. B and BCPL had a single type, the
 * machine word; C got its types when the PDP-11 brought bytes and
 * words of different sizes. BCPL's compiler already stopped at code
 * for an abstract stack machine, O-code, with a small back end for
 * each computer. That is how BCPL moved from machine to machine, and
 * it is the plan of this compiler. Steve Johnson's portable C compiler
 * (late 1970s) did the same for C using trees, and it took C and Unix
 * beyond the PDP-11.
 *
 * modern:
 * A production compiler does not keep the values of an expression in
 * a fixed stack of registers. It gives every value a name, computes
 * where each one is live, and puts values that are never live at the
 * same time in the same register (graph coloring: Gregory Chaitin,
 * 1982; or linear scan). A variable then stays in a register for a
 * whole loop, whereas here it is loaded and stored at each use.
 *
 * others:
 * Several small C compilers were written to be read. Small-C (Ron
 * Cain, Dr. Dobb's Journal, 1980) compiled a subset of C and was the
 * first one many people typed in. lcc (from Fraser and Hanson's book)
 * matches trees against a description of the machine. Fabrice
 * Bellard's tcc (grown out of his OTCC of 2001) goes in one pass from
 * text to machine code in memory, with no intermediate language at
 * all. Rui Ueyama's chibicc (2019) builds a tree and then emits code
 * that pushes and pops the real stack, and it is written as a history
 * of small commits. chibicc is the closest to this compiler: its stack is the
 * machine's, while ours is in registers.
 *
 * comeback:
 * Pascal's P-code (Zurich, 1970s; interpreted by the UCSD system) was
 * also stack machine code placed between a language and the machines.
 * Optimizing compilers abandoned it in favor of code with named
 * values, three addresses per operation, and then SSA (as in LLVM),
 * where the uses of a value are easy to find and change. Stack code
 * came back as the format that gets shipped: the Java virtual machine
 * (1995), then WebAssembly (2017), because it is compact and can be
 * checked in one pass.
 *
 * references:
 *  - Niklaus Wirth, Compiler Construction (1996): registers used as a
 *    stack of the expression's values, and one-pass recursive descent
 *  - Ken Thompson, "Plan 9 C Compilers" (1990): the dialect, its
 *    names and its libc
 *  - Kernighan and Ritchie, The C Programming Language (1988),
 *    appendix A: the grammar followed here
 *  - R. Sethi and J. D. Ullman, "The Generation of Optimal Code for
 *    Arithmetic Expressions" (JACM, 1970)
 *  - W. M. McKeeman, "Peephole Optimization" (CACM, 1965)
 *  - C. Fraser and D. Hanson, A Retargetable C Compiler: Design and
 *    Implementation (1995): lcc, a C compiler whose machines are its
 *    back ends
 *)

(* Returns the code and the data of a definition. A function goes
 * through the stack machine's code to TinyCPU's; a global becomes
 * data. *)
val compile :
  Tree.def -> TinyLibMachine.line list * TinyLibMachine.line list

(* For -ir: a function's stack machine code, as text. *)
val show_ir : Tree.def -> string

(* Compiles a C file to a file of assembly; tiny-cc -h tells how. *)
val main :
  < Cap.open_in; Cap.open_out; Cap.stdout; Cap.stderr; .. > ->
  string array -> Exit.t
