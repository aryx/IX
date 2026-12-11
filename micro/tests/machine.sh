#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# micro-machine's tests: the programs written by hand in its text
# (micro/machine/tests/*.s), each run, its output (stdout, then stderr,
# then its exit status) compared with its .out. RECORD=1: writes the
# .out instead. Arguments: the programs (by name), all by default.
#   micro/tests/machine.sh
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
T=$ROOT/micro/machine/tests
MM=${MM:-$ROOT/_build/default/micro/machine/unix/MicroMachine.exe}
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
names=("$@")
[ ${#names[@]} = 0 ] && for f in $T/*.s; do f=${f#$T/}; names+=(${f%.s}); done
run() {
  timeout 20 $MM $T/$1.s > $W/out 2> $W/err
  echo "exit $?" >> $W/err
  cat $W/out $W/err
}
fails=0
for n in "${names[@]}"; do
  if [ -n "$RECORD" ]; then run $n > $T/$n.out; echo "recorded $n"; continue; fi
  if run $n > $W/$n.got && cmp -s $W/$n.got $T/$n.out; then echo "ok    $n"
  else echo "FAIL  $n"; diff $T/$n.out $W/$n.got | head -10; fails=$((fails + 1)); fi
done
[ $fails = 0 ]
