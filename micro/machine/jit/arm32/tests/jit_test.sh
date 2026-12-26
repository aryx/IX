#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# micro-machine's JIT for arm, checked (make test-jit in micro/, which
# builds what this reads): random programs, whose console, faults and
# status must be the interpreter's (random_test.py), then u-IX's own
# tests (micro/tests/) with the machine they run, MM, the JIT's: the
# machine's programs, the corpus, the errors, the threads, the traps, the shell,
# the boot, micro-ml compiling itself, the network's pages, the screens
# recorded. All at once, about a minute, the screens' most of it.
# Needs an arm host (a Linux arm64 one runs arm's programs).
#   micro/machine/jit/arm32/tests/jit_test.sh [test...]
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../../../../.." && pwd)
J=$ROOT/_mk/5/micro/micro-machine-jit
[ -x $J ] || { echo "jit_test: $J: not built (make -C micro jit)" >&2; exit 1; }
export MM="$J -jit"
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
cd $W
one() {
  if [ $1 = random ]; then $HERE/random_test.py 1000
  else bash $ROOT/micro/tests/$1.sh; fi > $W/$1.out 2>&1
  echo $? > $W/$1.status
}
tests=${*:-random machine corpus errors threads traps shell boot self net pages screen}
for t in $tests; do one $t & done
wait
status=0
for t in $tests; do
  if [ "$(cat $W/$t.status)" = 0 ]; then
    echo "ok    $t: $(grep -c '^ok' $W/$t.out) checks"
  else
    echo "FAIL  $t"; grep -v '^ok' $W/$t.out | head -20; status=1
  fi
done
exit $status
