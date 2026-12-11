#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# micro-machine on t-IX (micro/docs/plans/plan_micro_under_tiny.md):
# micro-machine.texe, the machine built by tiny-ml (micro/machine/
# Buildfile), runs programs of u-IX's corpus on tiny-kernel. The
# host's micro-ml compiles them; a copy of t-IX's system disk gets
# them in /micro and the program in /bin/micro-machine; a session runs
# each, its output in /micro/name.out, read back from the disk on the
# host and compared to the corpus's. u-IX's boot itself takes hours
# there: it is made natively, saved (-save) at the console's first
# read, and resumed on t-IX (-resume) with phrases, whose answers must
# be the native resume's. And micro-ml.texe, the compiler built by
# tiny-ml (micro/compiler/Buildfile), makes u-IX's boot image on t-IX
# from u-IX's sources, put in /ix: the host's image, byte for byte.
# It reads a build: the two texes, t-IX's (its boot.img and system/,
# as tiny/Makefile's images make them), micro-ml and KFS_tests' Cat.
#   micro/tests/tiny.sh micro-machine.texe micro-ml.texe tix-directory

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
TEXE=$1
MLTEXE=$2
X=$3
ML=$ROOT/_build/default/micro/compiler/MicroML.exe
CAT=$ROOT/_build/default/tiny/tests/KFS_tests/Cat.exe
M="$ROOT/bin/tiny-machine -date 820540800 -seed 1"
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
PROGS="hello fact"
MM=$ROOT/_build/default/micro/machine/unix/MicroMachine.exe
# (one phrase, from the disk: each takes about 15 s on t-IX)
PHRASES='Utils.wc (Utils.cat "micro/tests/corpus/hello.ml")'

cd $ROOT
mkdir -p $W/root/micro
cp -R $X/system/. $W/root/
cp $TEXE $W/root/bin/micro-machine
cp $MLTEXE $W/root/bin/micro-ml
# u-IX's sources, for micro-ml on t-IX, by the paths the host's has
mkdir -p $W/root/ix/micro/machine $W/root/ix/micro/compiler
cp -R micro/lib micro/kernel $W/root/ix/micro/
cp micro/compiler/*.ml micro/compiler/*.mli $W/root/ix/micro/compiler/
cp micro/machine/Opcode.ml micro/machine/Opcode.mli $W/root/ix/micro/machine/
for p in $PROGS; do
  $ML -L micro/lib -L micro/kernel -o $W/root/micro/$p.img \
    micro/tests/corpus/$p.ml || exit 1
done
# u-IX booted to its console, saved, with its disk
ML=$ML . micro/host.sh
boot_image $W/boot.img
init=$(system Console)
{ files $init $SYSTEM_FILES; list init $init; echo; } > $W/input
$MM -m 6 -d $W/root/micro/disk -save $W/root/micro/state $W/boot.img \
  < $W/input > /dev/null || { echo "FAIL  the native boot"; exit 1; }
cp $W/root/micro/disk $W/disk.native
echo "$PHRASES" > $W/root/micro/phrases
$MM -d $W/disk.native -resume $W/root/micro/state < $W/root/micro/phrases \
  > $W/console.expected
(cd $W/root && $ROOT/bin/tiny-mkfs -m 32 $W/disk.img \
   $(find . -type f | sed 's|^\./||' | LC_ALL=C sort | sed 's|.*|&=&|')) ||
  exit 1
truncate -s 64M $W/disk.img
{ echo rc
  echo "cd /ix"
  echo "micro-ml -L micro/lib -L micro/kernel -o /micro/boot.img" $COMPILER \
    micro/kernel/Load.ml micro/kernel/Toplevel.ml micro/kernel/Boot.ml
  for p in $PROGS; do echo "micro-machine /micro/$p.img > /micro/$p.out"; done
  echo "micro-machine -d /micro/disk -resume /micro/state < /micro/phrases > /micro/console.out"
  echo exit
} | timeout 600 $M -d $W/disk.img $X/boot.img > $W/session ||
  { echo "FAIL  the session:"; cat $W/session; exit 1; }

fails=0
for p in $PROGS; do
  $CAT $W/disk.img micro/$p.out > $W/$p.out 2>&1
  if cmp -s $W/$p.out micro/tests/corpus/$p.out; then
    echo "ok    $p: its output on t-IX the corpus's"
  else
    echo "FAIL  $p:"; diff $W/$p.out micro/tests/corpus/$p.out | head -10
    fails=$((fails + 1))
  fi
done
$CAT $W/disk.img micro/boot.img > $W/boot.tix 2>&1
if cmp -s $W/boot.tix $W/boot.img; then
  echo "ok    u-IX's boot image made on t-IX by micro-ml.texe: the host's"
else
  echo "FAIL  the boot image made on t-IX:"; head -c 300 $W/boot.tix
  fails=$((fails + 1))
fi
$CAT $W/disk.img micro/console.out > $W/console.out 2>&1
if cmp -s $W/console.out $W/console.expected; then
  echo "ok    u-IX booted natively, resumed on t-IX: its phrase answered as natively"
else
  echo "FAIL  u-IX resumed:"; diff $W/console.out $W/console.expected | head -10
  fails=$((fails + 1))
fi
exit $fails
