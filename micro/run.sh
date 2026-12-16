#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# u-IX on the console (make run) or in a window (make run-window): the
# host's micro-ml compiles the boot image, and the boot writes the
# system's files to the disk, then loads them. On the console, Console
# last, whose loop reads commands from the terminal, until its end
# (Ctrl-D); with -window, System last, whose loop shows the Tool and
# the Log viewers and takes the keys and the mouse from the window,
# until it is closed.
# The disk is kept, $O/disk: the files written in a session are there
# in the next one, and the system's files are written again over their
# old copies (rm $O/disk for an empty disk). It reads the build of
# micro-ml, micro-machine and tiny-machine-window: make run and make
# run-window make it. The network goes out to the Internet (-net-out):
# Web.wp "OCaml" fetches the page and shows it.
#   micro/run.sh [-window]
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
ML=${ML:-$ROOT/_build/default/micro/compiler/unix/MicroML.exe}
MM=${MM:-$ROOT/_build/default/micro/machine/unix/MicroMachine.exe}
O=${O:-$ROOT/micro/_make}
mkdir -p $O
cd $ROOT
. micro/host.sh
boot_image $O/boot.img
# The modules the boot loads, in order: the library, the kernel's
# drivers, the graphics, the interface and the applications; System or
# Console last, since its loop does not return.
if [ "$1" = -window ]; then last=System; else last=Console; fi
init=$(system $last)
{
  files $init $SYSTEM_FILES
  list init $init
  echo
} > $O/input
# (on the console, the terminal's lines after the files)
if [ "$1" = -window ]; then
  $MM -m 64 -d $O/disk -net-out -window $O/boot.img < $O/input
else
  cat $O/input - | $MM -m 64 -d $O/disk -net-out $O/boot.img
fi
