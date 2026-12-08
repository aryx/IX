#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# Programs micro-ml must refuse, each errors/x.ml (with its x.mli if
# any), or a directory errors/x/ whose modules are listed in x/order,
# with its message, errors/x.err: a type error, a missing signature, a
# rule of u-ML (language.md), an interface not kept. Prints a line per
# program; exits 1 if one differs.
#   micro/tests/errors.sh
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
ML=${ML:-$ROOT/_build/default/micro/compiler/MicroML.exe}
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
status=0
cd $ROOT/micro/tests/errors
for f in *.ml */order; do
  if [ ${f%/order} != $f ]; then
    x=${f%/order}; files=$(for m in $(cat $f); do echo $x/$m.ml; done)
  else x=${f%.ml}; files=$f; fi
  if $ML -L $ROOT/micro/lib -o $W/x.img $files 2> $W/err; then
    echo "FAIL  $x: compiled"; status=1
  elif diff $W/err $x.err > /dev/null; then
    echo "ok    $x: $(cat $W/err)"
  else
    echo "FAIL  $x"; diff $W/err $x.err; status=1
  fi
done
exit $status
