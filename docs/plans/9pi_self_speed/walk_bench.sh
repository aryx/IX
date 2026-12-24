#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The walk's cost alone (plan_9pi_self_speed.md, 2026-12-24): on a card
# with /src (make self's, after its build), ls -l of 4 deep relative
# paths doubled N times (4 * 2^N stats, one program run, so no exec in
# them), its time at the console; with PLUGIN, QEMU's hotblocks plugin
# too (OUT/hotblocks.txt, for hotblocks.py; N=0 the session to
# subtract).
#   walk_bench.sh CARD KERNEL N OUT [PLUGIN]
# KERNEL: kernel-pi2-ix.img (SMP); QEMU: qemu-system-arm, or $QEMU.
set -u
card=$1 kernel=$2 n=$3 out=$4 plugin=${5:-}
ix=$(cd "$(dirname "$0")/../../.." && pwd)
mkdir -p "$out"
cp "$card" "$out/card.img"
cat > "$out/cmds" <<EOC
cd /src/languages/ml
p=(../../lib_core/collections/Hashtbl.ml ../../lib_core/collections/List.ml ../../kernels/9pi/filesystems/Kfs.ml ../../lib_core/commons/Common.ml)
x=(\$p)
for(i in \`{seq $n}) x=(\$x \$x)
time ls -l \$x > /dev/null
cat /dev/lockstat
EOC
p=()
[ -n "$plugin" ] && p=(-plugin "$plugin,inline=on,limit=0" -d plugin -D "$out/hotblocks.txt")
"$ix/kernels/lib_machine/session.py" --prompt "% " --timeout 900 \
  --out "$out/console.txt" --lines "$out/cmds" -- \
  "${QEMU:-qemu-system-arm}" -M raspi2b \
  -device loader,file="$kernel",addr=0x8000,cpu-num=0,force-raw=on \
  -device loader,addr=0x8000,cpu-num=1 -device loader,addr=0x8000,cpu-num=2 \
  -device loader,addr=0x8000,cpu-num=3 -nographic "${p[@]}" \
  -drive file="$out/card.img",if=sd,format=raw > /dev/null 2>&1
rm -f "$out/card.img"
grep -A1 "time ls" "$out/console.txt" | tail -1 | cut -c1-30
