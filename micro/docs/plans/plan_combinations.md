# Features made of what u-IX already has

The author (2026-12-30), after the IDE: "any other addition to u-IX
like this recent IDE and powerful feature that is cheap and combine
well and reuse well the existing other features in u-IX?", then "I
was not referring just to the IDE, but more generally new features or
new apps or demos or whatever that was cool things that would require
few LOC because they could leverage what u-IX already provide", and
"let's write a plan document for those ideas and many more you can
maybe come up with, organized like you did where you group them in
what can be combined (e.g., doc + office + browser)".

**Status: under way (2026-12-31).** Eight are done (below), Watch (1),
Trace (2) and the doctests (5) among them. The numbers of lines are guesses.

## The idea

u-IX's parts are few, and each is general, so a feature is often a
few lines of glue between parts that already work:

- one address space, where the toplevel compiles and runs any phrase,
  knows every loaded module's types, and prints any value;
- panes, which show any text, and the Log, where a phrase's answer
  goes and where any phrase or place can be clicked again;
- documents (Markdown), whose text has styles and live elements, each
  kept as the phrase that made it;
- the office (Word, Sheet, Chart, Paint, Slides), the browser (Http,
  Html, Web) and the network (Tcp, Udp, Dns, Net);
- the snapshots (Vcs), the timer and its traps, the threads, the
  profiler (Profile) and the heap's view (Usage, Memory);
- a deterministic machine, whose run is the same at each time given
  the same input (the screen tests rely on it).

A feature that fits here needs none of its own infrastructure: no
window, no file format, no protocol, no parser. Where it goes decides
whether `make loc` counts it: `tools/` and `apps/` count, `demos/` and
`examples/` do not.

## Done

| feature | what it combines | where |
|---|---|---|
| the IDE: names coloured by role, Type, Definition | the compiler's parser and type checker, the toplevel's types, panes | `editor/Ide.ml`, 88f04f8df |
| places, `file:line`, opened by a click | the compiler's errors, panes, the Log | `system/Desktop.ml`, a044a3e97 |
| Value, a global's value now | the toplevel's printer, the IDE's names | `system/Desktop.ml`, a044a3e97 |
| a sampling profiler, and its heat in the IDE | the timer's traps, the loader's names, the IDE's colours, places | `debugger/Profile.ml`, 807e4d420 |
| a notebook | the toplevel, documents and their elements, the help's convention | `demos/Notebook.ml`, e4ff5459e |
| Watch, a phrase's value live, and its curve | the toplevel, the ticks, panes or a page's elements | `debugger/Watch.ml`, a007b77d5 |
| Trace, a function's calls and results | the machine's breakpoints, the toplevel's types and printer, the Log | `debugger/Trace.ml` |

The IDE's own next steps (show the error, uses, search, diff and
blame, tests in the background, the type of a local, completion) are
the `todo:` of `editor/Ide.ml`'s header, not repeated here.

## The toplevel and the single address space

1. **Watch a phrase** (done, `debugger/Watch.ml`, 90 lines with its
   comments; Bret Victor's live values). `Watch.view
   "Usage.used ()"` opens a pane that evaluates the phrase at each
   tick and shows its value, or, when it is an int, its curve over
   time (Chart). Any expression is a gauge: the heap, a game's score,
   a counter of the module being written. The toplevel, the ticks,
   Chart.
2. **Trace a function** (done, `debugger/Trace.ml`, 110 lines with its
   comments, and 25 in the machine and the kernel). `Trace.on "Calc.press"` prints each call's arguments and
   result in the Log, with their types; `Trace.off` stops. Lisp's and
   Smalltalk's trace. The slot is not enough: a call of a known
   toplevel function is a Call to its code (Expr.ml, Emit.Gslot's
   known), not a read of its slot, so a wrapper put in the slot would
   see only the calls through closures. What would work: a breakpoint
   of the machine, an address (io) at which it traps, as the timer
   does. A function's entry is a point where the collector may run,
   since its caller has just called, so the trap's handler may
   allocate there, unlike the timer's: it prints the arguments, which
   are on the stack, by their types (the toplevel's), and puts a
   second breakpoint at the return address for the result. Next: the
   same breakpoint gives a debugger its stop, if the stopped code waits
   as a thread does, and the IDE a click to trace the function under
   the mouse (Ide's notes give its name).
3. **Browse values** (15 lines). Value prints a record inside a record
   as `{ ... }`; it would print a phrase instead,
   `(Panes.current ()).toolbar`, which a click shows one level deeper:
   an inspector made of the Log.
4. **A module browser** (40 lines, `tools/Browser.ml`). Smalltalk's
   System Browser: a pane lists the modules loaded; a click lists a
   module's values with their types (Command.names); a click on one
   opens its definition (Ide.definition, places). The toplevel's
   names, panes, places.
5. **Doctests** (done, 25 lines, in `demos/Notebook.ml`). A notebook's cells
   keep the answers of a run; `Notebook.check ()` runs them again and
   says each answer that changed, as a place. Each help page then is a
   test that runs inside u-IX, as pages.sh runs them from the host.
6. **A patch to a running program** (a page, no code?). A game keeps
   its state in its element, so a module loaded again (Edit.load) with
   a changed function should change the game as it runs. To check,
   then to show in a page: change Snake's speed while it moves.

## The documents, the office and the browser

7. **A web table to a chart** (40 lines). `Web.table "OCaml" 2`: the
   second table of a page, through Html's parse, written as a sheet's
   file, which a Chart reads already. Wikipedia's data as a chart in
   three phrases, in a notebook.
8. **Slides that run code** (free?). A deck is a Markdown document, so
   Notebook.run () may already put answers and live elements on a
   slide. To try, then a sample deck.
9. **A page saved to read offline** (20 lines). `Web.save "OCaml"`:
   the page as it is shown, its styles and links, written as a
   document (Markdown.write), opened later without the network.
10. **u-IX's own make loc in u-IX** (30 lines, a notebook page). The
    files of the disk (Files.list), their lines (Utils.wc), grouped by
    directory in a Sheet, and its Chart: the book's table of files,
    computed by the system it describes.
11. **A screenshot in a document** (15 lines). `Paint.grab ()`: the
    screen's bitmap as a Paint element, put in a document by
    Edit.insert, kept as its phrase.

## The network

12. **A remote toplevel** (40 lines, `tools/Remote.ml`). `Remote.run
    "10.0.0.2" "Files.list"`: the phrase sent over TCP to another
    u-IX, which runs it (Command.answer) and sends the answer back to
    the Log. With places and Value, one machine inspects or mends
    another.
13. **A shared pane** (60 lines, `demos/`). Two machines edit the same
    text: each Texts.insert and delete is sent to the other over TCP.
    A small collaborative editor, naive when both edit at once.
14. **u-IX's pages served to the host's browser** (60 lines). A small
    HTTP server on the network's TCP, which turns a document into HTML
    (Markdown read, Html's tags written): the help and the notebooks
    read in Firefox on the host.
15. **Gauges of the network** (5 lines, with 1). A count of the
    packets sent and received, which Net would keep, then `Watch.view`
    of it; a DNS name's ping time.

## The snapshots, the machine and the kernel

16. **A file's time-lapse** (30 lines). A module's snapshots (Vcs.get)
    played one after the other in a pane, the lines that changed
    coloured, as the IDE's blame would.
17. **A snapshot before each load** (10 lines). Edit.load commits the
    module first (Vcs.commit), so that a mistake loaded is one restore
    away (Vcs.restore, then Edit.load again): time travel of the code.
18. **A macro of the input** (40 lines). The keys and the clicks
    recorded from the Input device, then played again in the same
    order: the machine is deterministic, so the replay is exact, as
    the screen tests show. A demo recorded once and shown many times.
19. **The heap as a curve** (free, with 1). `Watch.view "Usage.used
    ()"` beside a game: Memory's picture, over time.
20. **Profile a thread** (20 lines). The samples of Profile kept by
    thread (Mem.running ()), so that the report says which thread's
    function took the time: the web's fetch, a game, the desktop.

## The graphics, the games and the music

21. **Live coding of music** (20 lines). Music plays a score that is a
    text; it would read the text again at each bar, so that editing the
    score changes the tune as it plays.
22. **Sprites from Paint** (30 lines). A game's pictures drawn in Paint
    and saved, then read by the game as its sprites, so that the
    office edits a game's art.
23. **A level as a sheet** (30 lines). Platformer's or Wolfenstein's
    map read from a Sheet, each cell a tile, so that a level is edited
    in the office and loaded again.
24. **Sounds in the games** (10 lines each). A score of Music's played
    at a game's events (a point, the end).

## The shell

25. **A command's output as places** (15 lines). The shell's `grep -n`
    prints `file:line:` lines, so each is clickable already in a pane;
    a `view` at the end of a pipe (`ls | grep ml | view`) would open
    the output in a pane of its own.
26. **Completion** (30 lines). The Tab key in the shell completes a
    module's or a value's name from Command.names, with its type
    shown in the Log.

## Order

The first ones give the most for their lines and show the idea best:
2 (Trace), 1 (Watch), 5 (Doctests), 4 (the module browser), then 12
(the remote toplevel). Those of the office and the games are demos,
for `demos/`, which `make loc` does not count.
