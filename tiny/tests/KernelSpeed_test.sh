#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# tiny-kernel's speed: the instructions the kernel runs in three of its
# sessions (TinyKernel_tests/'s keys and events), counted by
# tiny-machine -prof, against TinyKernel_tests/speed.counts. A run is
# the same each time, to the instruction (the date, the seed, the
# events at their instructions), so a change of more than 2% either
# way fails: slower, a regression to look at; faster, a gain to record
# so that the next regression is measured from it. RECORD=1 records.
#   grep    files read by a program (KFS, KIO, the system calls)
#   pipes   processes and pipes (KProcs, KScheduler, KMemory)
#   tetris  a window's screen, sound mixed, the timer (KGraphics, KAudio)
# Why: caps passed to each byte's access, a change that looked small,
# cost the kernel 7% to 9% (plan_kernel_caps.md); the screens' sums
# moved, but nothing said it was speed.
# A program's change moves its session's count too (its system calls):
# look at the profile, then record.
# usage: [IMAGE=boot.img DISK=disk.img] [RECORD=1] KernelSpeed_test.sh

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
T=$ROOT/tiny/tests/TinyKernel_tests
IMAGE=${IMAGE:-$ROOT/tiny/_make/boot.img}
DISK=${DISK:-$ROOT/tiny/_make/disk.img}
COUNTS=$T/speed.counts
M="$ROOT/bin/tiny-machine -date 820540800 -seed 1"
W=$(mktemp -d)
trap 'rm -rf $W' EXIT

# a session run on its own disk, the kernel's instructions in $W/name.k
session() {
  local name=$1; shift
  cp $DISK $W/$name.img; truncate -s 64M $W/$name.img
  (cd $T && timeout 300 $M -d $W/$name.img -prof $W/$name.prof "$@" \
     $IMAGE > /dev/null) || { echo "FAIL $name: the run"; return 1; }
  awk '$1 == "k" { k += $4 } END { print k }' $W/$name.prof > $W/$name.k
}
session grep < $T/grep.keys &
session pipes < $T/pipes.keys &
session tetris -net ../www -events tetris.events &
wait

if [ -n "${RECORD:-}" ]; then
  for s in grep pipes tetris; do echo "$s $(cat $W/$s.k)"; done > $COUNTS
  echo "recorded $COUNTS"; exit 0
fi
failures=0
while read -r s was; do
  now=$(cat $W/$s.k 2> /dev/null)
  [ -n "$now" ] || { failures=$((failures + 1)); continue; }
  # the change in tenths of a percent
  d=$(( (now - was) * 1000 / was ))
  pct=$(printf '%s%d.%d%%' "$([ $d -lt 0 ] && echo -)" $(( ${d#-} / 10 )) \
          $(( ${d#-} % 10 )))
  if [ ${d#-} -le 20 ]; then
    echo "ok $s: $now kernel instructions ($pct)"
  elif [ $d -gt 0 ]; then
    echo "FAIL $s: $now kernel instructions, $pct more than $was"
    failures=$((failures + 1))
  else
    echo "FAIL $s: $now kernel instructions, $pct: faster, RECORD=1"
    failures=$((failures + 1))
  fi
done < $COUNTS
[ $failures = 0 ]
