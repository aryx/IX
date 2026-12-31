#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The shell on u-IX's console (tools/Shell, system/Console): the lines of
# shell/lines typed, commands and phrases, help, pipes, errors, the
# answers against shell/out. u-IX boots as ./micro-machine u-ix does,
# its system's files on a new disk. The last line runs 200 phrases, more
# than the collector's table of roots had room for when each took one
# (Load.run_checked); Kept.l is a value that must be a root, read after
# some collections. RECORD=1 records.
# It reads a build: micro-ml and micro-machine.
#   [RECORD=1] micro/tests/shell.sh

. "$(dirname "$0")/../host.sh"
work
T=$ROOT/micro/tests/shell

boot_image $W/boot.img || exit 1
{ system_input Console; cat $T/lines; } > $W/input
timeout 300 $MM -m 64 -d $W/disk $W/boot.img < $W/input > $W/out 2>&1
if [ -n "${RECORD:-}" ]; then
  cp $W/out $T/out; echo "recorded $T/out"; exit 0
fi
if cmp -s $W/out $T/out; then
  echo "ok    the shell: $(wc -l < $T/lines | tr -d ' ') lines typed, the answers recorded"
else
  echo "FAIL  the shell:"; diff $W/out $T/out | head -20; exit 1
fi
