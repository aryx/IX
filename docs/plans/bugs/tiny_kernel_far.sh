#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# tiny-kernel's KFS bounds neither a file's offset (sys_seek takes any
# offset >= 0) nor its blocks (fs_slot has no case past the double
# indirect one): a program seeks far, writes 32 bytes, then makes
# another file (ix.md, "tiny-kernel: a write at a far offset"). Its C
# compiled and linked on tiny-kernel, from a second disk made here, on
# a copy of tiny's system disk (make in tiny/ first).
# usage: docs/plans/bugs/tiny_kernel_far.sh [offset]
#   0x3ffffff0 (default): off + d past 2^30, the machine stops;
#   0x4100000: past the double indirect block, a 68 MB file accepted.

ROOT=$(cd $(dirname $0)/../../.. && pwd)
T=$ROOT/tiny; B=$ROOT/bin
off=${1:-0x3ffffff0}
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
[ -f $T/_make/disk.img ] || { echo "no tiny/_make/disk.img: make in tiny/"; exit 1; }
cat > $W/far.c <<EOF
#include "user.h"

int
main(int argc, char **argv)
{
	int fd, r, k;
	char buf[32];

	for(k = 0; k < 32; k++)
		buf[k] = 'x';
	fd = open("/far", O_CREATE | O_RDWR);
	print("seek: %d\n", seek(fd, $off, 0));
	r = write(fd, buf, 32);
	print("write: %d\n", r);
	close(fd);
	fd = open("/after", O_CREATE | O_RDWR);
	print("a new file after it: %d\n", write(fd, buf, 10));
	close(fd);
	print("still running\n");
	exit(0);
}
EOF
(cd $W && $B/tiny-mkfs -m 8 src.img far.c=far.c) || exit 1
cp $T/_make/disk.img $W/disk.img
truncate -s 64M $W/disk.img $W/src.img
printf '%s\n' rc 'cd /src; cc -I /lib/c -o /far.o far.c; cd /' \
  'lk -o far /lib/c/start.o /lib/c/udivmod.o /lib/c/libc.o /lib/c/sys.o far.o' \
  ./far 'ls -l /far /after' 'echo done' exit > $W/keys
timeout --foreground 300 $B/tiny-machine -date 820540800 -seed 1 \
  -d $W/disk.img -d $W/src.img $T/_make/boot.img < $W/keys 2>&1 | tail -8
