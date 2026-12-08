#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# Stage 1's trial compiled by micro-ml and run under micro-machine.
# Prints Trial_test's lines; fails as it does. The tools are dune's
# (ML, MM to give others). Without micro/kernel/: the trial has its own
# Mem and Heap, their first drafts, so nothing is collected.
#   micro/trial/micro_ml_check.sh
set -e
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
ML=${ML:-$ROOT/_build/default/micro/compiler/MicroML.exe}
MM=${MM:-$ROOT/_build/default/micro/machine/MicroMachine.exe}
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
T=$ROOT/micro/trial
$ML -L $ROOT/micro/lib -o $W/trial.img $T/Mem.ml $T/Cap.ml $T/Device.ml \
  $T/Heap.ml $T/Disk.ml $T/Env.ml $T/Files.ml $T/Texts.ml $T/Viewers.ml \
  $T/Edit.ml $T/Trial_test.ml
timeout 60 $MM -m 16 $W/trial.img
