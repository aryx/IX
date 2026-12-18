#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# Programs micro-ml must refuse, each errors/x.ml, or a directory
# errors/x/ whose modules are listed in x/order, with its message,
# errors/x.err: a type error, a missing signature, a rule of u-ML
# (language.md). Prints a line per program; exits 1 if one differs.
#   micro/tests/errors.sh
. "$(dirname "$0")/../host.sh"
work
status=0
cd micro/tests/errors
for f in *.ml */order; do
  x=${f%/order}; x=${x%.ml}; files=$(program $x)
  if $ML -L $ROOT/micro/lib -o $W/x.img $files 2> $W/err; then
    echo "FAIL  $x: compiled"; status=1
  elif diff $W/err $x.err > /dev/null; then
    echo "ok    $x: $(cat $W/err)"
  else
    echo "FAIL  $x"; diff $W/err $x.err; status=1
  fi
done
exit $status
