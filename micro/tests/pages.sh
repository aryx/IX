#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The help's pages (micro/ui/Help.md, micro/docs/pages/), kept true to the
# interfaces they click: a line that is only a phrase in code is run by
# u-IX's console, which must give each a value, no error; a phrase
# opening a file, Edit.open_ env "f", wants f among the files run.sh
# puts on the disk. The phrases that need a viewer or a selection
# (Edit's others, the applications' open_) are left to screen.sh.
#   micro/tests/pages.sh
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
ML=${ML:-$ROOT/_build/default/micro/compiler/MicroML.exe}
MM=${MM:-$ROOT/_build/default/micro/machine/MicroMachine.exe}
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
cd $ROOT
. micro/host.sh
boot_image $W/boot.img || exit 1
pages="micro/ui/Help.md $(ls micro/docs/pages/*.md)"
init="$(ordered micro/lib)
  $(for m in Mem Cap Disk Files Screen Input Command; do
    echo micro/kernel/$m.ml; done)
  $(ordered micro/graphics)
  $(ordered micro/ui | grep -v -e System -e Console)
  $(ordered micro/apps)
  micro/ui/Console.ml"
grep -h '^`.*`$' $pages | sed 's/^`//; s/`$//' > $W/all
status=0
disk=" $(echo $init $pages micro/ui/Tool.txt micro/tests/corpus/hello.ml) "
for f in $(sed -n 's/^Edit.open_ env "\(.*\)"$/\1/p' $W/all); do
  case "$disk" in
    *" $f "* | *" ${f%i} "*) ;;
    *) echo "FAIL  pages: $f opened, not on run.sh's disk"; status=1 ;;
  esac
done
grep -v -e '^Edit\.' -e '\.open_ env$' $W/all > $W/phrases
{ files $init micro/fonts/plan9.hex micro/ui/Tool.txt; list init $init
  echo; cat $W/phrases; } > $W/input
rm -f $W/disk
timeout 300 $MM -m 64 -d $W/disk $W/boot.img < $W/input |
  sed 's/^# //' | grep -v '^#* *$' > $W/got
paste -d '|' $W/phrases $W/got | grep -v '|- : ' > $W/bad
if [ -s $W/bad ] || [ $(wc -l < $W/got) -ne $(wc -l < $W/phrases) ]; then
  echo "FAIL  pages: a phrase without a value"; cat $W/bad; status=1
fi
[ $status = 0 ] &&
  echo "ok    pages: $(wc -l < $W/phrases | tr -d ' ') phrases run, each file opened on the disk"
exit $status
