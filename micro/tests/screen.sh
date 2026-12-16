#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The screen (stage 6), by scenarios: screen/x/ has the modules to load
# (modules), beside the library, the kernel's drivers and the graphics,
# the other files the disk wants (files, if any), the keys and the
# clicks (events, as micro-machine -events reads them), what the
# console must say (out) and the last screen's checksum (md5). The boot
# writes them all to an empty disk, with the font, and loads them; the
# last module draws, given the events. RECORD=1 records md5, and
# screen.png then shows the screen; KEEP=dir keeps it in dir/x.ppm.
# The network's pages are tests/net/www's (micro-machine -net): web
# opens one, follows its link in its viewer, goes back (Web.back), then
# opens a second viewer of the page (Web.copy).
#   micro/tests/screen.sh [scenario...]
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
ML=${ML:-$ROOT/_build/default/micro/compiler/unix/MicroML.exe}
MM=${MM:-$ROOT/_build/default/micro/machine/unix/MicroMachine.exe}
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
cd $ROOT
. micro/host.sh
boot_image $W/boot.img || exit 1
base="$(ordered micro/lib)
  $(for m in Mem Thread Cap Disk Files Screen Input Command; do
    echo micro/kernel/$m.ml; done)
  $(ordered micro/net)
  $(ordered micro/graphics)"
status=0
for x in ${*:-hello system apps doc web}; do
  T=micro/tests/screen/$x
  init="$base $(cat $T/modules)"
  extra=$(cat $T/files 2> /dev/null)
  { files $init micro/fonts/plan9.hex $extra; list init $init; echo; } \
    > $W/input
  rm -f $W/disk $W/s.ppm
  timeout 300 $MM -m 64 -d $W/disk -net micro/tests/net/www \
    -events $T/events -screen $W/s.ppm \
    $W/boot.img < $W/input > $W/got 2>&1
  [ -n "$KEEP" ] && cp $W/s.ppm $KEEP/$x.ppm
  sum=$(md5sum < $W/s.ppm | cut -c1-32)
  if ! diff $T/out $W/got > $W/diff; then
    echo "FAIL  $x: the console"; head -20 $W/diff; status=1
  elif [ -n "$RECORD" ]; then
    echo $sum > $T/md5
    pnmtopng $W/s.ppm > $T/screen.png
    echo "recorded $T/md5, $T/screen.png"
  elif [ "$sum" != "$(cat $T/md5)" ]; then
    echo "FAIL  $x: the screen is not the recorded one"; status=1
  else
    echo "ok    $x: the console and the screen, after its events"
  fi
done
exit $status
