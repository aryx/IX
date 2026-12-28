#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# u-IX on the console (make run) or in a window (make run-window): the
# boot image, which make built in micro/_make, writes the system's
# files to the disk, then loads them. On the console, Console
# last, whose loop reads commands from the terminal, until its end
# (Ctrl-D); with -window, Desktop last, whose loop shows the Launcher and
# the Log panes and takes the keys and the mouse from the window,
# until it is closed.
# The disk is kept, _make/disk: the files written in a session are
# there in the next one, and the system's files are written again over
# their old copies (rm _make/disk for an empty disk). It reads a build,
# the boot image, micro-machine and tiny-machine-window: make run and
# make run-window make it. The network goes out to the Internet
# (-net-out): Web.wp "OCaml" fetches the page and shows it.
#   micro/run.sh [-window]
set -e
. "$(dirname "$0")/host.sh"
O=$ROOT/micro/_make
# The modules the boot loads, in order: the library, the kernel's
# drivers, the graphics, the interface, the applications, the office,
# the games, the demos and the examples; Desktop or Console last, since
# its loop does not return.
if [ "$1" = -window ]; then last=Desktop; else last=Console; fi
system_input $last > $O/input
# (on the console, the terminal's lines after the files)
if [ "$1" = -window ]; then
  $MM -m 64 -d $O/disk -net-out -window $O/boot.img < $O/input
else
  cat $O/input - | $MM -m 64 -d $O/disk -net-out $O/boot.img
fi
