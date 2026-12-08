#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The screen (stage 6): the boot writes the library, the kernel's
# drivers, the graphics, the font and screen/Hello.ml to an empty
# disk and loads them; Hello draws its page, then the keys and the
# clicks of screen/events, as micro-machine -events gives them. The
# lines typed must be said on the console, and the last screen must be
# the one recorded, by its checksum (screen/hello.md5; RECORD=1 records
# it, and screen/hello.png then shows it).
#   micro/tests/screen.sh
set -e
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
ML=${ML:-$ROOT/_build/default/micro/compiler/MicroML.exe}
MM=${MM:-$ROOT/_build/default/micro/machine/MicroMachine.exe}
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
cd $ROOT
S=micro/compiler
K=micro/kernel
T=micro/tests/screen
$ML -L micro/lib -L $K -o $W/boot.img micro/machine/Opcode.ml $S/Lexer.ml \
  $S/Tree.ml $S/Parser.ml $S/Types.ml $S/Compile.ml $S/Sources.ml \
  $K/Load.ml $K/Boot.ml
for f in $(cat micro/lib/order); do echo micro/lib/$f.ml; done > $W/files
for m in Mem Cap Disk Files Screen Input; do echo $K/$m.ml; done >> $W/files
for f in $(cat micro/graphics/order); do echo micro/graphics/$f.ml; done \
  >> $W/files
echo $T/Hello.ml >> $W/files
for f in $(cat $W/files) micro/fonts/plan9.hex; do
  for g in $f ${f}i; do
    [ -f $g ] && { echo $g; wc -l < $g; cat $g; }
  done
done > $W/input
{ echo init; wc -l < $W/files; cat $W/files; echo; } >> $W/input
timeout 300 $MM -m 64 -d $W/disk -events $T/events -screen $W/s.ppm \
  $W/boot.img < $W/input > $W/got 2>&1 || true
if ! diff $T/hello.out $W/got > $W/diff; then
  echo "FAIL  Hello's console"; head -20 $W/diff; exit 1
fi
sum=$(md5sum < $W/s.ppm | cut -c1-32)
if [ -n "$RECORD" ]; then
  echo $sum > $T/hello.md5
  convert $W/s.ppm $T/hello.png
  echo "recorded $T/hello.md5, $T/hello.png"
elif [ "$sum" != "$(cat $T/hello.md5)" ]; then
  echo "FAIL  Hello's screen is not the recorded one"; exit 1
else
  echo "ok    the screen: Hello drew its page, the keys and the clicks"
fi
