#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The loader (micro/kernel/Load.ml) at work: the host's micro-ml
# compiles the boot image, the kernel and micro-ml with Boot as its
# main; on micro-machine it loads the library, then programs of the
# corpus, from the console's input, each compiled, linked and run as it
# comes. Their outputs, one after the other, must be their .out.
#   micro/tests/load.sh [program...]
set -e
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
ML=${ML:-$ROOT/_build/default/micro/compiler/MicroML.exe}
MM=${MM:-$ROOT/_build/default/micro/machine/MicroMachine.exe}
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
cd $ROOT
C=micro/tests/corpus
S=micro/compiler
K=micro/kernel
programs=${*:-hello fact lists closures exceptions variants records strings
  matching compare arrays buffers loops garbage modules}
$ML -L micro/lib -L $K -o $W/boot.img micro/machine/Opcode.ml $S/Lexer.ml \
  $S/Tree.ml $S/Parser.ml $S/Types.ml $S/Compile.ml $S/Sources.ml \
  $K/Load.ml $K/Boot.ml
for f in $(cat micro/lib/order); do echo micro/lib/$f.ml; done > $W/files
for p in $programs; do
  if [ -d $C/$p ]; then
    for m in $(cat $C/$p/order); do echo $C/$p/$m.ml; done >> $W/files
  else echo $C/$p.ml >> $W/files; fi
  cat $C/$p.out >> $W/expected
done
for f in $(cat $W/files); do
  for g in $f ${f}i; do
    [ -f $g ] && { echo $g; wc -l < $g; cat $g; }
  done
done > $W/input
echo >> $W/input
timeout 600 $MM -m 64 $W/boot.img < $W/input > $W/got 2>&1 || true
if cmp -s $W/expected $W/got; then
  n=$(echo $programs | wc -w)
  echo "ok    the boot loaded the library and ran $n programs"
else
  echo "FAIL  the loaded programs' outputs"; diff $W/expected $W/got | head -20
  exit 1
fi
