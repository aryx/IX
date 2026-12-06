(* tiny-arm64: an image of tiny-machine's translated into arm64
 * assembly for Linux, so that t-IX's compilers' code runs at the host's
 * speed. tiny-cpu is an emulator, and its times say little about the
 * code (tak: 161 ms where ocamlopt's takes 10.5); its instruction counts
 * say more but are not a time. Translated, tiny-ml's and tiny-cc's
 * programs take their place in languages/ml/tests/speed.sh's table
 * (tiny-arm64) beside mini-ml's, ocaml-light's and OCaml 5's.
 *
 * The author (2026-12-06): "would be better to get a real time to
 * compare mini-ml to tiny-ml and ocaml compilers (and same for the C
 * toolchain ...). Maybe for t-ix we could have a program that convert
 * automatically a .texe to an arm64 binary (or arm64 assembly) that we
 * can then execute for real on this Linux machine or via mini-5i";
 * "(we could skip such code for make loc, counting it as a compat
 * category)". So it is in compat/, apart from t-IX's lines.
 *
 * How (a static translation, done once before the run):
 * - the guest's 16 registers in host registers (r0 is wzr), so most
 *   instructions become one: arm64's 32-bit w registers wrap as
 *   tiny-machine's do, and shift by a register's value modulo 32;
 * - the memory at x28, a guest address zero-extended into it
 *   ([x28, w16, uxtw]); 4 GB of addresses reserved, the memory's size
 *   usable, so that an access past it faults where tiny-cpu wraps;
 * - a branch to its target's label, a jal by bl (the host's return
 *   stack then predicts the jalr back), a jalr through a table of every
 *   word's translation;
 * - the three system calls and the start (the arguments where start.s
 *   expects them, TinyCPU's way) in a few lines of assembly: no C
 *   library, so mini-5i runs the program too (mini-5i -s: the arm64
 *   instructions).
 * Every word is translated, data too (its translation is never run),
 * since nothing in an image says where its code ends.
 *
 * The law (tests/TinyMachineArm64_test.sh): a translated program prints
 * what tiny-cpu prints and exits the same, on TinyCPU_tests/, tiny-cc's
 * TinyC_tests/, tiny-ml's languages/ml/tests/tiny/, and random programs
 * of every instruction. Two differences, by choice: a word's address
 * keeps its two low bits (tiny-machine ignores them; tiny-cc and tiny-ml
 * never misalign a word), and an address past the memory faults. A
 * program that writes its own code runs the old code.
 *
 * The cost of translating rather than compiling: about 1.7 arm64
 * instructions per tiny-machine one (tak 1.82, fib 1.68, quicksort
 * 1.66, by mini-5i -s against tiny-cpu -s). A load takes two (the
 * address, then the access; a compiler's takes one), a compare and
 * branch two, a call two or three, a return five. So the times are an
 * upper bound of what tiny-ml's code would take compiled to arm64.
 *
 * Why GNU's assembler (gcc -nostdlib -static), not ix's mini-asm and
 * mini-ld: their arm64 has no CSET, no register-offset load, and no
 * label's address in data (the jump table); each could be added there.
 *
 * cs-history:
 * Binary translation: DEC's FX!32 (1996) ran x86 programs on the Alpha,
 * translating what an emulator had profiled; Bellard's QEMU (2005)
 * translates a block at a time, when first run, through a small
 * intermediate language; Apple's Rosetta 2 (2020) translates an x86-64
 * program to arm64 ahead of time, as here, and falls back to a
 * translation at run time for code it could not see. A static
 * translator's hard part is to find the code, and the targets of the
 * indirect jumps: here every word is translated, and the table maps
 * any word.
 *)

(* the translation of an image, for a memory of the given size in
 * bytes: the whole assembly file *)
val program : int -> string -> string

val main :
  < Cap.stdout; Cap.stderr; Cap.open_in; Cap.open_out; .. > ->
  string array -> Exit.t
