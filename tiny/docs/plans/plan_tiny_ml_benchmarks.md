# Plan: tiny-ml on the ML benchmarks

The author (2026-12-05), reading `languages/ml/tests/speed.sh`'s table
of mini-ml, ocaml-light, OCaml 5 and tiny-ml on ocaml-light's
benchmarks and bench/'s: "ok so looks like tiny-ml and mini-ml could be
improved; let's write a plan document for both". mini-ml's half is
`docs/plans/plan_ml_benchmarks.md`, which has the table and the
programs.

**Status: proposed.** tiny-ml keeps its spirit (TinyML.mli: "one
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
design) and its Printf. Now tiny-ml builds 12: tak, takc, taku, fib,
soli, quicksort, interp, maps, matrix and sched run right, and two
stop in the harness (below): sieve on the stack, bdd "out of memory".
The other 12 stop at these causes:

| cause | programs | in this plan |
|---|---|---|
| floats | fft, nucleic, costs, floats, samples | no: no floats in t-IX (decided 2026-12-01, plan_tiny_floats.md) |
| `Array.fill`, `List.fold_left2`, `Bytes.create`, `Bytes.init` | limbs, KB, Lex, pixels | **2** |
| `tiny-lk: jump too far (main)`: boyer's 900-line initializer | boyer | **2b**: a limit to lift in the tool |
| `Sys.time` | marshalling | no: the clock is a capability in ix |
| int32 literals (`0x428a2f98l`) | sha | debatable: TinyLibCore has Int32 (four bytes, no mul or of_string); the lexer reads no `l` suffix |

Its times in speed.sh are tiny-cpu's, an emulator, so they say little
about the code (tak: 143 ms against ocamlopt's 9.3). Instructions do:
tiny-cpu `-prof` summed, against mini-ml -O3's on arm64 (`mini-5i -s`),
in millions:

| program | tiny-ml | mini-ml -O3 | tiny / mini |
|---|---:|---:|---:|
| tak | 2.86 | 1.84 | 1.56 |
| takc (tak 50 times) | 143.1 | 91.4 | 1.57 |
| taku (tak on tuples) | 300.0 | 141.1 | 2.13 |
| sched | 44.9 | 13.4 | 3.35 |
| matrix | 173.5 | 26.9 | 6.44 |
| maps | 425.9 | 10.9 | 38.9 |
| maps, halves of 100,000 words | 85.2 | 10.9 | 7.8 |

Two machines (tiny-machine's 32-bit words against arm64), so the ratios
are an order of magnitude, not a contest. maps is mostly the harness:
`speed.sh` gives tiny-ml TinyML_test.sh's main (semispaces of 65,536
words), and maps keeps two lists of 10,000 alive, 60,000 words, so the
collector runs at almost every allocation; with halves of 100,000
words it does five times less work.

sieve crashes (`tiny-cpu: illegal instruction`) where the others print
the primes below 40,000: `interval` recurses 40,000 deep, and the
harness's main sets neither `ml_vlimit` nor `ml_slimit`, so the stack
grows over the program instead of raising "stack overflow". tiny-os's
main (runtime/ml/mlsys.c) sets both. To confirm with a main that sets
them. bdd says "Fatal error: out of memory": its tables do not fit the
harness's two halves of 65,536 words.

## The items

### 0. Measure fairly (speed.sh, tiny-cpu)

- speed.sh's tiny-ml main as mlsys.c's: both stack limits set, and the
  largest semispaces tiny-cpu's 1 MB of memory holds after the code
  and the value stack, as tiny-os gives a process. sieve then says
  "stack overflow" (or passes), maps measures the code.
- `tiny-cpu -s`: the instructions a run executed, on stderr, as
  `mini-5i -s` (about 5 lines; today `-prof` writes a file to sum).
  speed.sh then prints a second table, tiny-ml's instructions against
  mini-ml's, the numbers above, instead of the emulated milliseconds.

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
  change, the gap recorded as the price of no optimizer.

## Order

0 first (the numbers of everything after depend on it; sieve and bdd
run with it), then 2 and 2b (they turn rows of the table on), 1 as a
fundamental, 3 when the author decides, 4 last and only with its
measures.
