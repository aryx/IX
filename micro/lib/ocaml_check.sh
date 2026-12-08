#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# micro/lib/, then micro/kernel/, type-checked by OCaml, without
# OCaml's own Stdlib: their names and types are OCaml's (language.md),
# so OCaml must accept each module, against the .mli. Their externals
# are micro-machine's, so nothing is linked.
#   micro/lib/ocaml_check.sh
set -e
D=$(cd "$(dirname "$0")/.." && pwd)
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
for d in lib kernel; do
  cp $D/$d/*.ml $D/$d/*.mli $W/
  for m in $(cat $D/$d/order); do
    if [ $m = Stdlib ]; then flags=""; else flags="-open Stdlib"; fi
    (cd $W && ocamlfind ocamlc -nopervasives -nostdlib $flags -c $m.mli $m.ml)
  done
  echo "ok    micro/$d: $(cat $D/$d/order)"
done
