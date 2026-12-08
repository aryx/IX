#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# Programs micro-ml must refuse, each errors/x.ml with its message,
# errors/x.err: a type error, a missing signature, a rule of u-ML
# (language.md). Prints a line per program; exits 1 if one differs.
#   micro/tests/errors.sh
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
ML=${ML:-$ROOT/_build/default/micro/compiler/MicroML.exe}
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
status=0
cd $ROOT/micro/tests/errors
for f in *.ml; do
  if $ML -L $ROOT/micro/lib -o $W/x.img $f 2> $W/err; then
    echo "FAIL  ${f%.ml}: compiled"; status=1
  elif diff $W/err ${f%.ml}.err > /dev/null; then
    echo "ok    ${f%.ml}: $(cat $W/err)"
  else
    echo "FAIL  ${f%.ml}"; diff $W/err ${f%.ml}.err; status=1
  fi
done
exit $status
