#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The tests of tiny-arm64 (TinyMachine/compat/TinyMachineArm64.ml), its
# law: an image translated to arm64 and run on the host prints what
# tiny-cpu prints, and exits the same. On the programs of
# TinyCPU_tests/ (each with its input), tiny-cc's of TinyC_tests/,
# tiny-ml's of languages/ml/tests/tiny/, and on random ones of every
# instruction with r1-r13's sums printed at the end. Needs an arm64
# host and gcc (its assembler and linker), else skipped.
#
# Usage: TinyMachineArm64_test.sh [N]   (N random programs, default 100)

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
B=$ROOT/_build/default/tiny
T=$B/TinyCPU.exe
A=$B/TinyMachine/compat/TinyMachineArm64.exe
. $ROOT/tiny/tests/link.sh
N=${1:-100}
[ "$(uname -m)" = aarch64 ] && command -v gcc > /dev/null \
  || { echo "skip: not an arm64 host with gcc"; exit 0; }
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
failures=0
fail() { echo "FAIL $*"; failures=$((failures + 1)); }
INPUT="hello tiny machine"

# the law on an image, run with the arguments after it: "same", or what
# differs. The translation is run under the same name, for argv[0];
# both in MB megabytes of memory.
MB=1
law() { # image args...
  local i=$1 d=$1.arm64 b=$(basename $1)
  shift
  mkdir -p $d
  $A -m $MB $i $i.s && gcc -nostdlib -static -o $d/$b $i.s 2> $i.gcc \
    || { echo "not built: $(head -2 $i.gcc)"; return; }
  (cd $(dirname $i) && echo "$INPUT" | timeout 10 $T -m $MB ./$b "$@" 2>&1
   echo "exit $?") > $i.want
  (cd $d && echo "$INPUT" | timeout 10 ./$b "$@" 2>&1; echo "exit $?") > $i.got
  cmp -s $i.want $i.got && echo same || diff $i.want $i.got | head -4
}

for s in $ROOT/tiny/tests/TinyCPU_tests/*.s; do
  p=$(basename $s .s)
  link_tm $W/$p $s || { fail "$p: not linked"; continue; }
  r=$(law $W/$p)
  [ "$r" = same ] && echo "ok $p: translated, prints and exits as tiny-cpu" \
    || fail "$p: $r"
done

# tiny-cc's programs (TinyC_test.sh's), with its runtime
TC="$B/TinyC/TinyC.exe -O3" RT=$ROOT/tiny/runtime/c
mkdir -p $W/c
(cd $RT && $TC -o $W/c/libc.o libc.c) || fail "tiny-cc libc.c"
for c in $ROOT/tiny/tests/TinyC_tests/*.c; do
  p=$(basename $c .c)
  (cd $(dirname $c) && $TC -o $W/c/$p.o $p.c 2> /dev/null) || continue
  link_tm $W/c/$p $RT/start.s $RT/udivmod.s $W/c/libc.o $W/c/$p.o \
    || { fail "$p.c: not linked"; continue; }
  r=$(law $W/c/$p one two)
  [ "$r" = same ] && echo "ok $p.c: translated, prints and exits as tiny-cpu" \
    || fail "$p.c: $r"
done

# tiny-ml's programs of languages/ml/tests/tiny/, linked as tiny-os
# links them (tiny/Buildfile's LIBML: mlsys.c's main, end.s last)
# (in 16 MB, as speed.sh: gc.ml's stack is past 1 MB)
TML="$B/TinyML/TinyML.exe -O3" RM=$ROOT/tiny/runtime/ml MB=16
mkdir -p $W/ml
$TC -o $W/ml/mlsys.o $RM/mlsys.c && ml_lib $W/ml/lib || fail "tiny-ml's library"
for f in $ROOT/languages/ml/tests/tiny/*.ml; do
  p=$(basename $f .ml)
  $TML -L $W/ml/lib -o $W/ml/$p.o $f > /dev/null 2>&1 || continue
  link_tm $W/ml/$p $RT/start.s $RT/udivmod.s $W/c/libc.o $RT/sys.s \
    $W/ml/$p.o $W/ml/mlsys.o $LIB_O $RM/end.s \
    || { fail "$p.ml: not linked"; continue; }
  r=$(law $W/ml/$p)
  [ "$r" = same ] && echo "ok $p.ml: translated, prints and exits as tiny-cpu" \
    || fail "$p.ml: $r"
done

MB=1

# a random program: registers set, then a straight line of every kind
# of instruction (stores and loads in a buffer, branches over one
# instruction, a jal and a jalr), then r1-r13 printed in hex
random() { # seed
  python3 - "$1" <<'EOF'
import random, sys
r = random.Random(int(sys.argv[1]))
reg = lambda: r.randint(1, 13)
src = lambda: r.randint(0, 13)
imm = lambda: r.choice([0, 1, -1, 3, 31, 32, 255, 4095, 4096, -4096, 32767,
                        -32768, r.randint(-32768, 32767)])
uimm = lambda: r.choice([0, 1, 0xff, 0xfff0, 0x8000, 0xffff,
                         r.randint(0, 0xffff)])
out = []
for k in range(1, 14):
    out.append(f"\tli\tr{k}, {r.randint(-2**31, 2**31 - 1)}")
for n in range(120):
    c = r.randrange(9)
    if c == 0:
        op = r.choice("add sub mul div rem and or xor shl shr sar slt sltu"
                      .split())
        out.append(f"\t{op}\tr{reg()}, r{src()}, r{src()}")
    elif c == 1:
        op = r.choice("addi shli shri sari slti sltiu".split())
        out.append(f"\t{op}\tr{reg()}, r{src()}, {imm()}")
    elif c == 2:
        op = r.choice("andi ori xori".split())
        out.append(f"\t{op}\tr{reg()}, r{src()}, {uimm()}")
    elif c == 3:
        out.append(f"\tlui\tr{reg()}, {r.randint(0, 0xffff)}")
    elif c == 4:
        out.append(f"\tla\tr14, buf")
        st, k = r.choice(['stw', 'stb']), 4 * r.randint(0, 15)
        out.append(f"\t{st}\tr{src()}, {k}(r14)")
        # (a word's address aligned: tiny-machine ignores its two low
        # bits, the translation does not)
        ld = r.choice(['ldw', 'ldb'])
        k = 4 * r.randint(0, 15) + (r.choice([0, 1, 3]) if ld == 'ldb' else 0)
        out.append(f"\t{ld}\tr{reg()}, {k}(r14)")
    elif c in (5, 6):
        op = r.choice("beq bne blt bge bltu bgeu".split())
        out.append(f"\t{op}\tr{src()}, r{src()}, s{n}")
        out.append(f"\taddi\tr{reg()}, r{src()}, {imm()}")
        out.append(f"s{n}:")
    elif c == 7:
        out.append(f"\tjal\tr15, s{n}")
        out.append(f"\taddi\tr{reg()}, r0, 7")
        out.append(f"s{n}:")
    else:
        out.append(f"\tla\tr14, s{n}")
        out.append(f"\tjalr\tr15, 0(r14)")
        out.append(f"\taddi\tr{reg()}, r0, 9")
        out.append(f"s{n}:")
# r1-r13 in hex, by a loop over them stored in buf
for k in range(1, 14):
    out.append(f"\tla\tr14, buf")
    out.append(f"\tstw\tr{k}, {64 + 4 * k}(r14)")
out += ["\tli\tr13, 1", "pr:\tla\tr14, buf", "\tshli\tr12, r13, 2",
        "\tadd\tr12, r12, r14", "\tldw\tr5, 64(r12)", "\tli\tr6, 8",
        "\tla\tr2, hex", "hx:\tshri\tr7, r5, 28", "\tla\tr8, digits",
        "\tadd\tr8, r8, r7", "\tldb\tr7, 0(r8)", "\tstb\tr7, 0(r2)",
        "\taddi\tr2, r2, 1", "\tshli\tr5, r5, 4", "\taddi\tr6, r6, -1",
        "\tbne\tr6, r0, hx", "\tli\tr7, 10", "\tstb\tr7, 0(r2)",
        "\tli\tr1, 1", "\tla\tr2, hex", "\tli\tr3, 9", "\tsys\t1",
        "\taddi\tr13, r13, 1", "\tli\tr12, 14", "\tbne\tr13, r12, pr",
        "\tli\tr1, 0", "\tsys\t0",
        "digits:\t.ascii \"0123456789abcdef\"", "\t.align 4",
        "hex:\t.space 12", "buf:\t.space 128"]
print("\n".join(out))
EOF
}

bad=0
for k in $(seq 1 $N); do
  random $k > $W/r$k.s
  if ! link_tm $W/r$k $W/r$k.s 2> $W/r$k.err; then
    bad=$((bad + 1)); [ $bad = 1 ] && fail "random $k: $(head -2 $W/r$k.err)"
    continue
  fi
  r=$(law $W/r$k)
  [ "$r" = same ] \
    || { bad=$((bad + 1)); [ $bad -le 3 ] && fail "random $k: $r"; }
done
[ $bad = 0 ] && echo "ok $N random programs: translated, the same registers"

echo "$failures failure(s)"
[ $failures = 0 ]
