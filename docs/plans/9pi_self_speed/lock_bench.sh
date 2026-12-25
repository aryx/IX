#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# Does a core waiting for the kernel's lock slow the one holding it?
# (plan_9pi_self_speed.md, 2026-12-25). On a card with /src (make
# self's, after its build), K ls -l at once, each of 4 deep relative
# paths doubled N times (4 * 2^N stats each), their time at the console
# and /dev/lockstat's Stat line, whose time over its count is the lock
# held for one stat. With busy, one ls beside three loops of spin ints,
# cores busy in user mode and taking no lock.
#   lock_bench.sh CARD KERNEL N K OUT [busy]
# KERNEL: kernel-pi2-ix.img built with SMP=1; QEMU: qemu-system-arm,
# or $QEMU.
set -u
card=$1 kernel=$2 n=$3 k=$4 out=$5 busy=${6:-}
ix=$(cd "$(dirname "$0")/../../.." && pwd)
mkdir -p "$out"
cp "$card" "$out/card.img"
cmd='ls -l $x > /dev/null'
all=$cmd
for i in $(seq 2 "$k"); do all="$all & $cmd"; done
if [ -n "$busy" ]; then
  run="rc -c 'for(k in 1 2 3) { for(j in \`{seq 10}) spin 1 ints > /dev/null } & sleep 1; time $cmd; wait'"
else
  run="time rc -c '$all; wait'"
fi
cat > "$out/cmds" <<EOC
cd /src/languages/ml
p=(../../lib_core/collections/Hashtbl.ml ../../lib_core/collections/List.ml ../../kernels/9pi/filesystems/Kfs.ml ../../lib_core/commons/Common.ml)
x=(\$p)
for(i in \`{seq $n}) x=(\$x \$x)
$run
cat /dev/lockstat
EOC
"$ix/kernels/lib_machine/session.py" --prompt "% " --timeout 600 \
  --out "$out/console.txt" --lines "$out/cmds" -- \
  "${QEMU:-qemu-system-arm}" -M raspi2b \
  -device loader,file="$kernel",addr=0x8000,cpu-num=0,force-raw=on \
  -device loader,addr=0x8000,cpu-num=1 -device loader,addr=0x8000,cpu-num=2 \
  -device loader,addr=0x8000,cpu-num=3 -nographic \
  -drive file="$out/card.img",if=sd,format=raw > /dev/null 2>&1
rm -f "$out/card.img"
grep -m1 '[0-9]r ' "$out/console.txt" | cut -c1-22
s=$(grep '^Stat ' "$out/console.txt")
o=$(grep '^out Stat' "$out/console.txt" | awk '{print $3}')
echo "$s" | awk -v o="${o:-0}" '{ if ($2) printf "%.3f ms of the lock a stat\n", ($3 - o) / $2 }'
