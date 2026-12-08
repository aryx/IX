#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# micro/lib/ type-checked by OCaml, without OCaml's own Stdlib: its
# names and types are OCaml's (language.md), so OCaml must accept each
# module, against the .mli. Its externals are micro-machine's, so
# nothing is linked.
#   micro/lib/ocaml_check.sh
set -e
D=$(cd "$(dirname "$0")" && pwd)
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
cp $D/*.ml $D/*.mli $W/
cd $W
for m in $(cat $D/order); do
  if [ $m = Stdlib ]; then flags=""; else flags="-open Stdlib"; fi
  ocamlfind ocamlc -nopervasives -nostdlib $flags -c $m.mli $m.ml
done
echo "ok    micro/lib: $(cat $D/order)"
