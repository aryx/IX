#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# mini-ml's checks after the types, each against OCaml's warnings as
# dune makes them errors: exhaustive/ (Exhaustive.mli: a match that
# misses a case or has one never used, warnings 8 and 11) and unused/
# (Unused.mli: a variable never read, warnings 26 and 27). For each
# check: holds.ml, programs that pass it, compiled by mini-ml and run
# (run.sh 7) against holds.out, OCaml's output; each of refused/,
# refused by mini-ml with its .err's message, and by OCaml with the
# warnings as errors: the two compilers refuse the same programs.
# usage: checks.sh   (dune build first)
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
W=$(mktemp -d); trap 'rm -rf $W' EXIT
failures=0
S=$(for u in $(grep -v '^#' $ROOT/lib_core/units.txt); do echo "-I $ROOT/lib_core/$(dirname $u)"; done | sort -u | tr '\n' ' ')
for check in "exhaustive +8+11" "unused +26+27"; do
  set -- $check
  T=$ROOT/languages/ml/tests/$1; ws=$2
  (cd $T && ocaml -w $ws -warn-error $ws holds.ml; echo "exit $?") > $W/holds.out 2>&1
  if cmp -s $W/holds.out $T/holds.out; then echo "ok $1/holds (OCaml)"
  else echo "FAIL $1/holds (OCaml)"; diff $T/holds.out $W/holds.out | head -5; failures=$((failures + 1)); fi
  $ROOT/languages/ml/tests/run.sh 7 $W/run $T/holds.ml || failures=$((failures + 1))
  for p in $T/refused/*.ml; do
    b=$(basename $p .ml)
    if ocamlfind ocamlopt -w $ws -warn-error $ws -c -o $W/ok.cmx $p 2> /dev/null; then echo "FAIL $1/$b: OCaml takes it"; failures=$((failures + 1)); continue; fi
    if $ROOT/_build/default/languages/ml/Main.exe -m 7 $S -o $W/x.7 $p > $W/$b.err 2>&1; then
      echo "FAIL $1/$b: mini-ml takes it"; failures=$((failures + 1)); continue
    fi
    if sed 's|^.*/refused/|refused/|' $W/$b.err | cmp -s - $T/refused/$b.err; then echo "ok $1/$b refused: $(sed 's/^[^:]*:[^:]*: //' $T/refused/$b.err)"
    else echo "FAIL $1/$b: another message"; diff $T/refused/$b.err $W/$b.err | head -4; failures=$((failures + 1)); fi
  done
done
echo "$failures failure(s)"
[ $failures = 0 ]
