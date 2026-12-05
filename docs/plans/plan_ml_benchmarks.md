# Plan: mini-ml on ocaml-light's benchmarks

The author (2026-12-05): "~/ocaml-light has some ml benchmark,
comparing on fib.ml, and a few other programs ocamlc vs ocamlopt and so
on. languages/ml/tests/bench have also a few, but would be good to
include all the ocaml-light one and to then compare the speed of
mini-ml to ocaml-light, ocaml5, and also now tiny-ml", "ideally one can
run a script and get the summarized numbers"; then, reading the table:
"ok so looks like tiny-ml and mini-ml could be improved; let's write a
plan document for both". tiny-ml's half is
`tiny/docs/plans/plan_tiny_ml_benchmarks.md`.

**Status: proposed; item 1 done.** Done before it: ocaml-light's
test/ benchmarks copied in `languages/ml/tests/bench/ocaml-light/`
(bench/README.md), and `languages/ml/tests/speed.sh`, which builds
each program with every compiler that can, checks its output against
ocaml-light's ocamlopt's, and prints a table of milliseconds and each
compiler's geometric mean over ocamlopt's.

## Where mini-ml stands (2026-12-05, HEAD 1c9f5697, arm64, -O3)

`COMPILERS="mini-ml ol-opt ocaml5-opt" speed.sh`, best of 5 runs, on
the Altra box (others' sessions running; a few percent of noise):

| program | mini-ml | ocaml-light ocamlopt | OCaml 5 ocamlopt | mini-ml / ocamlopt |
|---|---:|---:|---:|---:|
| fft | 127 | 35.3 | not built | **3.60** |
| taku | 54.3 | 20.2 | 22.6 | **2.69** |
| takc | 35.6 | 21.1 | 23.6 | **1.69** |
| soli | 30.3 | 21.3 | not built | 1.42 |
| sched | 15.4 | 11.4 | 14.3 | 1.35 |
| quicksort | 37.0 | 29.3 | not built | 1.26 |
| fib | 16.1 | 14.4 | 16.7 | 1.12 |
| tak, limbs, matrix | | | | 1.00 to 1.03 |
| maps, sieve | | | | 0.87 to 0.89 |
| marshalling | 3,622 | timed out | 836 | **4.33** (OCaml 5's) |
| bdd, boyer, nucleic, KB, Lex | refused | | | |
| **geometric mean** | | | | **1.23 (11 programs)** |

bench/'s own programs that ocaml-light cannot build (costs, floats,
interp, pixels, samples, sha) are within 0.8 to 1.3 of OCaml 5's.
Without -O3 (run.sh's default, the first table of that day) the mean
was 1.67: `speed.sh` now passes -O3, as `mkfiles/config.rc` does.

So mini-ml is already near ocamlopt on most programs; this plan is
about the outliers and the programs it refuses.

## The items

### 1. The programs mini-ml refuses: done (2026-12-05), but Lex

Five of ocaml-light's twelve programs did not build: bdd, boyer,
nucleic and KB for "a match that misses a case" since 1c9f5697 (the
exhaustive check, OCaml's warnings 8 and 11 as errors) and then for
unused variables in match cases; Lex for 1.07's mutable strings and
parser tables. They also broke `make test-vs-ocaml-light`, which
built ~/ocaml-light/test directly.

The author: "we could rewrite some of the benchmark program ... maybe
we can save the original in a .orig and have the .ml slightly modified
to make the comparison easier". So the copies were changed (a case
added, an unused name made `_`, `Array.create` made `Array.make`,
`Sys.argv` and array literals removed for tiny-ml), each original kept
as `X.ml.orig`, and bench/README.md has the table of the changes and
their reasons. `make test-vs-ocaml-light` reads the copies.
(`[@@warning "-8"]` was not an option: ocaml-light's 1.07 parser reads
no attributes.)

Left: **Lex**, built by ocaml-light alone. Its grammar and scanner
come from ocaml-light's ocamlyacc and ocamllex, whose tables only
ocaml-light's Parsing and Lexing read. For mini-ml and OCaml 5,
speed.sh would make them with mini-yacc and mini-lex, and Lex's own
code would need its strings as bytes and `List.sort_bool` replaced.

### 2. Tupled functions: taku (2.69), and every `let f (x, y) = ...`

`taku` is `tak` with its three arguments in a tuple. ocamlopt compiles
a function whose parameter is a tuple pattern as a function of three
arguments (Lambda's `Tupled` kind) and a call with a tuple written
out as a call with three, so no tuple is allocated; mini-ml allocates
the tuple at each call and reads it back (grep finds no tupled
functions in languages/ml). taku goes from 2.69 to takc's 1.69 if
this is the whole gap; ix's own code has many `let f (a, b) = ...`.
Where: simple/Lower (or Opti) for a known function, the closure
entry taking the tuple apart for an unknown caller, as ocamlopt's.
Estimate 60-100 lines with the tests.

### 3. Calls: takc (1.69), fib (1.12), sched (1.35)

takc and fib are calls and integer arithmetic only. plan_ml_speed.md's
stage 1 did inlining and direct calls; what is left is the cost of a
call itself (the frame, its slots zeroed, the parameters stored and
loaded back on arm64?). To do: `count.sh` on takc (mini-5i -s against
ocamlopt's instructions under qemu-aarch64), then the disassembly of
`tak` side by side with ocamlopt's, and the difference listed before
any change.

### 4. fft (3.60): floats in arrays

fft's loops read and write `float array`s and call `sin` and `cos`.
Its output also differs from ocamlopt's in the last digits (a libm's
rounding: plan_ml.md leaves fft's comparison failing). The candidates,
to tell apart by a profile (mini-5i -prof on O=5, or count.sh):
a float boxed when read from an array and unboxed again
(plan_ml_floats.md's Unbox inside a loop), the bounds checks, or
goken's libm's sin and cos against glibc's. The fix depends on which.

### 5. Marshal's writer (4.33 of OCaml 5)

`marshalling` writes 5.7 MB ten times and reads it ten times: mini-ml
3.01 s to write and 0.49 s to read, OCaml 5 0.42 s and 0.31 s. The
reader is fine; the writer (lib_core/core/Marshal.ml, in ML since
plan_ml_features.md's item 3) is 7 times slower. Probably the sharing
table (a hash of each block seen); a profile first. The writer matters
beyond the benchmark: every mini-ml compile marshals its object
(plan_ml_speed.md's 2026-11-16 entry: Marshal's writer 5% of a
compile of Typing.ml).

### 6. soli, quicksort (1.26 to 1.42): arrays

Both are array loops with bounds checks (ocamlopt 1.07 checks too).
After 3 and 4, a count.sh comparison says whether anything is left.

## Not in this plan

- ocaml-light's bytecode (ol-byte in speed.sh) runs sieve and maps in
  13 s instead of 0.1 s: its ocamlrun's major heap grows by too small
  steps (`CAMLRUNPARAM=i=1M` gives 0.06 s). A bug of ocaml-light's, to
  record in docs/plans/bugs/ocaml_light.md if the author wants it
  fixed there.
- OCaml 5 refuses half of ocaml-light's programs (`Array.create`,
  `String.create`): that is OCaml's API change, not a measurement of
  mini-ml.

## Order

1 is done (four rows turned on, test-vs-ocaml-light repaired). Then 2
(the largest gap with a known cause), 5 (it speeds up every compile),
3 and 4 after their profiles, 6 last. After each: `speed.sh` again,
its table pasted below this plan's Status, and the ledger in
plan_ml_bootstrap.md for the lines.
