#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# What u-IX's boot, and speed.sh's session after it, would run on a
# machine with registers: registers.py's estimate, the numbers of
# plan_classic_machine.md ("Closer to a real machine"). Not a test: it
# prints, in about a minute.
# It reads a build: micro-ml and micro-machine.
#   micro/tests/registers.sh

. "$(dirname "$0")/../host.sh"
work
LAUNCHER=micro/tests/screen/Launcher.txt
boot_image $W/boot.img || exit 1
system_input Desktop > $W/input
: > $W/none
run() { # name events
  $MM -m 64 -d $W/$1.disk -events $2 -profile -addresses $W/$1 \
    $W/boot.img < $W/input > /dev/null 2> $W/$1.err
}
run boot $W/none & run all micro/tests/speed/events & wait
python3 micro/tests/registers.py $W/boot > $W/boot.txt &
python3 micro/tests/registers.py $W/all $W/boot > $W/session.txt & wait
echo "the boot:"; cat $W/boot.txt
echo "the session:"; cat $W/session.txt
