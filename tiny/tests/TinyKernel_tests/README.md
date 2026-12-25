# tiny-kernel's sessions

`make` here (or `make -C tests/TinyKernel_tests` in tiny/) boots
tiny-kernel on tiny-machine once
for each session here, on its own copy of the system's disk, and
compares what it gave with its recording:

- a console session, `name.expected`: the keys of `name.keys` typed (or
  the mouse and the keys of `name.events` played), the console's text,
  masked of what moves with the code's size (the Makefile's MASK), is
  `name.expected`;
- a screen session, `name.cksum`: `name.events` played, the screen at
  the halt has that sum.

A session is added by adding its files. `make check-name` runs one
alone, and `RECORD=1` records it (or all of them, with `make check`)
instead of comparing. Only a few sessions have a rule of their own in
the Makefile: those with a flag (the network, a second disk) or with
several boots.

The machine's date is fixed and its seed given, so that a run is the
same each time (tiny-vcs's commits, the files' dates).

## The console's sessions

- mltests: the kernel's tests in ML, from sh.
- bigmem: a program of more memory than a partition.
- sh: a script through sh (files, a directory).
- rc: rc's lists, for, functions, backquotes, redirections, ~, status,
  and a script from a file.
- utils: walk, du, cp, mv, cmp, xd, seq, tail, test.
- ln: hard links, of a program (wc) and of a file.
- grep: grep and sort, and grep's error on a bad expression.
- ls: /dev, ls -l of the links (cat is utils), and the same counts by
  three ways.
- pipes: pipes of six stages, and of fourteen.
- intr (.events): ^C at rc's prompt stops a for whose cat it kills, and
  a while of builtins alone; rc lives on (the kernel's interrupted).
- ed: ed and sam (one program), and their links.
- emacskeys (.events): emacs's ^C, M-x and a macro.
- officekeys, officequit (.events): office's page, a text and a sheet,
  saved, and a page not saved, left by File's Quit twice.
- troff: troff's text, web page and PDF of /examples/report.ixd.
- playfiles: play given no file, a file that is not one, and none.
- prof: /examples' spin built and profiled.
- db, vcs, build: the database, the version control, and build on a
  Buildfile of its own.
- toolchain: ping made again from /src, its second disk, by cc, as and
  lk (the Makefile gives it the disk).
- put: put's files, kept by tiny-machine's end of the wire across two
  boots (put.keys, then put-2.keys; the Makefile's rule).
- ping: ping, against tiny-machine's end of the wire.
- get: get, with a packet lost and the file whole anyway (the
  Makefile's rule checks that one was lost); the last by a name,
  asked by DNS over UDP of tiny-machine, which has every name on a
  wire alone.
- getwww: get of ../www's pages, the OCaml article and others.
- disk: the root (KFS.ml) on a blank disk, three boots (disk.keys,
  disk-2.keys, disk-3.keys), with the image's repair kit alone in
  /boot/bin: files and a directory made in /usr/glenda, a link, rc
  copied to /bin and run from there, ed (of /boot/bin) written over in
  /bin then removed (so that /boot/bin's is used again), and the
  snapshots in /dump, which are read only.
- tracedebug: trace and debug (plan_tiny_debugger.md):
  - cat's calls, with its output kept apart;
  - a pipeline's processes (-f), one process's lines after another's,
    because how they interleave moves with any change of the kernel's
    speed;
  - ping stopped in write (its labels are after its texe's image), the
    backtrace, a step from the breakpoint, then on to its exit;
  - an ML program's backtrace (trace's), with its slots;
  - a loop of rc's in the background, attached to by trace (to its
    end) and by debug (stopped in its wait, then let go; it runs four
    seconds, because debug takes three to start).

  The loops' output goes in files, because on the console it would fall
  among the prompts at times that move too. The first loop begins with
  a sleep of five seconds, so that trace, which takes one or two to
  start, attaches in the middle of it, and always sees the loop's calls
  from its first stat of sleep on (the wait under way when it attached
  is not reported). Attached at a moment of the loop's, it would see a
  spawn, a wait or neither, by how far the loop had gone, which moves
  with the size of the programs on the disk.
- ps: ps reads /dev/ps, kill ends a process in the background, and date
  is given seconds (the date of now differs at each run).
- examples: /examples' hello and helloml, tried as the manual has them
  tried after make run. They are built by their Buildfile, by their
  names (not the other examples, so that adding one changes nothing
  here), run, built again (up to date), traced, and debugged (hello
  stopped in square, the assembly's function: bt, x/i, a step; helloml
  stopped in insert: an ML frame and its slots). /examples' programs
  are built with /lib alone.

## The screen's sessions

- paint: paint on the screen.
- windows: tiny-windows: three windows, ls, paint in one, a move, a
  delete, one brought to the front.
- resize: a shell's window made smaller, which keeps its last lines,
  then larger; resizeemacs: emacs in a window made smaller, its mode
  line at the new bottom; resizewww: www in a window made larger, its
  page asked for again, at the new width.
- border: a window's border as a handle: a corner dragged, then the
  window.
- nested: tiny-windows in a window of tiny-windows, with two windows in
  it.
- desktop: tiny-desktop: its panel and first shell, tetris then emacs
  from the start menu (the second one with three windows, more than 32
  descriptors for tiny-windows), a line typed in emacs, Exposé, and a
  click there that brings tetris to the front.
- expose: the same session up to Exposé, which shows the three windows
  shrunk (KGraphics' z, a window's image named by minus its pid).
- play: square, a game on TinyLibPlayground, in a window, played with
  the arrows.
- tetris: tetris in a window, six pieces moved, turned and dropped. Its
  music must be heard too (the Makefile's tetris.wav.heard): 8-bit
  samples at 8000 a second, over 100,000 bytes (12 s), with more than
  half of them not the silence's 128. The WAV's sum is not checked,
  because it would move with any change of the image (the music's notes
  fall in other places among the keys).
- orrery: orrery in a window, the time made faster twice, then paused.
- calc: calc, on TinyLibGUI, in a window: 12 * 3 = by its buttons, + 6
  by the keys, a press taken back, a button held.
- temp: temp in a window, with its two fields typed in.
- debug: debug -window ping in a window: a breakpoint, c, s, the next
  and continue buttons, to its end.
- emacs: emacs f in a window: two lines typed, a word killed and another
  typed, saved, quit, then cat f.
- emacsmx: emacs f in a window: three lines typed, a macro recorded and
  run, then M-x with Tab's completion for replace-string and goto-line.
- emacscolors: a C file of its own text, written by echo in the
  window's rc, then opened, to see its colors (not one of tiny/'s
  sources, whose edits would change the screen).
- office, officesheet, officedraw, officepaint: a page, a sheet and its
  chart, a drawing and a paint, in a window.
- with the network, on ../www's pages, the browser's: www, wwwlink,
  wwwback, wwwgo, wwwpicture, wwwwin, wwwscroll, wwwmenu, wwwhistory,
  wwwsearch (the OCaml article, a link followed and back, a section gone
  to, its pictures, in a window, scrolled, the History menu open, the
  page before chosen in it, a search's results), and wwwplay: a WAV
  file given to play, the page that says so and play's own sound
  (korobeiniki.wav.cksum).
- korobeiniki.wav: play's sounds, /examples/korobeiniki.wav played, by
  their sum.
