#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# u-IX on the console (make run) or in a window (make run-window): the
# host's micro-ml compiles the boot image, and the boot writes the
# system's files to the disk, then loads them. On the console, Console
# last, whose loop reads phrases from the terminal, until its end
# (Ctrl-D); with -window, System last, whose loop shows the Tool and
# the Log viewers and takes the keys and the mouse from the window,
# until it is closed.
# The disk is kept, $O/disk: the files written in a session are there
# in the next one, and the system's files are written again over their
# old copies (rm $O/disk for an empty disk). It reads the build of
# micro-ml, micro-machine and tiny-machine-window: make run and make
# run-window make it.
#   micro/run.sh [-window]
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
ML=${ML:-$ROOT/_build/default/micro/compiler/MicroML.exe}
MM=${MM:-$ROOT/_build/default/micro/machine/MicroMachine.exe}
O=${O:-$ROOT/micro/_make}
mkdir -p $O
cd $ROOT
S=micro/compiler
K=micro/kernel
$ML -L micro/lib -L $K -o $O/boot.img micro/machine/Opcode.ml $S/Lexer.ml \
  $S/Tree.ml $S/Parser.ml $S/Types.ml $S/Compile.ml $S/Sources.ml \
  $K/Load.ml $K/Toplevel.ml $K/Boot.ml
# The modules the boot loads, in order: the library, the kernel's
# drivers, the graphics, the interface and the applications; System or
# Console last, since its loop does not return.
if [ "$1" = -window ]; then last=System; else last=Console; fi
{
  for f in $(cat micro/lib/order); do echo micro/lib/$f.ml; done
  for m in Mem Cap Disk Files Screen Input Command; do echo $K/$m.ml; done
  for f in $(cat micro/graphics/order); do echo micro/graphics/$f.ml; done
  for f in $(cat micro/ui/order); do
    [ $f = System ] || [ $f = Console ] || echo micro/ui/$f.ml; done
  for f in $(cat micro/apps/order); do echo micro/apps/$f.ml; done
  echo micro/ui/$last.ml
} > $O/init
# The console's input: each file (and its .mli) as its name, its number
# of lines and its lines, then init, the list above.
for f in $(cat $O/init) micro/fonts/plan9.hex micro/ui/Tool.txt \
    micro/ui/Help.md; do
  for g in $f ${f}i; do
    [ -f $g ] && { echo $g; echo $(wc -l < $g); cat $g; }
  done
done > $O/input
{ echo init; echo $(wc -l < $O/init); cat $O/init; echo; } >> $O/input
# (on the console, the terminal's lines after the files)
if [ "$1" = -window ]; then
  $MM -m 64 -d $O/disk -window $O/boot.img < $O/input
else
  cat $O/input - | $MM -m 64 -d $O/disk $O/boot.img
fi
