#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The measures of micro/docs/plans/done/plan_classic_machine.md, taken at
# each of its steps: the lines of the machine and of micro-ml's code
# generator, the instructions the corpus runs (each program's, and
# their sum), and the boot's and the speed session's (speed.sh's
# events), with the opcodes the session runs most. Not a test: it
# prints, and the plan keeps the numbers.
# It reads a build: micro-ml and micro-machine.
#   micro/tests/measure.sh

. "$(dirname "$0")/../host.sh"
work
LAUNCHER=micro/tests/screen/Launcher.txt
C=$ROOT/micro/tests/corpus

echo "lines: machine $(cat micro/machine/Machine.ml | wc -l | tr -d ' ')," \
  "code generator $(cat micro/compiler/{Emit,Prims,Expr,Compile}.ml | wc -l | tr -d ' ')"

total=0
for f in $C/*.ml; do
  n=$(basename $f .ml)
  $ML -L micro/lib -L micro/kernel -o $W/$n.img $f || exit 1
  k=$(count $W/$n.err $W/$n.img < /dev/null)
  printf '  %-12s %10d\n' $n $k
  total=$((total + k))
done
echo "corpus: $total instructions"

boot_image $W/boot.img || exit 1
system_input Desktop > $W/input
: > $W/none
boot=$(count $W/boot.err $W/boot.img -m 64 -d $W/boot.disk -events $W/none \
  < $W/input)
all=$(count $W/all.err $W/boot.img -m 64 -d $W/all.disk \
  -events micro/tests/speed/events < $W/input)
echo "boot: $boot instructions; session: $((all - boot))"
echo "the boot and the session's opcodes, the most run:"
grep -v "^micro-machine" $W/all.err | head -15
