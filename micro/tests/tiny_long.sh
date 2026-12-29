#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# micro-machine on t-IX at length, make test-long's (tiny.sh, make
# test's, runs the corpus's programs). u-IX's boot itself takes hours
# there: it is made natively, saved (-save) at the console's first
# read, and resumed on t-IX (-resume) with phrases, whose answers must
# be the native resume's. micro-ml.texe, the compiler built by tiny-ml
# (micro/Buildfile), makes u-IX's boot image on t-IX from
# u-IX's sources, put in /ix: the host's image, byte for byte. Last,
# u-IX's window: booted natively at 640 by 480 to its screen, saved,
# and resumed on t-IX with -window, its screen drawn on tiny-kernel's
# in Plan 9's colours; that screen's md5 must be the recorded one
# (tiny/window.md5; RECORD=1 records it, and tiny/window.png to see
# it). A run takes some 4 minutes.
# It reads a build: the two texes, t-IX's (its boot.img and system/,
# as tiny/Makefile's images make them), micro-ml and KFS_tests' Cat.
#   micro/tests/tiny_long.sh micro-machine.texe micro-ml.texe tix-directory
# TM names another tiny-machine than bin/'s, as tiny-machine-jit:
#   TM="_mk/5/tiny/tiny-machine-jit -jit" micro/tests/tiny_long.sh ...

TEXE=$1
MLTEXE=$2
X=$3
. "$(dirname "$0")/../host.sh"
work
LAUNCHER=micro/tests/screen/Launcher.txt
CAT=$ROOT/_build/default/tiny/tests/KFS_tests/Cat.exe
M="${TM:-$ROOT/bin/tiny-machine} -date 820540800 -seed 1"
# (one phrase, from the disk: each takes about 15 s on t-IX)
PHRASES='Utils.wc (Utils.cat "micro/tests/corpus/hello.ml")'

tix_root $W/root $X $TEXE
cp $MLTEXE $W/root/bin/micro-ml
# u-IX's sources, for micro-ml on t-IX, by the paths the host's has
mkdir -p $W/root/ix/micro/machine $W/root/ix/micro/compiler
cp -R micro/lib micro/kernel $W/root/ix/micro/
cp micro/compiler/*.ml $W/root/ix/micro/compiler/
cp micro/machine/Opcode.ml $W/root/ix/micro/machine/
# u-IX booted to its console, saved, with its disk
boot_image $W/boot.img
system_input Console > $W/input
$MM -m 7 -d $W/root/micro/disk -save $W/root/micro/state $W/boot.img \
  < $W/input > /dev/null || { echo "FAIL  the native boot"; exit 1; }
cp $W/root/micro/disk $W/disk.native
# and to its screen, saved at its first wait for an event
system_input Desktop > $W/input.window
: > $W/none
$MM -m 7 -d $W/disk.window -size 640x480 -events $W/none -save $W/state.window \
  $W/boot.img < $W/input.window > /dev/null ||
  { echo "FAIL  the native boot to the screen"; exit 1; }
echo "$PHRASES" > $W/root/micro/phrases
$MM -d $W/disk.native -resume $W/root/micro/state < $W/root/micro/phrases \
  > $W/console.expected
tix_disk $W/root $W/disk.img || exit 1
{ echo rc
  echo "cd /ix"
  echo "micro-ml -L micro/lib -L micro/kernel -o /micro/boot.img" $COMPILER \
    micro/kernel/image/Load.ml micro/kernel/image/Toplevel.ml \
    micro/kernel/image/Boot.ml
  echo "micro-machine -d /micro/disk -resume /micro/state < /micro/phrases > /micro/console.out"
  echo exit
} | timeout 600 $M -d $W/disk.img $X/boot.img > $W/session ||
  { echo "FAIL  the session:"; cat $W/session; exit 1; }

fails=0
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

# The window: a session of its own, its keys the events'
tix_root $W/root2 $X $TEXE
cp $W/state.window $W/root2/micro/state
cp $W/disk.window $W/root2/micro/disk
tix_disk $W/root2 $W/disk2.img || exit 1
# (at 20 M instructions, the kernel's shell up)
echo '20000000 k micro-machine -d /micro/disk -window -resume /micro/state\n' \
  > $W/window.events
timeout 600 $M -d $W/disk2.img -events $W/window.events -screen $W/window.ppm \
  $X/boot.img > /dev/null
T=$ROOT/micro/tests/tix
sum=$(md5sum < $W/window.ppm | cut -c1-32)
if [ -n "$RECORD" ]; then
  echo $sum > $T/window.md5
  pnmtopng $W/window.ppm > $T/window.png
  echo "recorded $T/window.md5, $T/window.png"
elif [ "$sum" = "$(cat $T/window.md5)" ]; then
  echo "ok    u-IX's window, resumed on t-IX: the screen recorded"
else
  echo "FAIL  u-IX's window on t-IX: the screen is not the recorded one"
  fails=$((fails + 1))
fi
exit $fails
