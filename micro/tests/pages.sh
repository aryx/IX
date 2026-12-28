#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The help's pages (micro/system/Help.md, micro/docs/pages/) and the
# Launcher (micro/system/Launcher.txt), kept true to the modules they
# click. A page's line that is only a phrase in code, and each phrase of
# the Launcher, is run by u-IX's console, which must give each a value
# and no error: a view opens its pane there too, with no screen to show
# it. A phrase that opens a file, X.view "f", wants f among the files
# that run.sh puts on the disk (host.sh's system and SYSTEM_FILES); a
# name without a directory, "notes", is a file still to be written. Not
# run here:
# Edit's commands, which need a selection, and the Launcher's two
# phrases that fail on purpose (screen.sh's forever clicks them).
# The network is tests/net/www's pages (micro-machine -net).
#   micro/tests/pages.sh
. "$(dirname "$0")/../host.sh"
work
boot_image $W/boot.img || exit 1
pages="micro/system/Help.md $(ls micro/docs/pages/*.md)"
init=$(system Console)
grep -h '^`.*`$' $pages | sed 's/^`//; s/`$//' > $W/all
# the Launcher's rows have several phrases, | between them
tr '|' '\n' < micro/system/Launcher.txt | sed 's/^ *//; s/ *$//' |
  grep -v -e '^$' -e '^Utils\.forever ' -e '^Utils\.deep ' >> $W/all
status=0
# (Desktop.ml is on the window's disk)
disk=" $(echo $init micro/system/Desktop.ml $SYSTEM_FILES) "
for f in $(sed -n 's/^[A-Z][A-Za-z]*\.view "\([^"]*\/[^"]*\)".*/\1/p' $W/all); do
  case "$disk" in
    *" $f "*) ;;
    *) echo "FAIL  pages: $f opened, not on run.sh's disk"; status=1 ;;
  esac
done
grep -v '^Edit\.[^v]' $W/all > $W/phrases
{ system_input Console; cat $W/phrases; } > $W/input
rm -f $W/disk
timeout 300 $MM -m 64 -d $W/disk -net micro/tests/net/www $W/boot.img < $W/input |
  grep '^% .' | sed 's/^% //' > $W/got
paste -d '|' $W/phrases $W/got | grep -v '|- : ' > $W/bad
if [ -s $W/bad ] || [ $(wc -l < $W/got) -ne $(wc -l < $W/phrases) ]; then
  echo "FAIL  pages: a phrase without a value"; cat $W/bad; status=1
fi
[ $status = 0 ] &&
  echo "ok    pages: $(wc -l < $W/phrases | tr -d ' ') phrases run, each file opened on the disk"
exit $status
