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
. micro/host.sh
boot_image $O/boot.img
# The modules the boot loads, in order: the library, the kernel's
# drivers, the graphics, the interface and the applications; System or
# Console last, since its loop does not return.
if [ "$1" = -window ]; then last=System; else last=Console; fi
init="$(ordered micro/lib)
  $(for m in Mem Cap Disk Files Screen Input Command; do
    echo micro/kernel/$m.ml; done)
  $(ordered micro/graphics)
  $(ordered micro/ui | grep -v -e System -e Console)
  $(ordered micro/apps)
  micro/ui/$last.ml"
{
  # (and the file the Tool's second line opens)
  files $init micro/fonts/plan9.hex micro/ui/Tool.txt micro/ui/Help.md \
    micro/docs/pages/*.md micro/tests/corpus/hello.ml
  list init $init
  echo
} > $O/input
# (on the console, the terminal's lines after the files)
if [ "$1" = -window ]; then
  $MM -m 64 -d $O/disk -window $O/boot.img < $O/input
else
  cat $O/input - | $MM -m 64 -d $O/disk $O/boot.img
fi
