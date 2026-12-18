#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# micro/lib/, then the kernel, the network, the graphics, the interface
# and the applications, type-checked by OCaml, without OCaml's own
# Stdlib: their names and types are OCaml's (language.md), so OCaml
# must accept each module. Their externals are micro-machine's, so
# nothing is linked. Then micro-ml's modules and the loader, which run
# on micro-machine over that library.
#   micro/tests/ocaml_check.sh
set -e
. "$(dirname "$0")/../host.sh"
work
# the modules m..., each compiled by OCaml in W after the ones before
check() {
  for m in "$@"; do
    if [ $m = Stdlib ]; then flags=""; else flags="-open Stdlib"; fi
    (cd $W && ocamlfind ocamlc -nopervasives -nostdlib $flags -c $m.ml)
  done
}
for d in lib kernel net graphics ui apps; do
  cp micro/$d/*.ml $W/
  order=$(sed 's/ *System//; s/ *Console//' micro/$d/order)
  check $order
  echo "ok    micro/$d:" $order
done
# System and Console last, after the applications, as the boot loads
# them (host.sh's system)
check System Console
echo "ok    micro/ui: System Console (after the applications)"
cp micro/machine/Opcode.ml micro/compiler/*.ml \
  micro/kernel/{Load,Toplevel,Boot}.ml $W/
check Opcode Lexer Tree Parser Types Compile Sources Load Toplevel Boot Self
echo "ok    micro-ml's modules and the loader over micro/lib"
