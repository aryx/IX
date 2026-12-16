#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# u-IX's speed: the instructions micro-machine runs (-count) for the
# boot of the system in a window's place, and for a session after it
# (speed/events: Help.md opened, clicked, scrolled by the wheel, the
# arrows and keys typed in it, a phrase typed in the Tool and run, the
# calculator opened), against speed/counts. A run is the same each
# time, to the instruction, so a change of more than 2% either way
# fails: slower, a regression to look at; faster, a gain to record, so
# that the next regression is measured from it. RECORD=1 records.
# Why: a change can make the interface slower with every screen still
# the recorded one (the screen's tests), and a slowness felt in a
# window is hard to tell from a busy machine; a count is not. The
# speed of the host's machine itself (its instructions per second) is
# not counted: the 30-bit words cost it 1.6 times in the dev profile.
# A change of what the session does (the system's modules, Help.md,
# Tool.txt) moves the counts too: look at why, then record.
# It reads a build: micro-ml and micro-machine.
#   [RECORD=1] micro/tests/speed.sh

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
ML=$ROOT/_build/default/micro/compiler/unix/MicroML.exe
MM=${MM:-$ROOT/_build/default/micro/machine/unix/MicroMachine.exe}
T=$ROOT/micro/tests/speed
W=$(mktemp -d)
trap 'rm -rf $W' EXIT

cd $ROOT
. micro/host.sh
boot_image $W/boot.img || exit 1
init=$(system System)
{ files $init $SYSTEM_FILES; list init $init; echo; } > $W/input
# the instructions of a run with the events of file $1, in $W/$2
run() {
  timeout 300 $MM -m 64 -d $W/$2.disk -events $1 -count $W/boot.img \
    < $W/input 2> $W/$2.err > /dev/null
  sed -n 's/^micro-machine: \([0-9]*\) instructions$/\1/p' $W/$2.err \
    > $W/$2
}
: > $W/none
run $W/none boot &
run $T/events all &
wait
boot=$(cat $W/boot) all=$(cat $W/all)
[ -n "$boot" ] && [ -n "$all" ] ||
  { echo "FAIL  the runs:"; cat $W/boot.err $W/all.err | head; exit 1; }
session=$((all - boot))

if [ -n "${RECORD:-}" ]; then
  printf 'boot %s\nsession %s\n' $boot $session > $T/counts
  echo "recorded $T/counts"; exit 0
fi
failures=0
while read -r s was; do
  if [ $s = boot ]; then now=$boot; else now=$session; fi
  # the change in tenths of a percent
  d=$(( (now - was) * 1000 / was ))
  pct=$(printf '%s%d.%d%%' "$([ $d -lt 0 ] && echo -)" $(( ${d#-} / 10 )) \
          $(( ${d#-} % 10 )))
  if [ ${d#-} -le 20 ]; then
    echo "ok    $s: $now instructions ($pct)"
  elif [ $d -gt 0 ]; then
    echo "FAIL  $s: $now instructions, $pct more than $was"
    failures=$((failures + 1))
  else
    echo "FAIL  $s: $now instructions, $pct fewer than $was: RECORD=1"
    failures=$((failures + 1))
  fi
done < $T/counts
exit $failures
