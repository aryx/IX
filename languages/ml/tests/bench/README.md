# The benchmarks of mini-ml

Programs for measuring mini-ml's code against ocamlopt's (count.sh):
calls (fib, tak) and allocation (maps). Small enough to be counted
instruction by instruction under QEMU.
Loops, each a program's of ix's, its loop alone (bench.sh: mini-ml's
code by itself, arm and arm64): pixels (bytes: mini-doom's to_rgba),
limbs (integers in arrays: lib_crypto's Montgomery product), samples
(floats in a record and arrays: lib_audio's sine instrument).
floats (the three ways a float is boxed: mini-virtuaracing's Render,
plan_ml_floats.md).
sha (int32s: lib_crypto's Sha256, the hash of TLS's handshakes; on arm
an int32 is a block, plan_ml_speed.md's stage 4).
interp (matches: a stack machine's step on a variant of 14
constructors, an expression tree evaluated and simplified, as tiny-ml's
machine and mini-ml's passes; Lower's jump tables, plan_ml_speed.md's
4d).
marshalling: Marshal's writing and reading, timed (its seconds on stderr).
matrix (a loop's index arithmetic: a product of flat matrices, i * n
the same at each turn, c's index for its read and its write; ssa/Licm
and ssa/Cse, plan_ml_speed.md's stage 3).
interp is written for tiny-ml too since 2026-12-05 (below): its array
literal is `Array.of_list [...]`, its two or-patterns that bind a name
(`a, Num 0 | Num 0, a -> a`) are two cases each, and it prints with
`print_int` (tiny-ml has no Printf). The work it measures is the same.

## ocaml-light/: ocaml-light's benchmarks

ocaml-light's `test/` benchmarks (OCaml 1.07's, INRIA's), copied from
~/ocaml-light/test: fib, takc, taku, sieve, quicksort, fft, soli,
boyer, bdd, nucleic, KB (Knuth-Bendix completion) and Lex (1.07's
ocamllex, run on testscanner.mll). Their .out are test/Results's, an
exit line added for run.sh. Left out: alloc.ml (it loops forever) and
Moretest/ (tests, not benchmarks).

`../speed.sh` times them with bench/'s programs under mini-ml,
ocaml-light's ocamlopt and ocamlc, OCaml 5's ocamlopt and ocamlc, and
tiny-ml, and prints a table and each compiler's mean against
ocaml-light's ocamlopt.

### What was changed, and why

A table is worth more when every compiler builds the same program. So
the copies are changed where a compiler refuses them for a reason that
is not what the program measures. Each changed file keeps its
original beside it, as `X.ml.orig` (`diff X.ml.orig X.ml` shows the
change). The programs compute the same thing and print the same
output.

| change | files | for |
|---|---|---|
| `Array.create` made `Array.make` | bdd, fft, quicksort, soli | OCaml 5, tiny-ml: `create` is 1.07's name, deprecated then removed; ocaml-light has both |
| a case added to a match that misses one (`\| _ -> failwith "f"`, or a refutable parameter made a `function`) | bdd, boyer, nucleic, KB/kbmain | mini-ml and tiny-ml, which refuse a match that misses a case (OCaml's warning 8, an error) |
| an unused variable of a match case made `_` | bdd, boyer, nucleic (68 lines), KB/equations, KB/orderings | mini-ml, which refuses one |
| `Sys.argv`'s optional arguments replaced by their default values | fib, bdd | tiny-ml, which has no `Sys.argv` (t-IX's programs get their arguments with the capabilities) |
| `[\| ... \|]` made `Array.of_list [ ... ]` | soli | tiny-ml, which has no array literals (tiny/docs/plans/plan_tiny_ml_benchmarks.md) |

Not changed:

- **taku**'s tuple: taku is tak with its arguments in a tuple, and
  that call is what it measures (ocamlopt passes a tuple parameter's
  components without allocating the tuple; mini-ml does not yet,
  docs/plans/plan_ml_benchmarks.md's item 2). With `tak x y z` it
  would be takc.
- **Lex**: its grammar and scanner are made by ocaml-light's ocamlyacc
  and ocamllex, whose tables only ocaml-light's Parsing and Lexing
  read, and it uses 1.07's mutable strings and `List.sort_bool`. For
  the other compilers it needs its files made by their own generators
  (mini-yacc, mini-lex); ocaml-light alone builds it for now.
- **floats** (fft, nucleic): tiny-ml has none, by decision
  (tiny/docs/plans/done/plan_tiny_floats.md).
