# Plan: a few specific features made into one general one, which then gives more

The author (2026-11-29), after the playground's change below: "The code
is simpler, more general, and actually has more features, with not so
many LOC added ... I wonder if there are other opportunities like that
in the tiny/ codebase", and then: "opportunities to generalize
something from a few adhoc specific features that when generalize give
also opportunities to more features".

The model for this plan is the change to TinyLibPlayground made the same
day (commit 72ff1c43). A game used to have two specific fields, `key`
and `frame`. They became one function, `update : event -> 'm -> 'm`, over
`type event = Key of key | Frame | Mouse of int * int * int`. A game is
now a model and three functions, as in Elm, and the mouse, which the
library had dropped, came almost for free: it is one more constructor
and about ten lines in the loop.

A candidate for this plan must do the same three things:

- it replaces several specific functions, fields, constructors or code
  paths with one general mechanism;
- the general mechanism gives new features, not only fewer lines;
- it costs no more lines, or very few, and it reads at least as well
  (the author: "general, but simple").

This plan is a sibling of [plan_tiny_twists.md](plan_tiny_twists.md).
A twist is measured against a program's twin in m-ix; a candidate here
is measured only against the program's own code. Where the two plans
meet, this one says so. The gate of plan_tiny_twists.md applies here as
well: fewer lines by `make -C tiny loc`, a test showing the new feature,
nothing else changed (`make test`, `make -C tiny check`, `make -C
tiny/TinyKernel check`), and code that reads better.

**Status: started** (2026-11-29). The playground's `update` and its
colours are done. The candidates come from three readings of tiny/ (the top-level
libraries and programs; the kernel, the machine and the system
libraries; the compilers, the office and the browser). Their sizes are
estimates made by reading the code; nothing has been built.

## Done

### The playground's `update` and the mouse (72ff1c43)

This is described above. Square shows the mouse: pressing the left
button puts the square under the mouse, and holding the button drags
it. Tetris and the orrery ignore the mouse. Their capabilities now
include `Cap.mouse`, because the loop reads the mouse for any game.

### The playground's colours (0afe8267)

TinyLibPlayground exports `white`, `black`, `red`, `green`, `blue`,
`yellow`, `orange`, `purple` and `brown`, with the names Elm uses. For
the greys there is one function instead of several names: Plan 9's
table has a row of 16 greys, and its byte 17 k is the grey (17 k,
17 k, 17 k), so `grey 0` is black, `grey 10` is #aaaaaa and `grey 15`
is white. The fat pixels' letters use the same names
(`pixel_colours`). Square, Tetris, the orrery, TinyLibGUI and
examples/game.ml now use them, and every screen stays the same.
TinyOffice/Model.ml still has its own `grey` (153) and `blue` (3, a
darker blue than the playground's), and Tetris keeps its seven piece
colours as a string, since most of them have no name.

### What was left from the playground's review

- **A constructor for a silent game.** Square, the orrery and
  examples/game.ml wrote `sound = (fun _ _ -> []); music = (fun _ ->
  None)`. They now call `game width height init view update`, as Elm's
  playground's `game`; tiny-ml has no optional arguments, so it is a
  function. Tetris, which has sounds, still writes the record.
- **One sound per key.** `run` applied all the keys of one read (up to
  16 bytes) before it compared the models, so two drops typed quickly
  gave one sound. The sounds are now played where each event is
  applied (`step` in `run`), so each key gets its own.
- **Sounds that do not depend on a coincidence.** Tetris's `sound`
  recognizes a landing by `m.board != was.board`. This turned out not
  to be a coincidence: the type `board` is defined as what changes
  when a piece lands. A counter of landings would repeat that, so
  `sound`'s comment now cites the rule instead.

## The candidates, in the order to try them

### 1. The office: a menu item is the keys it stands for

**Today.** `Model.command` has 18 constructors, and
`TinyOffice.command` (TinyOffice.ml:84, about 115 lines) dispatches
each of them again on the kind of box being edited. Many of them
repeat what a key already does: `Do_cut` and `Do_paste` are C-w and
C-y in Text.ml and Sheet.ml, `Do_style` is C-b, `Do_ink` is a digit
in Paint.ml, and Save and Page are in the C-x table of `key`.

**General mechanism.** A menu item carries a list of keys, and picking
it types them. Each kind gains the few keys it lacks (copy, a brush,
clear, plain, a tool by its digit, a name, a chart), and the office's
own actions (undo, delete a box, a new page, delete a page) become C-x
keys. This is how Emacs's and the Macintosh's menus work: every item is
a command that the keyboard can also reach.

**What falls out.** Every feature has a key, and its menu label can
show it. The menus and the keys cannot disagree any more. The host
tests and play.events can reach every feature by typing.

**Size.** About 130 lines become about 50.

**Risks.** `commit` and `finish` must still run before save, undo and a
page change, now from the C-x path. The check that refuses to quit
with unsaved changes (TinyOffice.ml:421) moves to C-x C-c.

### 2. troff: one pen for the drawings, the paints and the charts

**Today.** TinyTroff.ml draws each part twice, once as SVG and once as
PDF: `drawing_html` and `drawing_pdf`, `paint_html` and `paint_pdf`,
`chart_html` and `chart_pdf`, with two tables of colours for each
(`colours` and `pdf_colours`, `bar_colours` and `pdf_bars`). Each pair
computes the same rectangles, ovals, lines and labels.

**General mechanism.** A record of drawing functions (a rectangle, a
frame, an oval, a line, a polygon, a text) with two instances, one
writing SVG and one writing PDF. Then there is one `drawing`, one
`paint` and one `chart`, each taking a pen, and one table of colours
in RGB, which could be the playground's.

**What falls out.** A third pen gives a new output for all three parts
at once; a pen that makes playground shapes would give an on-screen
preview. The HTML and the PDF cannot drift apart.

**Size.** About 140 lines become about 90.

**Risks.** The SVG places a text at its middle or its baseline, the PDF
at the top of its box: the pen must choose one, and a few recorded
coordinates may change.

**With plan_tiny_twists.md.** Its twist 1, "troff prints what the
office draws", goes further: every part, the texts and the sheets too,
is printed from the shapes the office shows on the screen. The pen is a
smaller first step toward it, and a pen that takes shapes is that
twist's back end.

### 3. The editor: one table of bindings, and one minibuffer

**Today.** TinyEditorScreen.ml describes its commands twice. The table
`commands` (line 259) maps each M-x name to the bytes of its keys, and
the large match in `key` (line 387) maps the keys to actions.
goto-line and replace-string have no keys and are special cases in
`answered`. Separately, there are two ways of typing on the last line:
`search`, with its own function `searching`, and `reading`, used for
the other questions; `key` and `view` each test both.

**General mechanism.** One list of bindings, each a sequence of keys, a
name and an action, as Emacs's keymaps. A key looks up the keys typed
so far, and M-x looks up a name; a command with no key is an entry
whose keys are empty. Search becomes one more kind of question asked
by `reading`.

**What falls out.** describe-key and C-h b, the list of the bindings,
come almost for free, and binding a key again is one line. Search gets
C-g and the prompt's display from the other questions.

**Size.** About the same, with one field and about ten lines fewer for
the minibuffer.

**Risks.** The actions use local values of `key` (`h`, `again`,
`quitting`), which would have to become fields of the editor or an
argument. A search must still end on any other key and then run that
key.

**With plan_tiny_twists.md.** Its twist 4 makes M-x take a sam command.
A table of bindings is what that twist would put the sam commands in.

### 4. The kernel: one queue of messages

**Today.** KFiles.ml has four kinds of buffer, each with its own read
and its own case in `readable`: a pipe (a string of at most 512 bytes,
with its readers and writers), a box (the last message, used for the
mouse), a link's answers and a trace's output. Writers add to them in
four places.

**General mechanism.** One queue of messages. A read takes the first
message, and what does not fit stays at the head; the end comes when no
writer is left. A box is a queue whose writer replaces its contents
instead of adding to them.

**What falls out.** A pipe keeps the boundaries of each write, as Plan
9's pipes do. A link's or a trace's message longer than the read is no
longer cut off.

**Size.** About 20 lines fewer.

**Risks.** A reader that expects several writes to arrive together must
loop; the shell, the build system and `read_all` already do. The limit
of 512 bytes must count all the messages of a pipe.

### 5. The kernel: a device is the function that opens it

**Today.** The node type has a constructor for each device (`Tty`,
`Screen`, `Pointer`, `Speaker`, `Ps`), and `sys_open`, `contents` and
`ps_hook` each have a case for them. The boot code builds the files of
descriptors 3 and 4 a second time.

**General mechanism.** One constructor, `Dev of (unit -> file)`, as
Plan 9's table of devices: the list of /dev in TinyKernel.ml gives each
device its open function. /ps opens as a snapshot of data, which
removes `ps_hook`.

**What falls out.** A new device is one line in that list. The system
calls for the ticks, the date and the seed could then become files in
/dev, as in Plan 9, but that changes the runtime and the libraries and
should be asked for first.

**Size.** About 10 lines fewer in the kernel. Reading a file's bytes
the same way for Rom, Data and Disk (one `size` and one `read_at`,
used by read, seek and exec) would remove about 15 more, and fits well
with this one.

**Risks.** `node` and `file` become one group of recursive types; check
first that tiny-ml and mini-ml accept it.

### 6. The database: aggregates and sort keys are expressions

**Today.** TinyDatabase.ml has `Sum`, `Min` and `Max` of a column name
and `Sort` of column names, although their evaluation already wraps the
name into an expression. Delete and set are parsed as fake stages
(`Take (-1)` and a `Select` marked " set") and then taken apart again
into their own statements.

**General mechanism.** `Sum`, `Min` and `Max` of an expression, with
Count as the sum of 1, and `Sort` of expressions; delete and set become
real stages.

**What falls out.** `sum price * qty` and `sort year - born`, and
`explain` works on delete and set.

**Size.** The same or a few lines fewer.

### 7. The GUI library: the canvas is a game without frames

**Today.** TinyLibGUI's `canvas` has five fields: `first`, `sized`,
`picture`, `typed` and `moved`. This is the shape the playground's game
had. The playground's `run`, TinyLibGUI's `run` and `run_canvas`, and
the browser's loop each have their own code for waiting on the keys
and the mouse and for decoding them.

**General mechanism.** The canvas becomes `init`, `view` and `update`
over the playground's event, with one more constructor for a new size
of the window. One function returns the next event, and the four loops
share it.

**What falls out.** The editor, the office and the debugger each write
one `update`. The editor ignores the mouse today, which this would
invite to change (a click that places the cursor). A game could be
resized, and a new source of events (a timer, the network) added in
one place would reach every loop.

**Size.** About the same in the library, and a few lines fewer in each
program.

## Considered and set aside

- **Each kind of the office as a record of functions** (the Xerox
  Star's parts). TinyOffice.mli records the choice to match on the
  kind where mini-office calls a part's functions, and this would
  mostly move lines into the kinds' modules.
- **The browser: one output for the page, a table's cell and a large
  heading.** It would allow `<pre>`, `<hr>` and list bullets inside
  cells, for about 10 to 15 lines fewer, but the states of `t.broken`
  are subtle and recorded output would change.
- **The browser: a connection as a handler, several at a time.** It
  would fetch pictures in parallel for about the same size, but two
  places read the connection's state and the budget of 1 MB for the
  pictures would need care.
- **tiny-cc: one node for a call.** About 10 lines fewer, and only
  `(*f)(x)` becomes a direct call.
- **The kernel: one reference count with an action at the last
  close.** About 10 lines fewer, but about 25 matches change, and the
  trace and the pipe still need their own counts.
- **TinyWindows: one rubber band for new, resize and move.** About 10
  lines fewer, with closures stored in the mouse's state, which reads
  less plainly.
- **The debugger and the tracer sharing one trace client.** It is
  mostly the removal of duplicated code, and it needs a new shared
  module.
- **tiny-ml.** Its tree is already desugared well; what was found
  (one lookup of a record's label written three times, a shared walk
  for `free` and `need`) is the removal of duplicated code, not a
  generalization.
