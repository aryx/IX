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
# host and compared to the corpus's. Then the network: tests/net/Get.ml
# gets pages over u-IX's TCP (micro-machine -net), which tiny-machine
# answers from tests/net/www (-net dir). u-IX's boot, micro-ml on t-IX
# and u-IX's window take minutes there: tiny_long.sh, make test-long's.
# It reads a build: the texe, t-IX's (its boot.img and system/, as
# tiny/Makefile's images make them), micro-ml and KFS_tests' Cat.
#   micro/tests/tiny.sh micro-machine.texe tix-directory

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
TEXE=$1
X=$2
ML=$ROOT/_build/default/micro/compiler/unix/MicroML.exe
CAT=$ROOT/_build/default/tiny/tests/KFS_tests/Cat.exe
M="$ROOT/bin/tiny-machine -date 820540800 -seed 1"
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
PROGS="hello fact"

cd $ROOT
mkdir -p $W/root/micro
cp -R $X/system/. $W/root/
cp $TEXE $W/root/bin/micro-machine
for p in $PROGS; do
  $ML -L micro/lib -L micro/kernel -o $W/root/micro/$p.img \
    micro/tests/corpus/$p.ml || exit 1
done
$ML -L micro/lib -L micro/kernel -L micro/net -o $W/root/micro/get.img \
  micro/tests/net/Get.ml || exit 1
(cd $W/root && $ROOT/bin/tiny-mkfs -m 32 $W/disk.img \
   $(find . -type f | sed 's|^\./||' | LC_ALL=C sort | sed 's|.*|&=&|')) ||
  exit 1
truncate -s 64M $W/disk.img
{ echo rc
  for p in $PROGS; do echo "micro-machine /micro/$p.img > /micro/$p.out"; done
  echo "micro-machine -net /micro/get.img > /micro/get.out"
  echo exit
} | timeout 600 $M -net micro/tests/net/www -d $W/disk.img $X/boot.img \
  > $W/session ||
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
$CAT $W/disk.img micro/get.out > $W/get.out 2>&1
if cmp -s $W/get.out micro/tests/net/get.expected; then
  echo "ok    get: pages over u-IX's TCP, tiny-machine -net answering"
else
  echo "FAIL  get:"; diff $W/get.out micro/tests/net/get.expected | head -10
  fails=$((fails + 1))
fi
exit $fails
