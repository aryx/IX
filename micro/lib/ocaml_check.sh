#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# micro/lib/, then micro/kernel/, type-checked by OCaml, without
# OCaml's own Stdlib: their names and types are OCaml's (language.md),
# so OCaml must accept each module, against the .mli. Their externals
# are micro-machine's, so nothing is linked. Then micro-ml's modules
# and the loader, which run on micro-machine over that library.
#   micro/lib/ocaml_check.sh
set -e
D=$(cd "$(dirname "$0")/.." && pwd)
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
for d in lib kernel graphics ui apps; do
  cp $D/$d/*.ml $D/$d/*.mli $W/
  for m in $(cat $D/$d/order); do
    if [ $m = Stdlib ]; then flags=""; else flags="-open Stdlib"; fi
    (cd $W && ocamlfind ocamlc -nopervasives -nostdlib $flags -c $m.mli $m.ml)
  done
  echo "ok    micro/$d: $(cat $D/$d/order)"
done
cp $D/machine/Opcode.ml* $D/compiler/*.ml* $D/kernel/Load.ml* $D/kernel/Toplevel.ml* $D/kernel/Boot.ml $W/
for m in Opcode Lexer Tree Parser Types Compile Sources Load Toplevel Boot Self; do
  [ -f $W/$m.mli ] && mli=$m.mli || mli=
  (cd $W && ocamlfind ocamlc -nopervasives -nostdlib -open Stdlib -c $mli $m.ml)
done
echo "ok    micro-ml's modules and the loader over micro/lib"
