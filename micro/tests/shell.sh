#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The shell on u-IX's console (apps/Shell, ui/Console): the lines of
# shell/lines typed, commands and phrases, help, pipes, errors, the
# answers against shell/out. u-IX boots as ./micro-machine u-ix does,
# its system's files on a new disk. RECORD=1 records.
# It reads a build: micro-ml and micro-machine.
#   [RECORD=1] micro/tests/shell.sh

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
ML=${ML:-$ROOT/_build/default/micro/compiler/unix/MicroML.exe}
MM=${MM:-$ROOT/_build/default/micro/machine/unix/MicroMachine.exe}
T=$ROOT/micro/tests/shell
W=$(mktemp -d)
trap 'rm -rf $W' EXIT

cd $ROOT
. micro/host.sh
boot_image $W/boot.img || exit 1
init=$(system Console)
{ files $init $SYSTEM_FILES; list init $init; echo; cat $T/lines; } \
  > $W/input
timeout 300 $MM -m 64 -d $W/disk $W/boot.img < $W/input > $W/out 2>&1
if [ -n "${RECORD:-}" ]; then
  cp $W/out $T/out; echo "recorded $T/out"; exit 0
fi
if cmp -s $W/out $T/out; then
  echo "ok    the shell: $(wc -l < $T/lines | tr -d ' ') lines typed, the answers recorded"
else
  echo "FAIL  the shell:"; diff $W/out $T/out | head -20; exit 1
fi
