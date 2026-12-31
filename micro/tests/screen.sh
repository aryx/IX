#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The screen (stage 6), by scenarios: screen/x/ has the keys and the
# clicks (events, as micro-machine -events reads them), what the
# console must say (out) and the last screen's checksum (md5), and the
# speaker's samples' (audio.md5, micro-machine -audio) if any.
# Most run on the whole system, as run.sh's window has it: it is booted
# once to its desktop, 30 s, and saved (micro-machine -save), and each
# scenario resumes it with a copy of its disk, a few seconds each. files
# lists the files that a scenario wants on that disk and the system has
# not. A scenario with a list of modules has a boot of its own instead:
# the library, the kernel's drivers and the graphics, then these
# modules, and its files. These are the programs without the desktop
# (hello, shapes, views), web, which has no Launcher, sheet, which
# starts without the system's budget, and search and forever, whose
# answers depend on all the files of the disk. RECORD=1 records md5, and
# screen.png then shows the screen; KEEP=dir keeps it in dir/x.ppm.
# -boot dir makes the saved system in dir, and STATE=dir takes it from
# there: tests/lite.sh boots it once for its jobs.
# The Launcher that the scenarios click in is screen/Launcher.txt, not
# the system's, so that a change of the system's moves no click and no
# recorded screen; pages.sh checks the system's. A new phrase to click
# goes at the end of screen/Launcher.txt, and the screens are recorded.
# The network's pages are tests/net/www's (micro-machine -net): web
# opens one, follows its link in its pane, goes back (Web.back), then
# opens a second pane of the page (Web.copy). forever clicks the
# Launcher's Utils.forever () and Utils.deep 0, which the machine's traps
# end (Trap), and a phrase after each, to see that u-IX still answers.
# flat is wolfenstein's walk, its walls without their pictures. guards
# waits to be shot by two guards, starts again, and shoots one.
# cave plays the text adventure to its good end, by words typed and
# phrases clicked; demos has Life and Mandelbrot at work, each in a pane.
# edit types in a new file, then selects by the left button held, types
# over a selection, and cuts, pastes, undoes, copies and runs by the
# right button's menu; Edit.save, after the paste and at the end, says
# how long the file is. It ends with the menu held over a selection,
# the book's figure of it.
# examples has the four of examples/ in panes, a word typed to Echo and
# Counter's button clicked three times.
# colors opens a short OCaml file with each of Syntax's kinds, the book's
# figure of the colours.
# ide opens examples/Counter.ml and lets the IDE analyse it (Ide): its
# names coloured by their roles; then the right button's Type on a
# global, a parameter and a type, and its Definition on a name of the
# module, of another (Graphics.inside, in a new pane), and on a type of
# that module, shown in the same pane, scrolled up; then a place,
# Counter.ml:25, typed in the Launcher and clicked, and the Value of
# UI.look there, a record.
# profile clicks Profile.start (), Mandelbrot.view, Profile.stop () (it
# sampled) and the hottest function's name, then opens the demo's module
# at a place, Mandelbrot.ml:54: escape, where most of the time went, is
# Hot. (No count nor share is printed: they change with the code's size.)
# notebook opens docs/pages/Notebook.md and clicks Notebook.run () in it
# twice: each cell's answer under it, the second run's replacing the
# first's, and a calculator, alive, under Calc.element (); then the cell
# 1 + 2 made 1 + 20, and Notebook.check () says it with its place.
# watch opens two gauges (Watch.view): the clock's milliseconds modulo
# 4,000, a saw for 20 seconds, and a bool, which is only written. (Not
# the heap's use, which changes with the code's size.)
# trace opens examples/Fact.ml, traces fact by the right button's
# Trace, then Fact.fact 3, its calls inside each other; Trace again,
# and Fact.fact 3 is only its value; then Calc.apply (Trace.on) as the
# calculator's keys 7 + 5 = are pressed.
# search opens examples/Counter.ml, then by the right button's menu:
# Grep on button, its lines on the disk in the Log as places; Look on
# count, its next place selected; Look again on that selection.
# toolbar types two commands at the end of Fact.ml's toolbar, which
# grows to two lines, runs both from there (a trace, then Fact.fact 3),
# and deletes the second: the toolbar is one line again.
# uses lists by the right button's Uses the lines where Counter.ml's
# button is used, then those of draw's parameter count, in the Log as
# places; the middle button on the last one puts the caret there.
# errors types an unbound name at the end of Fact.ml's function: its
# line red and underlined, the error in the pane's toolbar; deleted,
# both go; then an expression cut by the text's end, its error said.
# dark switches the desktop to the dark look by the command Panes.dark,
# over the same module and Help.md, the book's figure of it.
# shapes and views are two programs without the desktop, figures of the
# book: each shape of Graphics, and one text in two views.
# memory is not in the list, and is no test: its picture, of the heap
# under a game, changes with each change of the system. It is recorded by
# hand for the book (RECORD=1 micro/tests/screen.sh memory).
# stop clicks Utils.forever () with no limit (Trap.slice := 0), then
# types ^C, twice: the second, too late, does nothing.
#   micro/tests/screen.sh [scenario...]
#   micro/tests/screen.sh -boot dir
. "$(dirname "$0")/../host.sh"
work
LAUNCHER=micro/tests/screen/Launcher.txt
S=micro/tests/screen

# the whole system booted to its desktop and saved in the directory $1
# (state, disk); a boot says nothing, or the module that raised
boot_system() {
  boot_image $1/boot.img || return 1
  boot_input "$(system Desktop)" $SYSTEM_FILES \
    $(for f in $S/*/files; do
        [ -f $(dirname $f)/modules ] || cat $f; done | sort -u) > $1/input
  : > $1/none
  rm -f $1/disk
  timeout 300 $MM -m 64 -d $1/disk -events $1/none -save $1/state \
    $1/boot.img < $1/input > $1/said 2>&1 && [ ! -s $1/said ] ||
    { echo "FAIL  the system's boot"; head -20 $1/said; return 1; }
}
if [ "$1" = -boot ]; then
  mkdir -p $2 && boot_system $2 && echo "ok    the system booted, saved in $2"
  exit
fi

boot_image $W/boot.img || exit 1
status=0
for x in ${*:-hello shapes views colors ide profile notebook watch trace errors uses search toolbar dark system apps doc edit web time paint sheet chart music slides breakout platformer wolfenstein flat guards cave demos examples release word raise forever stop}; do
  T=$S/$x
  rm -f $W/disk $W/s.ppm $W/a.wav
  if [ -f $T/modules ]; then
    boot_input "$(base) $(cat $T/modules)" micro/fonts/plan9.hex \
      $(cat $T/files 2> /dev/null) > $W/input
    from="-m 64 $W/boot.img"
  else
    if [ -z "$STATE" ]; then
      STATE=$W/system; mkdir $STATE; boot_system $STATE || exit 1
    fi
    cp $STATE/disk $W/disk
    : > $W/input
    from="-resume $STATE/state"
  fi
  timeout 300 $MM -d $W/disk -net micro/tests/net/www \
    -events $T/events -screen $W/s.ppm \
    $([ -f $T/audio.md5 ] && echo -audio $W/a.wav) \
    $from < $W/input > $W/got 2>&1
  [ -n "$KEEP" ] && cp $W/s.ppm $KEEP/$x.ppm
  [ -n "$KEEP" ] && [ -f $W/a.wav ] && cp $W/a.wav $KEEP/$x.wav
  sum=$(md5sum < $W/s.ppm | cut -c1-32)
  heard=$([ -f $T/audio.md5 ] && md5sum < $W/a.wav | cut -c1-32)
  if ! diff $T/out $W/got > $W/diff; then
    echo "FAIL  $x: the console"; head -20 $W/diff; status=1
  elif [ -n "$RECORD" ]; then
    echo $sum > $T/md5
    [ -f $T/audio.md5 ] && echo $heard > $T/audio.md5
    pnmtopng $W/s.ppm > $T/screen.png
    echo "recorded $T/md5, $T/screen.png"
  elif [ "$sum" != "$(cat $T/md5)" ]; then
    echo "FAIL  $x: the screen is not the recorded one"; status=1
  elif [ -f $T/audio.md5 ] && [ "$heard" != "$(cat $T/audio.md5)" ]; then
    echo "FAIL  $x: the speaker's samples are not the recorded ones"; status=1
  else
    echo "ok    $x: the console and the screen, after its events"
  fi
done
exit $status
