#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The boot from the disk (micro/kernel/Boot.ml): the host's micro-ml
# compiles the boot image, the kernel and micro-ml with Boot as its
# main. On micro-machine with an empty disk, it makes the file system
# and writes to it the files that come on the console: the library,
# the files of the kernel that programs use, programs of the corpus,
# boot/Notes.ml, net/ (which Utils uses), apps/Utils.ml, boot/Shell.ml,
# apps/Vcs.ml,
# boot/Versions.ml, and init, which lists
# them. Then it loads what init lists, each module compiled, linked and
# run as it comes. A second run, with nothing on the console, boots
# from the disk alone; Notes shows the file it wrote in the first one
# kept, and Shell runs phrases through the toplevel, the utilities
# among them. A third, on an empty disk, loads boot/Raises.ml, whose
# initialization raises: the boot names its file.
#   micro/tests/boot.sh [program...]
set -e
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
ML=${ML:-$ROOT/_build/default/micro/compiler/unix/MicroML.exe}
MM=${MM:-$ROOT/_build/default/micro/machine/unix/MicroMachine.exe}
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
cd $ROOT
C=micro/tests/corpus
programs=${*:-hello fact lists closures exceptions variants records strings
  matching compare arrays buffers loops garbage modules}
. micro/host.sh
boot_image $W/boot.img
# Heap is not loaded again: the image's collector is the one.
ordered micro/lib > $W/files
for m in Mem Thread Cap Disk Files Command; do echo micro/kernel/$m.ml; done \
  >> $W/files
for p in $programs; do
  if [ -d $C/$p ]; then
    for m in $(cat $C/$p/order); do echo $C/$p/$m.ml; done >> $W/files
  else echo $C/$p.ml >> $W/files; fi
  cat $C/$p.out >> $W/expected
done
echo micro/tests/boot/Notes.ml >> $W/files
ordered micro/net >> $W/files
echo micro/apps/Utils.ml >> $W/files
echo micro/tests/boot/Shell.ml >> $W/files
echo micro/apps/Vcs.ml >> $W/files
echo micro/tests/boot/Versions.ml >> $W/files
{ files $(cat $W/files); list init $(cat $W/files); echo; } > $W/input
check() { # the run's number, the console's input
  cat $W/expected micro/tests/boot/Notes.out$1 micro/tests/boot/Shell.out \
    micro/tests/boot/Versions.out$1 > $W/expected$1
  timeout 600 $MM -m 64 -d $W/disk $W/boot.img < $2 > $W/got$1 2>&1 || true
  if ! cmp -s $W/expected$1 $W/got$1; then
    echo "FAIL  the boot's run $1"; diff $W/expected$1 $W/got$1 | head -20
    exit 1
  fi
}
check 1 $W/input
check 2 /dev/null
# A third, on an empty disk: a module whose start raises, named.
init="$(ordered micro/lib) micro/tests/boot/Raises.ml"
{ files $init; list init $init; echo; } > $W/input3
rm -f $W/disk
timeout 600 $MM -m 64 -d $W/disk $W/boot.img < $W/input3 > $W/got3 2>&1 || true
said="micro/tests/boot/Raises.ml: exception Not_found at its start"
[ "$(cat $W/got3)" = "$said" ] ||
  { echo "FAIL  the boot's run 3"; cat $W/got3; exit 1; }
n=$(echo $programs | wc -w | tr -d " ")
echo "ok    the boot made the disk, ran $n programs from it twice, a file kept; a module's exception named"
