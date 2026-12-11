#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The corpus of u-ML programs (micro/tests/corpus/), each run and its
# output compared with its .out. A program is a file X.ml, or a
# directory X/ whose modules are listed in X/order. Which compiler runs
# them is the argument:
#   ocaml   OCaml (ocamlfind ocamlopt): the .out are OCaml's, so this
#           checks that each program is OCaml and that its .out is right
#           (RECORD=1: writes the .out instead)
#   tiny-ml tiny-ml compiles each one (not run: a check that the
#           corpus stays in tiny-ml's language too), except the files
#           that say "not tiny-ml"
#   micro   micro-ml, then micro-machine (from stage 3 on), with the
#           collector (micro/kernel/) in the machine's 4 MiB
# Further arguments: the programs to run (by name), all by default.
#   micro/tests/corpus.sh ocaml
#   micro/tests/corpus.sh micro fact lists
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
C=$ROOT/micro/tests/corpus
ML=${ML:-$ROOT/_build/default/micro/compiler/MicroML.exe}
MM=${MM:-$ROOT/_build/default/micro/machine/unix/MicroMachine.exe}
mode=${1:-ocaml}; shift
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
names=("$@")
if [ ${#names[@]} = 0 ]; then
  for f in $C/*.ml $C/*/order; do
    f=${f#$C/}; f=${f%.ml}; names+=(${f%/order})
  done
fi
files() {
  if [ -d $C/$1 ]; then
    for m in $(cat $C/$1/order); do
      [ -f $C/$1/$m.mli ] && echo $C/$1/$m.mli
      echo $C/$1/$m.ml
    done
  else echo $C/$1.ml; fi
}
run() {
  case $mode in
    ocaml)
      mkdir -p $W/$1 && cp $(files $1) $W/$1/ &&
      (cd $W/$1 && ocamlfind ocamlopt -w -a -o prog $(for f in $(files $1); do basename $f; done) 2>&1) &&
      $W/$1/prog ;;
    tiny-ml)
      grep -q "not tiny-ml" $(files $1) && { cat $C/$1.out; return; }
      . $ROOT/tiny/tests/link.sh
      [ -d $W/lib ] || TML=$ROOT/bin/tiny-ml ml_lib $W/lib > /dev/null
      $ROOT/bin/tiny-ml -L $W/lib -o $W/$1.o $(files $1 | grep '\.ml$') &&
      cat $C/$1.out ;;
    micro)
      $ML -L $ROOT/micro/lib -L $ROOT/micro/kernel -o $W/$1.img \
        $(files $1 | grep '\.ml$') &&
      timeout 60 $MM $W/$1.img ;;
    *) echo "usage: corpus.sh ocaml|tiny-ml|micro [program...]"; exit 2 ;;
  esac
}
fails=0
for n in "${names[@]}"; do
  out=$C/$n.out
  if [ -n "$RECORD" ]; then
    run $n > $out 2>&1; echo "recorded $n"; continue
  fi
  if run $n > $W/$n.got 2>&1 && cmp -s $W/$n.got $out; then
    echo "ok    $n"
  else
    echo "FAIL  $n"; diff $out $W/$n.got | head -10; fails=$((fails + 1))
  fi
done
[ $fails = 0 ]
