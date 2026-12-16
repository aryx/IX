#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# micro-ml compiling itself on u-IX, from the disk (stages 4 and 5).
# The host's micro-ml compiles the boot image (micro/tests/boot.sh) and
# the compiler with Self.ml as its main, c1.img. On micro-machine, the
# boot writes the sources to an empty disk, then loads the library,
# the kernel's files and the compiler with Self, which compiles the
# sources that the disk's file build lists to c2.img, on the disk and
# on the console. The two must be the same bytes: micro-ml on u-IX
# does what micro-ml on the host does. That is also the fixpoint: c2
# being c1, it would make c1 again.
#   micro/tests/self.sh [megs]
set -e
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
ML=${ML:-$ROOT/_build/default/micro/compiler/unix/MicroML.exe}
MM=${MM:-$ROOT/_build/default/micro/machine/unix/MicroMachine.exe}
MEGS=${1:-64}
W=${KEEP:-$(mktemp -d)}
[ -n "$KEEP" ] || trap "rm -rf $W" EXIT
# The same names for both compilers: they are in the image's
# Match_failure.
cd $ROOT
. micro/host.sh
L=micro/lib
K=micro/kernel
boot_image $W/boot.img
$ML -L $L -L $K -o $W/c1.img $COMPILER micro/compiler/Self.ml
lib=$(ordered $L)
kernel=$(ordered $K)
# Heap is not loaded: the image's collector is the one.
init="$lib $K/Mem.ml $K/Cap.ml $K/Disk.ml $K/Files.ml $COMPILER
  micro/compiler/Self.ml"
build="$lib $kernel $COMPILER micro/compiler/Self.ml"
{ files $build; list init $init; list build $build; echo; } > $W/input
rm -f $W/disk
timeout 600 $MM -m $MEGS -d $W/disk $W/boot.img < $W/input > $W/c2.img ||
  { echo "FAIL  c1 did not compile itself"; head -c 300 $W/c2.img; exit 1; }
cmp $W/c1.img $W/c2.img || { echo "FAIL  c2.img differs from c1.img"; exit 1; }
bytes=$(wc -c < $W/c1.img | tr -d " ")
echo "ok    micro-ml compiled itself from the disk: the same image, $bytes bytes"
