#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The machine's traps made exceptions by the kernel (micro/kernel/Trap.ml):
# tests/traps/Traps.ml, compiled by micro-ml with the library and the
# kernel, run by micro-machine in its 4 MiB, its lines against
# traps/traps.expected (RECORD=1 records it). Not by OCaml, which has
# neither the machine's timer nor its stack.
# It reads a build: micro-ml and micro-machine.
#   micro/tests/traps.sh
. "$(dirname "$0")/../host.sh"
work
T=$ROOT/micro/tests/traps
$ML -L micro/lib -L micro/kernel -o $W/traps.img $T/Traps.ml &&
  timeout 60 $MM $W/traps.img > $W/traps.out 2>&1
[ -n "${RECORD:-}" ] && cp $W/traps.out $T/traps.expected
if grep -q '^FAIL' $W/traps.out; then
  echo "FAIL  traps: $(grep -c '^FAIL' $W/traps.out) laws"; grep '^FAIL' $W/traps.out; exit 1
elif cmp -s $W/traps.out $T/traps.expected; then
  echo "ok    traps: $(grep -c '^ok' $W/traps.out) laws, their lines"
else
  echo "FAIL  traps: their lines"; diff $T/traps.expected $W/traps.out | head -10; exit 1
fi
