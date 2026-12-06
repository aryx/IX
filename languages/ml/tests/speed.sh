#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The benchmarks' times, mini-ml's executables against the other
# compilers', on arm64, here: bench/'s programs and ocaml-light's
# (bench/ocaml-light/: its test/'s benchmarks), each built by every
# compiler that can:
#   mini-ml       by run.sh (ix's toolchain alone, HEAP64=0), with
#                 ML_FLAGS, -O3 by default (as mkfiles/config.rc)
#   ol-opt        ocaml-light's ocamlopt (_cross/ocaml-light-arm64,
#                 kernels/ocaml-light.sh arm64)
#   ol-byte       ocaml-light's ocamlc, run by its ocamlrun
#   ocaml5-opt    the ocamlfind ocamlopt in the PATH (OCaml 5's)
#   ocaml5-byte   its ocamlc
#   tiny-ml       tiny-ml, run by tiny-cpu -m 16, an emulator: its
#                 times are not the code's alone, so a second table
#                 has its instructions against mini-ml's (mini-5i -s)
#   tiny-arm64    tiny-ml's images translated to arm64 by tiny-arm64
#                 (tiny/TinyMachine/compat/), run on the host: the
#                 code's time, with the translation's cost (its arm64
#                 instructions are 1.7 times tiny-cpu's on tak, fib and
#                 quicksort)
# A program's output (stdout, exit status) is compared with its .out
# (or, without one, with the first run that exits with 0, ol-opt's
# first); then it runs N times (tiny-ml once, under its own timeout,
# TINY_TIMEOUT, 300 s by default), its best time kept. A table of
# milliseconds: x, not built (the reason in the compiler's log:
# $W/<compiler>/*.log); !, a time whose output differs (fft's last
# digits, from another libm); t, past the timeout. Then the summary:
# each compiler's geometric mean of its time over ol-opt's, on the
# programs both ran right (how many in brackets). With mini-ml and
# tiny-ml, a second table: their instructions, by mini-5i -s and
# tiny-cpu -s. All is also in $W/speed.txt.
# COMPILERS: the columns, all by default (ol-opt always).
# usage: speed.sh workdir [prog.ml|dir...]   (default: all)
#   N=10 TIMEOUT=60 COMPILERS="mini-ml ocaml5-opt" speed.sh /tmp/speed
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
T=$ROOT/languages/ml/tests
W=$(realpath -m $1); shift
N=${N:-5}; TIMEOUT=${TIMEOUT:-60}; TINY_TIMEOUT=${TINY_TIMEOUT:-300}
# (the seconds a run may take: tiny-cpu's are 250 times OCaml's)
tmo() { [ $1 = tiny-ml ] && echo $TINY_TIMEOUT || echo $TIMEOUT; }
OCL=${OCL:-$ROOT/_cross/ocaml-light-arm64}
[ -x $OCL/bin/ocamlopt ] || $ROOT/kernels/ocaml-light.sh arm64 || exit 1
progs=("$@")
# (not bench/fib.ml, smaller, ocaml-light's fib's calls: one fib)
[ ${#progs[@]} = 0 ] && progs=($(ls $T/bench/*.ml | grep -v /fib.ml) \
  $T/bench/ocaml-light/*.ml $T/bench/ocaml-light/KB $T/bench/ocaml-light/Lex)
COMPILERS=${COMPILERS:-mini-ml ol-opt ol-byte ocaml5-opt ocaml5-byte tiny-ml \
  tiny-arm64}
# (ol-opt always: the ratios are over its times)
[[ " $COMPILERS " == *" ol-opt "* ]] || COMPILERS="ol-opt $COMPILERS"
want() { [[ " $COMPILERS " == *" $1 "* ]]; }

# the sources, copied in W/src (with their .out, for run.sh); Lex's
# grammar and scanner made there by ocaml-light's ocamlyacc and
# ocamllex (their tables are its Parsing's and Lexing's)
rm -rf $W; mkdir -p $W/src $W/run
names=()
for p in "${progs[@]}"; do
  p=$(realpath $p); b=$(basename $p .ml)
  [ -e $W/src/$b ] || [ -e $W/src/$b.ml ] && { echo "two programs $b"; exit 2; }
  cp -r $p $W/src/; [ -f ${p%.ml}.out ] && cp ${p%.ml}.out $W/src/
  names+=($b)
done
if [ -d $W/src/Lex ]; then
  (cd $W/src/Lex && $OCL/bin/ocamlyacc grammar.mly && \
   $OCL/bin/ocamllex scanner.mll) > $W/lex.log 2>&1 \
    || echo "Lex: ocamlyacc or ocamllex failed ($W/lex.log)"
fi
src() { [ -d $W/src/$1 ] && echo $W/src/$1 || echo $W/src/$1.ml; }
# a program's units in their dependencies' order (OCaml's ocamldep)
units() {
  local s=$(src $1)
  [ -d $s ] || { echo $s; return; }
  (cd $s && ocamldep -sort *.ml | tr ' ' '\n' | grep '\.ml$' | sed "s|^|$s/|")
}
# its arguments (genlex: a lexer to translate)
args() { case $1 in Lex) echo $W/src/Lex/testscanner.mll;; esac; }

# the builds, a compiler a job; an executable $W/<compiler>/<prog>
build_ocaml() {   # dir cmo|cmx compiler...
  local d=$W/$1 o=$2 b u objs; shift 2
  mkdir -p $d
  for b in ${names[@]}; do
    mkdir -p $d/$b.d; objs=
    for u in $(units $b); do objs="$objs $(basename $u .ml).$o"; done
    (cd $d/$b.d && for u in $(units $b); do
       cp $u .; u=$(basename $u)
       if [ -f $(src $b)/${u}i ]; then
         cp $(src $b)/${u}i . && "$@" -c ${u}i || exit 1
       fi
       "$@" -c $u || exit 1
     done && "$@" -o ../$b $objs) > $d/$b.log 2>&1
  done
}
build_mini() {
  mkdir -p $W/mini-ml
  HEAP64=0 ML_FLAGS=${ML_FLAGS--O3} $T/run.sh 7 $W/mini-ml/w \
    $(for b in ${names[@]}; do src $b; done) \
    > $W/mini-ml/run.log 2>&1
  for b in ${names[@]}; do
    [ -x $W/mini-ml/w/$b ] && ln -s w/$b $W/mini-ml/$b
    grep -E "^FAIL $b(:| |$)" -A10 $W/mini-ml/run.log > $W/mini-ml/$b.log
  done
}
# tiny-ml's: its library, and the runtime as tiny-os links an ML
# program (tiny/Buildfile's): mlsys.c's main gives it the memory by
# the arguments' place, the value stack after the program (end.s, last)
# with its limit, the machine stack at the top with its own, and the
# heap's two halves between. tiny-cpu -m 16: 16 MB, as tiny-lk -a 16
# gives a program under tiny-kernel (1 MB, its default, is too little
# for sieve's stack and bdd's tables).
TINY_MB=${TINY_MB:-16}
build_tiny() {
  local d=$W/tiny-ml b R=$ROOT/tiny/runtime
  local TC=$ROOT/_build/default/tiny/TinyC/TinyC.exe
  TML=$ROOT/_build/default/tiny/TinyML/TinyML.exe
  . $ROOT/tiny/tests/link.sh
  mkdir -p $d
  $TC -o $d/libc.o $R/c/libc.c && $TC -o $d/mlsys.o $R/ml/mlsys.c || return
  ml_lib $d/lib || return
  for b in ${names[@]}; do
    ($TML -L $d/lib -o $d/$b.o $(units $b) && link_tm $d/$b $R/c/start.s \
       $R/c/udivmod.s $d/libc.o $R/c/sys.s $d/$b.o $d/mlsys.o $LIB_O \
       $R/ml/end.s) > $d/$b.log 2>&1 || rm -f $d/$b
  done
  want tiny-arm64 || return
  mkdir -p $W/tiny-arm64
  for b in ${names[@]}; do
    [ -f $d/$b ] || continue
    ($A64 -m $TINY_MB $d/$b $W/tiny-arm64/$b.s && gcc -nostdlib -static \
       -o $W/tiny-arm64/$b $W/tiny-arm64/$b.s) > $W/tiny-arm64/$b.log 2>&1
  done
}
A64=$ROOT/_build/default/tiny/TinyMachine/compat/TinyMachineArm64.exe
echo "building ${#names[@]} programs with: $COMPILERS"
want mini-ml && build_mini &
build_ocaml ol-opt cmx $OCL/bin/ocamlopt &
want ol-byte && build_ocaml ol-byte cmo $OCL/bin/ocamlc &
want ocaml5-opt && build_ocaml ocaml5-opt cmx ocamlfind ocamlopt -w -a &
want ocaml5-byte && build_ocaml ocaml5-byte cmo ocamlfind ocamlc -w -a &
{ want tiny-ml || want tiny-arm64; } && build_tiny &
wait

# the runs, one at a time
CPU=$ROOT/_build/default/tiny/TinyCPU.exe
exe() {
  [ $1 = tiny-ml ] && echo "$CPU -m $TINY_MB -s $W/$1/$2" || echo $W/$1/$2
}
# a run's microseconds, or t
run_us() {   # compiler prog
  local t0 t1
  t0=$(date +%s%N)
  (cd $W/run && timeout $(tmo $1) $(exe $1 $2) $(args $2) \
     < /dev/null > /dev/null 2> $W/$1/$2.err) \
    || [ $? != 124 ] || { echo t; return; }
  t1=$(date +%s%N)
  echo $(( (t1 - t0) / 1000 ))
}
fmt() {
  awk -v u=$1 'BEGIN { ms = u / 1000
    if (ms >= 100) printf "%d", ms + 0.5; else printf "%.1f", ms }'
}
declare -A cell us
for b in ${names[@]}; do
  # the reference: the recorded output (prog.out, as run.sh's), or the
  # first run that ends with exit 0 (ocaml-light's ocamlopt's can
  # crash: bugs/ocaml_light.md's item 10)
  ref=; [ -f $W/src/$b.out ] && ref=$(cat $W/src/$b.out)
  for c in ol-opt $(echo $COMPILERS | tr ' ' '\n' | grep -vx ol-opt); do
    if [ ! -f $W/$c/$b ]; then cell[$c,$b]=x; continue; fi
    # (its stdout: marshalling's seconds are on stderr); the first of
    # the N timed runs (tiny-ml's only one)
    t0=$(date +%s%N)
    got=$(cd $W/run && timeout $(tmo $c) $(exe $c $b) $(args $b) \
            < /dev/null 2> $W/$c/$b.err; echo "exit $?")
    t1=$(date +%s%N)
    [[ "$got" == *"exit 124" ]] && { cell[$c,$b]=t; continue; }
    [ -z "$ref" ] && [[ "$got" == *"exit 0" ]] && ref=$got
    [ "$got" = "$ref" ] && mark= || mark='!'
    best=$(( (t1 - t0) / 1000 ))
    for i in $(seq 2 $([ $c = tiny-ml ] && echo 1 || echo $N)); do
      t=$(run_us $c $b)
      [ $t = t ] && { best=t; break; }
      [ -z "$best" ] || [ $t -lt $best ] && best=$t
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
  printf "%-12s" "ms"; for c in $COMPILERS; do printf "%13s" $c; done; echo
  for b in ${names[@]}; do
    printf "%-12s" $b
    for c in $COMPILERS; do printf "%13s" ${cell[$c,$b]}; done; echo
  done
  printf "%-12s" "/ ol-opt"
  for c in $COMPILERS; do
    n=0; logs=0
    for b in ${names[@]}; do
      [ -n "${us[$c,$b]:-}" ] && [ -n "${us[ol-opt,$b]:-}" ] || continue
      n=$((n + 1)); logs="$logs + log(${us[$c,$b]} / ${us[ol-opt,$b]})"
    done
    [ $n = 0 ] && { printf "%13s" -; continue; }
    printf "%13s" "$(awk "BEGIN { printf \"%.2fx\", exp(($logs) / $n) }") ($n)"
  done
  echo

  # tiny-ml's instructions (tiny-cpu -s, of its last timed run) against
  # mini-ml's (mini-5i -s, on arm64), on the programs tiny-ml ran right
  want tiny-ml && want mini-ml || exit 0
  echo
  printf "%-12s%12s%12s%12s\n" "millions" mini-ml tiny-ml "tiny / mini"
  for b in ${names[@]}; do
    [ -n "${us[tiny-ml,$b]:-}" ] && [ -n "${us[mini-ml,$b]:-}" ] || continue
    t=$(sed -n 's/^tiny-cpu: \([0-9]*\) instructions$/\1/p' $W/tiny-ml/$b.err)
    m=$(cd $W/run && $ROOT/_build/default/machine/Main.exe -s \
          $W/mini-ml/$b $(args $b) 2>&1 > /dev/null < /dev/null \
          | sed -n 's/^mini-5i: \([0-9]*\).*/\1/p')
    [ -n "$t" ] && [ -n "$m" ] || continue
    awk -v b=$b -v m=$m -v t=$t 'BEGIN {
      printf "%-12s%12.1f%12.1f%12.2f\n", b, m / 1e6, t / 1e6, t / m }'
  done
} | tee $W/speed.txt
