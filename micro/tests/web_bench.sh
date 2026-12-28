#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# u-ix.html's speed without a browser (docs/plans/done/plan_web_speed.md,
# step 3): measure.sh's boot of the whole system and its speed session
# (speed/events), run by micro-machine natively, then by
# js_of_ocaml's build under node (machine/hosts/web/bench/MicroMachineBench),
# without and with the page's JIT (machine/jit/js/). For each, the
# seconds and the instructions; the consoles and the last screens must
# be the native run's. Not a test of make test: a minute, and its
# numbers are the host's.
# It reads a build: micro-ml, micro-machine and the bench, which it
# makes (dune, js_of_ocaml).
#   micro/tests/web_bench.sh [-prof]   -prof: node's profile of the JIT's
#                                      run, the functions' own time

. "$(dirname "$0")/../host.sh"
work; [ -n "$KEEP" ] && { trap - EXIT; echo "work: $W"; }
prof=0; [ "$1" = -prof ] && prof=1
dune build ./micro/machine/hosts/web/bench/MicroMachineBench.bc.js
BENCH=$ROOT/_build/default/micro/machine/hosts/web/bench/MicroMachineBench.bc.js
boot_image $W/boot.img || exit 1
LAUNCHER=micro/tests/screen/Launcher.txt
system_input Desktop > $W/input
head -c $((2048 * 1024)) /dev/zero > $W/disk0
run() { # name command...
  local name=$1; shift
  cp $W/disk0 $W/disk
  local t0=$(date +%s.%N)
  "$@" > $W/$name.out 2> $W/$name.err
  local t1=$(date +%s.%N)
  local n=$(sed -n 's/^micro-machine: \([0-9]*\) instructions.*/\1/p' $W/$name.err)
  local same=another
  cmp -s $W/native.out $W/$name.out && cmp -s $W/native.ppm $W/$name.ppm &&
    same=same
  echo "$name: $(echo "$t1 $t0" | awk '{ printf "%.1f s", $1 - $2 }'), $n instructions, the console and screen: the $same"
  grep -- "-jit:" $W/$name.err || true
}
run native $MM -m 64 -d $W/disk -events micro/tests/speed/events \
  -screen $W/native.ppm -count $W/boot.img < $W/input
P=; [ $prof = 1 ] && P="--cpu-prof --cpu-prof-dir=$W/prof"
run node node $BENCH -m 64 -d $W/disk -events micro/tests/speed/events \
  -input $W/input -screen $W/node.ppm $W/boot.img
run node-jit node $P $BENCH -jit -m 64 -d $W/disk \
  -events micro/tests/speed/events -input $W/input -screen $W/node-jit.ppm \
  $W/boot.img
if [ $prof = 1 ]; then
  python3 - $W/prof/*.cpuprofile <<'PY'
import json, sys, collections
p = json.load(open(sys.argv[1])); nodes = {n['id']: n for n in p['nodes']}
own = collections.Counter()
for s, d in zip(p['samples'], p['timeDeltas']):
    f = nodes[s]['callFrame']; own[(f['functionName'] or '(a closure)') + ':' + str(f['lineNumber'])] += d
total = sum(own.values())
for k, v in own.most_common(15): print(f"  {100 * v / total:5.1f}%  {k}")
PY
fi
