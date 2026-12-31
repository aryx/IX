#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# micro/lib/, then the kernel, the network, the graphics, the interface,
# the applications and the system's mains, type-checked by OCaml,
# without OCaml's own Stdlib: their names and types are OCaml's
# (language.md), so OCaml must accept each module. Their externals are
# micro-machine's, so nothing is linked. Then micro-ml's modules and
# the loader, which run on micro-machine over that library.
#   micro/tests/ocaml_check.sh
set -e
. "$(dirname "$0")/../host.sh"
work
# the modules m..., each compiled by OCaml in W after the ones before
check() {
  for m in "${@##*/}"; do
    if [ $m = Stdlib ]; then flags=""; else flags="-open Stdlib"; fi
    (cd $W && ocamlfind ocamlc -nopervasives -nostdlib $flags -c $m.ml)
  done
}
for d in lib kernel kernel/net graphics ui debugger editor browser apps tools office games demos examples system; do
  cp $(ordered micro/$d) $W/
  order=$(cat micro/$d/order)
  check $order
  echo "ok    micro/$d:" $order
done
cp micro/machine/Opcode.ml micro/compiler/*.ml \
  micro/compiler/hosts/uix/MicroMLUix.ml \
  micro/kernel/image/{Load,Toplevel,Boot}.ml $W/
check Opcode Lexer Tree Parser Types Emit Prims Expr Compile Sources Load Toplevel
check Boot MicroMLUix
echo "ok    micro-ml's modules and the loader over micro/lib"
