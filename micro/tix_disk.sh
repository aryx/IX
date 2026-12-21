#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# t-IX's root disk with u-IX ready on it (make tix-disk), for u-IX
# under t-IX under m-IX: mini-9pi's card has it in /usr/pad/tiny, where
# its t-ix command boots t-IX from it. u-IX's boot takes hours on t-IX,
# so u-IX is booted here, natively, and saved twice: at its console's
# first read, and at its screen's first wait (640 by 480, in t-IX's
# 1024 by 768). The disk holds t-IX's system, as tiny/Makefile's images
# make it, micro-machine.texe as /bin/micro-machine, the two saved
# states and u-IX's disks in /micro, and u-ix in /usr/glenda, the
# home, the script that resumes
# one (rc u-ix, or rc u-ix -window, at t-IX's prompt).
# It reads a build: micro-machine.texe (make tix), t-IX's system
# (make -C ../tiny images), and micro-ml and micro-machine for the host
# (make stage0).
#   micro/tix_disk.sh out.img
set -e
OUT=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
. "$(dirname "$0")/host.sh"
work
tix_root $W/root tiny/_make micro/micro-machine.texe
boot_image $W/boot.img
system_input Console > $W/input
$MM -m 6 -d $W/root/micro/disk -save $W/root/micro/state $W/boot.img \
  < $W/input > /dev/null
system_input System > $W/input.window
: > $W/none
$MM -m 6 -d $W/root/micro/disk.window -size 640x480 -events $W/none \
  -save $W/root/micro/state.window $W/boot.img < $W/input.window > /dev/null
# (each run on a copy of the disk saved with the state: the state's
# memory knows the disk as it was then)
mkdir -p $W/root/usr/glenda
cat > $W/root/usr/glenda/u-ix <<'EOF'
# u-IX resumed where it was saved, at its console or, with -window,
# at its screen (micro/tix_disk.sh): rc u-ix [-window]
if(~ $1 -window) {
  cp /micro/disk.window /micro/disk.run
  micro-machine -d /micro/disk.run -window -resume /micro/state.window
}
if(! ~ $1 -window) {
  cp /micro/disk /micro/disk.run
  # (u-IX was saved after its prompt: it is said again here)
  echo 'u-IX resumed at its console: a phrase (1 + 2), or ctrl-d to leave'
  echo -n '% '
  micro-machine -d /micro/disk.run -resume /micro/state
}
EOF
# (room for the copy and what u-IX writes)
size=$(du -sm $W/root | cut -f1)
(cd $W/root && $ROOT/bin/tiny-mkfs -m $((size + 12)) $OUT \
   $(find . -type f | sed 's|^\./||' | LC_ALL=C sort | sed 's|.*|&=&|'))
echo "$OUT: t-IX's root, u-IX on it ($((size + 12)) MB)"
