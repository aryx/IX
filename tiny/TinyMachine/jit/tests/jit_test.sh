#!/bin/sh
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# tiny-machine's JIT against its interpreter (plan_nested_emulators_speed.md,
# step 2): a session of keys (tiny/tests/TinyKernel_tests/*.keys, at a
# fixed date and seed) run by tiny-machine-jit without -jit, with
# -jit-check (each block's words as mini-asm and mini-ld encode its
# text), and with -jit; the consoles must be the same, and the seconds
# of each are printed, with the JIT's counts.
#
# Usage: tiny/TinyMachine/jit/tests/jit_test.sh [session, default grep]
# Needs an arm host (a Linux arm64 one runs arm's programs) and, from
# the top, tiny-machine-jit for arm and tiny-kernel's images:
#   (cd tiny && mini-mk O=5); (cd tiny/TinyMachine/jit && mini-mk O=5)
#   make -C tiny     (tiny/_make's boot.img and disk.img)
set -e
top=$(cd "$(dirname "$0")/../../../.." && pwd)
m=$top/_mk/5/tiny/tiny-machine-jit
[ -n "$B" ] && m=$B/tiny/tiny-machine-jit
[ -x "$m" ] || { echo "jit_test: $m: not built (see the header)" >&2; exit 1; }
keys=$top/tiny/tests/TinyKernel_tests/${1:-grep}.keys
w=$(mktemp -d)
trap 'rm -rf $w' EXIT
status=0
for mode in none -jit-check -jit; do
  cp "$top/tiny/_make/disk.img" $w/disk.img
  opt=$mode; [ $mode = none ] && opt=
  start=$(date +%s.%N)
  $m $opt -date 820540800 -seed 1 -d $w/disk.img "$top/tiny/_make/boot.img" \
    < "$keys" > $w/$mode.out 2> $w/$mode.err || true
  end=$(date +%s.%N)
  secs=$(echo "$end - $start" | bc)
  same=same
  if [ $mode != none ] && ! cmp -s $w/none.out $w/$mode.out; then
    same="NOT THE SAME CONSOLE"; status=1
  fi
  counts=$(grep -- '-jit' $w/$mode.err | tail -1)
  printf '%-11s %6.2f s  %s  %s\n' "$mode" "$secs" "$same" "$counts"
done
exit $status
