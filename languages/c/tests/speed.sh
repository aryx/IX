#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The C compilers' times, on arm64, here, as ../../ml/tests/speed.sh's
# for ML: bench/compcert/'s programs (CompCert's benchmarks, its
# README.md), each built by
#   gcc-O3, gcc-O0  the host's gcc and glibc
#   mini-cc         mini-cc (compat's code, 7c's), goken's libc compiled
#                   by mini-cc -O3 (linker/tests/libc.sh), linked by
#                   mini-ld; Plan 9's names by mini.h, an allocator
#                   that frees by mini.c
#   mini-cc-O3      the same, mini-cc -O3 (ssa/)
#   tiny-arm64      tiny-cc, the program run through cpp first with
#                   tiny.h (tiny-cc's preprocessor has no #ifdef),
#                   tiny/runtime/c's libc and tiny.c, linked by tiny-lk
#                   as tiny-cc's tests are; the image translated by
#                   tiny-arm64 (-m TINY_MB) and linked by gcc: the
#                   code's time, with the translation's cost (1.7
#                   arm64 instructions for one of tiny-cpu's)
#   tiny-cc         that image run by tiny-cpu -m TINY_MB, an emulator
#                   (not by default: 300 times gcc-O3's time)
# A program's stdout is compared with its .out (CompCert's
# Results/), and it must exit with 0; then it runs N times, its best
# time kept. tiny-cc builds the ten without floating point or long
# long; the others are an x in its columns. A table of milliseconds:
# x, not built (the reason in $W/<compiler>/<prog>.log); !, a wrong
# output or exit; t, past
# TIMEOUT seconds. Then each compiler's geometric mean of its time over
# gcc-O3's, on the programs both ran right (how many in brackets), and
# again on the programs every column ran right (on all). All
# is also in $W/speed.txt. Needs ~/goken (its libc and headers).
# usage: speed.sh workdir [prog.c...]   (default: all)
#   N=3 COMPILERS="mini-cc-O3 tiny-arm64" speed.sh /tmp/cspeed
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
B=$ROOT/languages/c/tests/bench/compcert
IX=$ROOT/_build/default
W=$(realpath -m $1); shift
N=${N:-5}; TIMEOUT=${TIMEOUT:-60}; TINY_MB=${TINY_MB:-32}
progs=("$@")
[ ${#progs[@]} = 0 ] && progs=($(ls $B/*.c | grep -v '/tiny\.c$\|/mini\.c$'))
COMPILERS=${COMPILERS:-gcc-O3 gcc-O0 mini-cc mini-cc-O3 tiny-arm64}
# (gcc-O3 always: the means are over its times)
[[ " $COMPILERS " == *" gcc-O3 "* ]] || COMPILERS="gcc-O3 $COMPILERS"
want() { [[ " $COMPILERS " == *" $1 "* ]]; }

rm -rf $W; mkdir -p $W/run
names=(); for p in "${progs[@]}"; do names+=($(basename $p .c)); done
src() { echo $B/$1.c; }
# its source for mini-cc and tiny-cc: its #include <...> lines replaced
# by one header's
with() { echo "#include \"$1\""; sed '/^#include </d' $(src $2); }

build_gcc() {   # compiler flag
  mkdir -p $W/$1
  for b in ${names[@]}; do
    # (gnu89's inline: spectral's eval_A has no other definition, and
    # -O0 inlines nothing, goken's mkfile)
    gcc $2 -w -fgnu89-inline -o $W/$1/$b $(src $b) -lm > $W/$1/$b.log 2>&1
  done
}
G=$HOME/goken/include
build_mini() {   # compiler flags
  local d=$W/$1 b I="-I$B -I$G -I$G/ALL -I$G/arch/arm64"
  mkdir -p $d
  $IX/languages/c/Main.exe -m 7 $2 $I -o $d/mini.7 $B/mini.c || return
  for b in ${names[@]}; do
    (with mini.h $b > $d/$b.c &&
     $IX/languages/c/Main.exe -m 7 $2 $I -o $d/$b.7 $d/$b.c &&
     $IX/linker/Main.exe -m 7 -H7 -o $d/$b $d/$b.7 $d/mini.7 \
       $W/libc/t/libc.a) > $d/$b.log 2>&1 || rm -f $d/$b
  done
}
build_tiny() {
  local d=$W/tiny-cc b RT=$ROOT/tiny/runtime TC="$IX/tiny/TinyC/TinyC.exe -O3"
  local A64=$IX/tiny/TinyMachine/compat/TinyMachineArm64.exe
  pp() { cpp -P -nostdinc -undef -Dregister= -I$B -I$RT/c "$@"; }
  . $ROOT/tiny/tests/link.sh
  mkdir -p $d $W/tiny-arm64
  $TC -o $d/libc.o $RT/c/libc.c && pp $B/tiny.c > $d/tiny.c &&
    $TC -o $d/tiny.o $d/tiny.c || return
  for b in ${names[@]}; do
    (with tiny.h $b | pp - > $d/$b.c && $TC -o $d/$b.o $d/$b.c &&
     link_tm $d/$b $RT/c/start.s $RT/c/udivmod.s $d/libc.o $d/tiny.o \
       $d/$b.o $RT/ml/end.s) > $d/$b.log 2>&1 || { rm -f $d/$b; continue; }
    want tiny-arm64 || continue
    ($A64 -m $TINY_MB $d/$b $W/tiny-arm64/$b.s && gcc -nostdlib -static \
       -o $W/tiny-arm64/$b $W/tiny-arm64/$b.s) > $W/tiny-arm64/$b.log 2>&1
  done
}
echo "building ${#names[@]} programs with: $COMPILERS"
build_gcc gcc-O3 -O3 &
want gcc-O0 && build_gcc gcc-O0 -O0 &
if want mini-cc || want mini-cc-O3; then
  # goken's libc, once (libc.sh: in $W/libc/t/libc.a)
  (MINICC=1 MINICC_FLAGS=-O3 $ROOT/linker/tests/libc.sh 7 $W/libc \
     > $W/libc.log 2>&1 || echo "goken's libc: failed ($W/libc.log)"
   want mini-cc && build_mini mini-cc "" &
   want mini-cc-O3 && build_mini mini-cc-O3 -O3 &
   wait) &
fi
{ want tiny-cc || want tiny-arm64; } && build_tiny &
wait

# the runs, one at a time
CPU=$IX/tiny/TinyCPU.exe
exe() {
  [ $1 = tiny-cc ] && echo "$CPU -m $TINY_MB $W/$1/$2" || echo $W/$1/$2
}
# a run's microseconds, or t
run_us() {   # compiler prog
  local t0 t1
  t0=$(date +%s%N)
  (cd $W/run && timeout $TIMEOUT $(exe $1 $2) < /dev/null > /dev/null \
     2>&1) || [ $? != 124 ] || { echo t; return; }
  t1=$(date +%s%N)
  echo $(( (t1 - t0) / 1000 ))
}
fmt() {
  awk -v u=$1 'BEGIN { ms = u / 1000
    if (ms >= 100) printf "%d", ms + 0.5; else printf "%.1f", ms }'
}
declare -A cell us
for b in ${names[@]}; do
  for c in $COMPILERS; do
    if [ ! -f $W/$c/$b ]; then cell[$c,$b]=x; continue; fi
    # the first of the N timed runs, its output checked as a file
    # (mandelbrot's is bytes, with NULs)
    t0=$(date +%s%N)
    (cd $W/run && timeout $TIMEOUT $(exe $c $b) < /dev/null \
       > $W/$c/$b.out 2> $W/$c/$b.err)
    st=$?
    t1=$(date +%s%N)
    [ $st = 124 ] && { cell[$c,$b]=t; continue; }
    [ $st = 0 ] && cmp -s $W/$c/$b.out $B/$b.out && mark= || mark='!'
    best=$(( (t1 - t0) / 1000 ))
    for i in $(seq 2 $N); do
      t=$(run_us $c $b)
      [ $t = t ] && { best=t; break; }
      [ $t -lt $best ] && best=$t
    done
    if [ $best = t ]; then cell[$c,$b]=t
    else
      cell[$c,$b]="$(fmt $best)$mark"
      [ -z "$mark" ] && us[$c,$b]=$best
    fi
  done
done

# the table, then the summary
{
  printf "%-12s" "ms"; for c in $COMPILERS; do printf "%12s" $c; done; echo
  for b in ${names[@]}; do
    printf "%-12s" $b
    for c in $COMPILERS; do printf "%12s" ${cell[$c,$b]}; done; echo
  done
  # the means: on the programs each column ran right, then on those
  # every column did (tiny-cc's, when it is one)
  mean() {   # label all
    printf "%-12s" "$1"
    for c in $COMPILERS; do
      n=0; logs=0
      for b in ${names[@]}; do
        [ -n "${us[$c,$b]:-}" ] && [ -n "${us[gcc-O3,$b]:-}" ] || continue
        if [ $2 = all ]; then
          for d in $COMPILERS; do [ -n "${us[$d,$b]:-}" ] || continue 2; done
        fi
        n=$((n + 1)); logs="$logs + log(${us[$c,$b]} / ${us[gcc-O3,$b]})"
      done
      [ $n = 0 ] && { printf "%12s" -; continue; }
      printf "%12s" \
        "$(awk "BEGIN { printf \"%.2fx\", exp(($logs) / $n) }") ($n)"
    done
    echo
  }
  mean "/ gcc-O3" each
  mean "  on all" all
} | tee $W/speed.txt
