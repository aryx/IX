#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# u-IX's own rules (micro/kernel/analyze.dl) by mini-analyze -bugs: the
# system the boot loads (the kernel's modules, the graphics, the
# interface, the applications, over micro/lib) breaks none; with
# analyze/Evil.ml, which breaks each, the reports must be
# analyze/evil.out.
#   micro/tests/analyze.sh
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
A=${A:-$ROOT/_build/default/analyzers/Main.exe}
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
cd $ROOT/micro
files="$(for m in Mem Thread Chan Cap Disk Files Screen Input Command; do
  echo kernel/$m.ml; done)
  $(for f in $(cat net/order); do echo net/$f.ml; done)
  $(for f in $(cat graphics/order); do echo graphics/$f.ml; done)
  $(for f in $(cat ui/order); do echo ui/$f.ml; done)
  $(for f in $(cat apps/order); do echo apps/$f.ml; done)"
run() {
  $A -bugs -L lib -own kernel -own net -own graphics -own ui -own apps "$@" 2>&1
}
run $files > $W/system
if [ "$(tail -1 $W/system)" != "0 bugs?" ]; then
  echo "FAIL  the system breaks u-IX's rules"; cat $W/system; exit 1
fi
run $files tests/analyze/Evil.ml > $W/evil
if ! diff tests/analyze/evil.out $W/evil > $W/diff; then
  echo "FAIL  Evil's reports"; cat $W/diff; exit 1
fi
echo "ok    u-IX's rules: none broken by the system, each by Evil"
