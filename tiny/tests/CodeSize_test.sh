#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The size of tiny-ml as t-IX's own tools build it, against
# CodeSize.count. Only 10% more fails: a source that grows a bit is not
# a regression, but an optimization of tiny-ml that makes much more code
# is, as t-IX then takes longer to compile and link itself. It is the
# program that t-IX takes the longest to build, and the one that shows
# it: all those of /bin together moved by 6% when it moved by 30%.
# Why: the small functions made where they are called (e85970f62) made
# Parser.o 2.7 times as big, and make self slower, unseen for three weeks
# (plan_tiny_self_speed.md). TinyKernel_tests/self_speed.sh checks make
# self itself, each night.
# usage: [O=dir] [RECORD=1] CodeSize_test.sh

T=$(cd "$(dirname "$0")" && pwd)
O=${O:-$T/../_make}
[ -s "$O/system/bin/ml" ] || { echo "FAIL no $O/system/bin/ml"; exit 1; }
now=$(wc -c < "$O/system/bin/ml" | tr -d ' ')
if [ -n "${RECORD:-}" ]; then echo "$now" > "$T/CodeSize.count"; fi
was=$(cat "$T/CodeSize.count")
if [ "$now" -gt $((was * 110 / 100)) ]; then
  echo "FAIL tiny-ml, built by t-IX: $now bytes, more than 10% above $was"
  echo "  (RECORD=1, if it is meant)"
  exit 1
fi
echo "ok tiny-ml, built by t-IX: $now bytes, $was recorded"
