# Plan: tiny-ml on the ML benchmarks

The author (2026-12-05), reading `languages/ml/tests/speed.sh`'s table
of mini-ml, ocaml-light, OCaml 5 and tiny-ml on ocaml-light's
benchmarks and bench/'s: "ok so looks like tiny-ml and mini-ml could be
improved; let's write a plan document for both". mini-ml's half is
`docs/plans/plan_ml_benchmarks.md`, which has the table and the
programs.

**Status: proposed; item 0 done.** tiny-ml keeps its spirit (TinyML.mli: "one
machine and no optimization"); this plan is first about the programs
it cannot build, then about measuring its code fairly, and only last
about its speed, where each change must be small and measured.

## Where tiny-ml stands (2026-12-05, HEAD 1c9f5697)

First, tiny-ml built 7 of the 24 programs. Then the copies were
changed (the author: "maybe we can save the original in a .orig and
have the .ml slightly modified to make the comparison easier ... remove
[| |] array literal for instance and build them from a list and
Array.of_list"; bench/README.md): `Array.create` made `Array.make`,
the cases a match missed added, `Sys.argv` replaced by its defaults,
array literals made `Array.of_list [...]`; and bench/interp.ml, ix's
own, lost its or-patterns that bind names (left out of tiny-ml by
design) and its Printf. Now tiny-ml builds 12 and, since item 0, runs
all 12 right: tak, takc, taku, fib, sieve, bdd, soli, quicksort,
interp, maps, matrix and sched. The other 12 stop at these causes:

| cause | programs | in this plan |
|---|---|---|
| floats | fft, nucleic, costs, floats, samples | no: no floats in t-IX (decided 2026-12-01, plan_tiny_floats.md) |
| `Array.fill`, `List.fold_left2`, `Bytes.create`, `Bytes.init` | limbs, KB, Lex, pixels | **2** |
| `tiny-lk: jump too far (main)`: boyer's 900-line initializer | boyer | **2b**: a limit to lift in the tool |
| `Sys.time` | marshalling | no: the clock is a capability in ix |
| int32 literals (`0x428a2f98l`) | sha | debatable: TinyLibCore has Int32 (four bytes, no mul or of_string); the lexer reads no `l` suffix |

Its times in speed.sh are tiny-cpu's, an emulator, so they say little
about the code (tak: 161 ms against ocamlopt's 10.5). Instructions do:
speed.sh's second table since item 0, tiny-cpu -s against mini-ml
-O3's on arm64 (mini-5i -s), in millions, the programs linked as
tiny-os links them and run in 16 MB:

| program | mini-ml -O3 | tiny-ml | tiny / mini |
|---|---:|---:|---:|
| tak | 1.8 | 2.9 | 1.56 |
| takc (tak 50 times) | 91.4 | 143.1 | 1.57 |
| taku (tak on tuples) | 141.1 | 238.7 | 1.69 |
| fib | 57.9 | 98.3 | 1.70 |
| sieve | 23.6 | 49.7 | 2.10 |
| sched | 13.4 | 40.8 | 3.04 |
| bdd | 732.7 | 2,360.9 | 3.22 |
| maps | 11.0 | 35.5 | 3.24 |
| soli | 73.7 | 355.9 | 4.83 |
| interp | 20.4 | 126.3 | 6.20 |
| matrix | 26.9 | 173.3 | 6.44 |
| quicksort | 96.2 | 619.7 | 6.44 |

Two machines (tiny-machine's 32-bit words against arm64), so the ratios
are an order of magnitude, not a contest: about 1.6 on calls, 2 to 3
on allocation, 5 to 6.5 on loops over arrays, where mini-ml's -O3
hoists and shares the index arithmetic (Licm, Cse).

Since 2026-12-06 tiny-ml's code also has a time of its own:
tiny-arm64 (tiny/TinyMachine/compat/, apart in make loc) translates an
image to arm64 assembly that runs on the host, at about 1.7 arm64
instructions per tiny-machine one (mini-5i -s against tiny-cpu -s on
tak, fib, quicksort: the translation's cost, two instructions a load
or a compare-and-branch, five a return). speed.sh's tiny-arm64 column,
in ms, best of 5 (`COMPILERS="mini-ml tiny-ml tiny-arm64"`):

| program | ol-opt | mini-ml -O3 | tiny-arm64 | tiny-arm64 / ol-opt |
|---|---:|---:|---:|---:|
| tak | 11.0 | 11.0 | 11.3 | 1.03 |
| sieve | 27.2 | 25.5 | 32.3 | 1.19 |
| maps | 20.9 | 19.5 | 27.0 | 1.29 |
| fib | 18.5 | 22.0 | 41.0 | 2.22 |
| sched | 12.4 | 15.5 | 28.7 | 2.31 |
| takc | 22.8 | 30.3 | 55.2 | 2.42 |
| matrix | 15.4 | 16.0 | 47.9 | 3.11 |
| interp | 14.2 | 16.0 | 55.3 | 3.89 |
| taku | 20.0 | 44.9 | 82.2 | 4.11 |
| soli | 23.2 | 25.9 | 104 | 4.48 |
| quicksort | 25.8 | 38.6 | 155 | 6.01 |
| bdd | 124 | 205 | 745 | 6.01 |
| **geometric mean** | | 1.28 (16) | **2.71 (12)** | |

An upper bound of tiny-ml's code's time, the translation's cost
included; the order is the instructions' (loops over arrays last).

Then (2026-12-06) a.(i) and a.(i) <- v inline (TinyML Machine's
array_get and array_set, notes_tiny_opti_inventory.md's T23): under
tiny-prof, ml_array_get, index, wosize and ml_array_set were half of
quicksort's instructions. tiny-arm64, ms (ol-opt that run's):

| program | ol-opt | before | after |
|---|---:|---:|---:|
| quicksort | 24.3 | 155 | 74.8 |
| soli | 22.0 | 104 | 39.1 |
| matrix | 15.5 | 47.9 | 20.0 |
| interp | 15.1 | 55.3 | 37.7 |
| bdd | 134 | 745 | 598 |
| **geometric mean over ol-opt** | | 2.71 (12) | **2.06 (12)** |

The others moved less, and not all by arrays: takc, which has none,
went from 55.2 to 44.3 ms (its ol-opt 22.8 to 21.1), the machine's
load between the two runs. bdd's profile has no runtime function on
top since: its own functions are 62%.

Before item 0, speed.sh linked tiny-ml's programs with
TinyML_test.sh's main: no stack limits and halves of 65,536 words in
tiny-cpu's 1 MB. maps took 426 million instructions (the collector at
almost every allocation, two lists of 10,000 alive), bdd ran out of
memory, and sieve crashed (`tiny-cpu: illegal instruction`), which
showed a gap of tiny-ml's own (item 5).

## The items

### 0. Measure fairly (speed.sh, tiny-cpu): done (2026-12-05)

- speed.sh links a tiny-ml program as tiny-os does (tiny/Buildfile's
  LIBML): start, udivmod, libc, sys, the program, mlsys.o, the library,
  end.s last. mlsys.c's main lays the memory out from the arguments'
  place: the value stack after the program, with its limit, the
  machine stack at the top with its own, the heap's halves between.
- `tiny-cpu -m megabytes`: the memory's size (1 MB by default).
  speed.sh runs with `-m 16`, as `tiny-lk -a 16` gives a program under
  tiny-kernel; sieve's stack and bdd's tables need more than 1 MB.
- `tiny-cpu -s`: the instructions that ran, on stderr, as `mini-5i -s`
  (it was in TinyCPU.mli's "dropped:"). speed.sh prints the second
  table above from it, and gives tiny-ml its own timeout (300 s: bdd
  runs 2 minutes) and one run.

### 1. Array literals: `[| e1; e2 |]`

OCaml's core syntax, and any table written out in a program uses it.
The benchmarks' copies no longer need it (`Array.of_list [...]`),
but it stays a gap. A missing fundamental rather than a twist
(plan_tiny_fundamentals.md's sense): the lexer's `[|` and `|]`, the
parser's sequence of expressions, and the block built as a tuple's
is, with an array's tag (or `Array.of_list` on a list literal: fewer
lines, slower). Patterns `[| x; y |]` not needed by any program. About
15 lines and a test in languages/ml/tests/tiny/.

### 2. The library's missing functions

`Array.fill` and `Array.blit` (limbs), `List.fold_left2` (KB),
`Bytes.create` and `Bytes.init` (Lex, pixels). Only those programs use
(memory: copy only what is needed), each in TinyLibCore's module, the
.mli saying OCaml's behavior. About 15 lines. KB and Lex need item
1(a) of mini-ml's plan too, and Lex may need more after that.

### 2b. boyer's jump too far

boyer compiles, then tiny-lk refuses a jump in `main` that is out of
the instruction's range: its toplevel builds 100 lemmas, one long
function. A limit of the toolchain, to lift there (a long jump through
a register, or the branch made over the far one) rather than in the
program. First which jump: tiny-lk names only the function.

### 3. `Sys.argv` (a decision)

fib and bdd read optional arguments from `Sys.argv` (their copies
now use the defaults). t-IX's programs get
their arguments from TinyLibSystem's main, with the capabilities; a
`Sys.argv` would be a second way, for host-style programs. Either add
it to TinyLibCore (the arguments ml_run is given, as mlsys.c's
`u_args`), or not. Recommendation: not; t-IX's way is the capability,
and the benchmarks no longer need it.

### 4. Speed, small and measured

Only after 0, on its instruction counts. tiny-ml has no optimizer by
design; a change belongs here only if it is a few lines, or deletes
code (plan_tiny_twists.md's bar):

- **Tupled functions** (taku 2.13 against tak's 1.56): a function
  whose parameter is a tuple pattern, called with a tuple written out,
  takes the components without the block. The same idea as mini-ml's
  item 2; in tiny-ml perhaps 30 lines, to weigh against its gain.
- **sched (3.35) and matrix (6.44)**: tiny-prof's profile of each,
  then a list of what costs; matrix's gap is mini-ml's Licm and Cse
  (index arithmetic hoisted), which tiny-ml will not have. Probably no
  change, the gap recorded as the price of no optimizer. (Arrays
  inline since, T23: matrix 3.11 to 1.29 times ol-opt by tiny-arm64.)

Paused (2026-12-06): after T22 and T23 the author judged the numbers
good enough, tiny-ml 2.06 times ol-opt and tiny-cc 1.97 times gcc -O3
by tiny-arm64 (notes_tiny_opti_inventory.md's table), and put the
t-IX and m-IX literate documents first: optimizing has no end and can
cost the tiny and mini spirit. Speed work goes to make self and the
web versions of mini-qemu and tiny-machine. The leads left, each to
weigh by its lines if taken up again, ML and C (languages/c/tests/
speed.sh and bench/compcert/README.md for C's table):

- tiny-ml's taku (4.5 times ol-opt), the tupled functions above, and
  bdd (4.5), its own code now, no runtime function on top.
- tiny-cc's calls (qsort, fib, lists at 2.7 to 3.0 times gcc -O3):
  every argument goes through memory; the largest of these, a plan of
  its own rather than a commit.
- mini-cc's floating point: nbody 8.7 and perlin 9.6 times gcc -O3,
  slower than gcc -O0 there; to profile under mini-5i (library calls,
  conversions, or values kept in memory).
- mini-cc -O3 slower than its plain code on spectral (2598 against
  1897 ms), fib and integr a little: -O3 should never lose, probably
  one pass to find.

### 5. A deep recursion that does not allocate is not checked

sieve's `interval` (`min :: interval (min + 1) max`) goes 40,000
calls deep before its first allocation, on the way back. tiny-ml's
code checks the two stacks only when it allocates (ml_alloc's
`ml_vlimit` and `ml_slimit`, the cheap place), so this descent is never
checked: in 1 MB the value stack (24 bytes a frame here) grew past
the memory's top, tiny-cpu's addresses wrapped to 0 (CPU.addr), and
it wrote over the code. A program must say "stack overflow", not run
into its own code: a fundamental, as plan_tiny_fundamentals.md's.
Candidates: a check at each function's entry (a compare and a branch,
measured by the table above), or only in a function that calls
itself before allocating, or tiny-cpu's addresses not wrapping
(an error past the memory's end, which tiny-kernel's segments already
give a process under the kernel). To decide with the author.

## Order

0 is done (sieve and bdd run with it). Then 5 (a program that runs
into its own code), 2 and 2b (they turn rows of the table on), 1 as a
fundamental, 3 when the author decides, 4 last and only with its
measures.
