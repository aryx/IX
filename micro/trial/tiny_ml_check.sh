#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# Stage 1's trial compiled by tiny-ml instead of OCaml: the files whole,
# linked with tiny-ml's runtime (as tiny/tests/TinyML_test.sh does) and
# run under tiny-cpu, a 32-bit machine whose ints have 31 bits. Prints
# Trial_test's lines. micro-ml's own modules too, u-ML as well, are
# compiled (not run). The tools are ix's bin/ (dune build first).
#   micro/trial/tiny_ml_check.sh
set -e
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
TML="$ROOT/bin/tiny-ml -O3"
TC="$ROOT/bin/tiny-cc -O3"
TA=$ROOT/bin/tiny-as
TL=$ROOT/bin/tiny-lk
. $ROOT/tiny/tests/link.sh
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
cat > $W/main.c <<EOC
#include "$ROOT/tiny/runtime/ml/ml.c"
static value vstack[65536];
static value space0[65536];
static value space1[65536];
void main(void) {
  ml_vlimit = vstack + 65536 - 1024;
  ml_run(vstack, space0, space1, 65536, 4096); flush(); exit(0);
}
EOC
$TC -o $W/main.o $W/main.c
printf 'exit:\n\tldw\tr1, 0(sp)\n\tsys\t0\n' > $W/exit.s
ml_lib $W/lib
T=$ROOT/micro/trial
$TML -L $W/lib -o $W/trial.o $T/Mem.ml $T/Cap.ml $T/Device.ml $T/Heap.ml \
  $T/Disk.ml $T/Env.ml $T/Files.ml $T/Texts.ml $T/Viewers.ml $T/Edit.ml \
  $T/Trial_test.ml
# The compiler without its drivers: MicroML is the host's, and Self
# reads the console by read_line, which TinyLibCore does not have.
C=$ROOT/micro/compiler
$TML -L $W/lib -o $W/compiler.o $ROOT/micro/machine/Opcode.ml $C/Lexer.ml \
  $C/Tree.ml $C/Parser.ml $C/Types.ml $C/Compile.ml
link_tm $W/trial $ROOT/tiny/runtime/c/start.s $ROOT/tiny/runtime/c/udivmod.s \
  $W/exit.s $W/trial.o $W/main.o $LIB_O
timeout 120 $ROOT/bin/tiny-cpu -m 2 $W/trial
