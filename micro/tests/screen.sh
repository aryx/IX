#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The screen (stage 6), by scenarios: screen/x/ has the modules to load
# (modules), beside the library, the kernel's drivers and the graphics,
# the other files the disk wants (files, if any), the keys and the
# clicks (events, as micro-machine -events reads them), what the
# console must say (out) and the last screen's checksum (md5). The boot
# writes them all to an empty disk, with the font, and loads them; the
# last module draws, given the events. RECORD=1 records md5, and
# screen.png then shows the screen; KEEP=dir keeps it in dir/x.ppm.
#   micro/tests/screen.sh [scenario...]
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
ML=${ML:-$ROOT/_build/default/micro/compiler/MicroML.exe}
MM=${MM:-$ROOT/_build/default/micro/machine/MicroMachine.exe}
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
cd $ROOT
S=micro/compiler
K=micro/kernel
$ML -L micro/lib -L $K -o $W/boot.img micro/machine/Opcode.ml $S/Lexer.ml \
  $S/Tree.ml $S/Parser.ml $S/Types.ml $S/Compile.ml $S/Sources.ml \
  $K/Load.ml $K/Toplevel.ml $K/Boot.ml || exit 1
for f in $(cat micro/lib/order); do echo micro/lib/$f.ml; done > $W/base
for m in Mem Cap Disk Files Screen Input Command; do echo $K/$m.ml; done \
  >> $W/base
for f in $(cat micro/graphics/order); do echo micro/graphics/$f.ml; done \
  >> $W/base
status=0
for x in ${*:-hello system apps doc}; do
  T=micro/tests/screen/$x
  { cat $W/base; for f in $(cat $T/modules); do echo $f; done; } > $W/init
  extra=$(cat $T/files 2> /dev/null)
  for f in $(cat $W/init) micro/fonts/plan9.hex $extra; do
    for g in $f ${f}i; do
      [ -f $g ] && { echo $g; echo $(wc -l < $g); cat $g; }
    done
  done > $W/input
  { echo init; echo $(wc -l < $W/init); cat $W/init; echo; } >> $W/input
  rm -f $W/disk $W/s.ppm
  timeout 300 $MM -m 64 -d $W/disk -events $T/events -screen $W/s.ppm \
    $W/boot.img < $W/input > $W/got 2>&1
  [ -n "$KEEP" ] && cp $W/s.ppm $KEEP/$x.ppm
  sum=$(md5sum < $W/s.ppm | cut -c1-32)
  if ! diff $T/out $W/got > $W/diff; then
    echo "FAIL  $x: the console"; head -20 $W/diff; status=1
  elif [ -n "$RECORD" ]; then
    echo $sum > $T/md5
    convert $W/s.ppm $T/screen.png
    echo "recorded $T/md5, $T/screen.png"
  elif [ "$sum" != "$(cat $T/md5)" ]; then
    echo "FAIL  $x: the screen is not the recorded one"; status=1
  else
    echo "ok    $x: the console and the screen, after its events"
  fi
done
exit $status
