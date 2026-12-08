#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# micro-ml compiling itself on micro-machine (stage 4). The host's
# micro-ml compiles the compiler to c1.img (with Self.ml as its main);
# c1 compiles the same sources on micro-machine to c2.img. The two must
# be the same bytes: micro-ml on u-IX does what micro-ml on the host
# does. That is also the fixpoint: c2 being c1, it would make c1 again.
# The sources go on the input as Self.ml reads them, each .mli after
# its .ml.
#   micro/tests/self.sh [megs]
set -e
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
ML=${ML:-$ROOT/_build/default/micro/compiler/MicroML.exe}
MM=${MM:-$ROOT/_build/default/micro/machine/MicroMachine.exe}
MEGS=${1:-64}
W=${KEEP:-$(mktemp -d)}
[ -n "$KEEP" ] || trap "rm -rf $W" EXIT
# The same names for both compilers: they are in the image's
# Match_failure.
cd $ROOT
L=micro/lib
S=micro/compiler
files="micro/machine/Opcode.ml $S/Lexer.ml $S/Tree.ml $S/Parser.ml
  $S/Types.ml $S/Compile.ml $S/Sources.ml $S/Self.ml"
K=micro/kernel
for f in $(cat $L/order); do lib="$lib $L/$f.ml"; done
for f in $(cat $K/order); do lib="$lib $K/$f.ml"; done
for f in $lib $files; do
  for g in $f ${f}i; do
    [ -f $g ] && { echo $g; wc -l < $g; cat $g; }
  done
done > $W/input
echo >> $W/input
$ML -L $L -L $K -o $W/c1.img $files
timeout 600 $MM -m $MEGS $W/c1.img < $W/input > $W/c2.img ||
  { echo "FAIL  c1 did not compile itself"; head -c 300 $W/c2.img; exit 1; }
cmp $W/c1.img $W/c2.img || { echo "FAIL  c2.img differs from c1.img"; exit 1; }
bytes=$(wc -c < $W/c1.img)
echo "ok    micro-ml compiled itself: the same image, $bytes bytes"
