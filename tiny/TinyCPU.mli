(* tiny-cpu runs the CPU alone, the way a user program runs: its
 * memory is plain memory, and a system call is handled by the host,
 * which provides three of them (exit, write and read), the three that
 * start.s (in runtime/c/) makes. So a program compiled by tiny-cc runs
 * here with its libc. Those calls' registers, the usage and some
 * examples are in help, which is what tiny-cpu -h prints.
 *
 * Those three are enough for a filter: a program that reads its input,
 * writes its output and says by its status how it went. Memory needs
 * no call (no brk): all of it is the program's, so malloc, or tiny-ml's
 * allocator and collector, simply take it. That is why the tests run
 * so many programs here: tiny-cc's and tiny-ml's test programs, the
 * browser laying out a page, troff printing one, the editor's screen
 * driven by keys read from the input.
 *
 * The CPU itself is not in this file; this file is only its command
 * line. The instruction set, the interpreter and their invariants are
 * in TinyMachineCPU, the module to read first (its .mli describes the
 * design). They live there because TinyMachine runs the same CPU with
 * devices and a kernel, where sys traps to that kernel instead of to
 * OCaml.
 *
 * The image is made by tiny-lk -raw: the objects are placed one after
 * the other, their labels share one namespace, and the first object is
 * at address 0, where the CPU starts.
 * The arguments are put where the main of a C program expects them
 * (the convention of tiny-cc, in start.s): the strings go at the top
 * of memory, and sp points to argc, followed by argv. argv[0] is the
 * name of the image.
 *
 *     2^20, the top       the argument strings, each followed by a 0
 *     (-m n: n * 2^20)
 *     sp + 8              argv[0] ... argv[n-1], their addresses, a 0
 *     sp + 4              argv: sp + 8
 *     sp, 8-aligned       argc: n
 *       ...               the stack, growing down
 *       ...               whatever the program does with the rest
 *     0                   the image: the first word of the first
 *                         object, where the pc starts
 *
 * There is no header and no loader: the image is simply the first
 * bytes of memory. The questions that an executable header answers
 * (where to load it, where to start, how much memory) are answered
 * here by three constants: at 0, from 0, and all of it. tiny-lk's
 * default output, a texe, is for tiny-kernel, which runs many programs
 * at once: its header says how much memory the program wants and how
 * long its text is (made read-only when the kernel pages); the program
 * still starts at 0. tiny-cpu would run a texe's header as
 * instructions.
 *
 * twin:
 * mini-5i (machine/), the same program built around an ARM, which
 * follows Plan 9's 5i (principia's machine/5i). It reads an ELF header
 * to get the same three answers, because that is what the Linux kernel
 * does. 5i is also a debugger, with db's commands (:b, :c, :s, in
 * cmd.c), and a profiler ($ip counts every instruction by its address,
 * then sums the counts by function; see iprofile in stats.c). Here the
 * two are programs of their own: tiny-cpu writes the counts (-prof)
 * for tiny-prof, and the debugger is tiny-kernel's debug
 * (TinyDebugger), not the emulator's. mini-5i handles all the calls of
 * a whole system, Linux's or Plan 9's; tiny-cpu handles three (exit,
 * write and read).
 *
 * dropped:
 * mini-5i's -t and -y are left out; they print each instruction as it
 * runs, and each system call. A program on tiny-cpu is watched through
 * its output, or run under tiny-kernel with its debug. -s is kept, the
 * count of the instructions that ran (without mini-5i's speed): how
 * languages/ml/tests/speed.sh compares tiny-ml's code with mini-ml's. With three calls there are no files, processes or
 * clock, so a program that opens a file runs only on tiny-machine,
 * under the kernel. *)

(* Loads the bytes of an image and runs it with its arguments, doing
 * its system calls here, and returns its exit status. With a profile,
 * each instruction run is counted into it (-prof); when the bool is
 * true, their number is said on stderr at the end (-s). *)
val interpret :
  < Cap.stdin; Cap.stdout; Cap.stderr; .. > ->
  TinyMachineCPU.profile option -> bool -> Common.blob ->
  string list -> int

(* main() is the program. It takes its arguments (its name first; -h
 * tells how), and it exits with the image's exit status. *)
val main :
  < Cap.stdin; Cap.stdout; Cap.stderr; Cap.open_in; Cap.open_out; .. > ->
  string array -> Exit.t
