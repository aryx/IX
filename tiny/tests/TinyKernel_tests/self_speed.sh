#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# make self's speed: the instructions tiny-machine ran, on all its cores,
# as it says at its end (self.err), against self.count, in millions. They
# are the same within 0.1% from a run to the next, which the time is not.
# Only 10% more fails: a source that grows, or a small change, is not a
# regression. 10% less is said, to be recorded.
# Why: make self went from 29 minutes to 41 in December 2026, 19% more
# instructions, unseen (plan_tiny_self_speed.md).
# One core without -jit says no count, and nothing is checked.
# usage: [RECORD=1] self_speed.sh self.err

cd "$(dirname "$0")"
now=$(awk '/core [0-9]+: .* M instructions run/ { n += $4 }
           /instructions run by them/ { n += $NF / 1000000 }
           END { printf "%d", n }' "$1")
[ "$now" -gt 0 ] || { echo "self's speed: no count to check"; exit 0; }
if [ -n "${RECORD:-}" ]; then echo "$now" > self.count; fi
was=$(cat self.count)
echo "self's speed: $now M instructions, $was recorded"
if [ "$now" -gt $((was * 110 / 100)) ]; then
  echo "FAIL self's speed: more than 10% above; build -t in t-IX says which"
  echo "  recipes take the time (or RECORD=1 self_speed.sh, if it is meant)"
  exit 1
elif [ "$now" -lt $((was * 90 / 100)) ]; then
  echo "self's speed: more than 10% below: record $now in self.count"
fi
