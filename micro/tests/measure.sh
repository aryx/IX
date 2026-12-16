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

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
ML=$ROOT/_build/default/micro/compiler/unix/MicroML.exe
MM=$ROOT/_build/default/micro/machine/unix/MicroMachine.exe
C=$ROOT/micro/tests/corpus
W=$(mktemp -d)
trap 'rm -rf $W' EXIT

cd $ROOT
echo "lines: machine $(cat micro/machine/Machine.ml | wc -l | tr -d ' ')," \
  "code generator $(cat micro/compiler/Compile.ml | wc -l | tr -d ' ')"

# the instructions of a run, its image $1 and its options after
count() {
  local img=$1; shift
  timeout 300 $MM "$@" -count $img 2>&1 > /dev/null |
    sed -n 's/^micro-machine: \([0-9]*\) instructions$/\1/p'
}
total=0
for f in $C/*.ml; do
  n=$(basename $f .ml)
  $ML -L micro/lib -L micro/kernel -o $W/$n.img $f || exit 1
  k=$(count $W/$n.img < /dev/null)
  printf '  %-12s %10d\n' $n $k
  total=$((total + k))
done
echo "corpus: $total instructions"

. micro/host.sh
boot_image $W/boot.img || exit 1
init=$(system System)
{ files $init $SYSTEM_FILES; list init $init; echo; } > $W/input
: > $W/none
timeout 300 $MM -m 64 -d $W/boot.disk -events $W/none -count $W/boot.img \
  < $W/input 2> $W/boot.err > /dev/null
timeout 300 $MM -m 64 -d $W/all.disk -events micro/tests/speed/events \
  -count $W/boot.img < $W/input 2> $W/all.err > /dev/null
boot=$(sed -n 's/^micro-machine: \([0-9]*\) instructions$/\1/p' $W/boot.err)
all=$(sed -n 's/^micro-machine: \([0-9]*\) instructions$/\1/p' $W/all.err)
echo "boot: $boot instructions; session: $((all - boot))"
echo "the boot and the session's opcodes, the most run:"
grep -v "^micro-machine" $W/all.err | head -15
