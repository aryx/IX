#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The laws of u-IX's threads (micro/kernel/Thread.ml):
# tests/threads/Threads.ml, compiled by micro-ml with the library and
# the kernel, run by micro-machine in its 4 MiB, its lines against
# threads/threads.expected (RECORD=1 records it). Not by OCaml: a
# thread's stack is switched by Mem.switch, an instruction sequence of
# micro-ml's.
# It reads a build: micro-ml and micro-machine.
#   micro/tests/threads.sh
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
T=$ROOT/micro/tests/threads
ML=${ML:-$ROOT/_build/default/micro/compiler/unix/MicroML.exe}
MM=${MM:-$ROOT/_build/default/micro/machine/unix/MicroMachine.exe}
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
$ML -L $ROOT/micro/lib -L $ROOT/micro/kernel -o $W/threads.img $T/Threads.ml &&
  timeout 60 $MM $W/threads.img > $W/threads.out 2>&1
[ -n "${RECORD:-}" ] && cp $W/threads.out $T/threads.expected
if grep -q '^FAIL' $W/threads.out; then
  echo "FAIL  threads: $(grep -c '^FAIL' $W/threads.out) laws"; grep '^FAIL' $W/threads.out; exit 1
elif cmp -s $W/threads.out $T/threads.expected; then
  echo "ok    threads: $(grep -c '^ok' $W/threads.out) laws, their lines"
else
  echo "FAIL  threads: their lines"; diff $T/threads.expected $W/threads.out | head -10; exit 1
fi
