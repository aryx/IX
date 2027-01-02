#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# u-IX's own rules (micro/kernel/analyze.dl) by mini-analyze -bugs: the
# system the boot loads (the library, the kernel's modules, the
# graphics, the interface, the applications) breaks none, and its other
# reports are analyze/system.out; with analyze/Evil.ml, which breaks
# each but rule 5, the reports must be analyze/evil.out; with analyze/driver/Disk.ml in place of the
# kernel's, which breaks rule 5, analyze/driver.out.
#   micro/tests/analyze.sh
. "$(dirname "$0")/../host.sh"
work
A=${A:-$ROOT/_build/default/analyzers/Main.exe}
# (from micro/, the paths the recorded reports have; Heap is the boot
# image's, as host.sh's kernel says)
cd micro
files=$(for d in kernel kernel/net graphics ui debugger editor browser apps tools games demos examples; do
    ordered $d; done |
  grep -v /Heap.ml)
run() {
  $A -bugs -L lib -own lib -own kernel -own kernel/net -own graphics -own ui -own debugger -own editor \
    -own browser -own apps -own tools -own games -own demos -own examples "$@" 2>&1
}
run $files > $W/system
if ! diff tests/analyze/system.out $W/system > $W/diff; then
  echo "FAIL  the system breaks u-IX's rules"; cat $W/diff; exit 1
fi
run $files tests/analyze/Evil.ml > $W/evil
if ! diff tests/analyze/evil.out $W/evil > $W/diff; then
  echo "FAIL  Evil's reports"; cat $W/diff; exit 1
fi
# Rule 5 is about the drivers: analyze/driver/Disk.ml, in
# kernel/devices/'s place, breaks it.
driver=tests/analyze/driver
run -own $driver \
  $(echo "$files" | sed "s|^kernel/devices/Disk.ml\$|$driver/Disk.ml|") \
  > $W/driver
if ! diff tests/analyze/driver.out $W/driver > $W/diff; then
  echo "FAIL  the driver's reports"; cat $W/diff; exit 1
fi
echo "ok    u-IX's rules: none broken by the system, each by Evil or the driver"
