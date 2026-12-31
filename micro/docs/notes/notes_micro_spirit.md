# The micro spirit, and where micro/ departs from it

t-IX has a spirit of its own (`../../../tiny/docs/notes/notes_tiny_spirit.md`):
a tiny program keeps a program's idea and drops its compatibility, but
it is still a program, with its own process, files and format. u-IX
goes one step further, and its spirit is a different one. On
2026-12-24 the author put it this way: "for micro it's more about
removing entire layers". This note says what that means as a test, so
that a new part of u-IX can be judged with it. It also judges, with
that test, the parts u-IX already has. It is a note and not a plan:
nothing here asks for a change.

`../layers.md` keeps the account of each layer removed: what it costs
t-IX in lines, and what u-IX does instead. This note does not repeat
those numbers. It is about how to decide.

## 1. The test

Four questions, asked of each part:

1. **Does it remove a layer, or only shrink a program?** A layer is
   something that every program of t-IX pays for: processes, a second
   language, a linker, a shell's language, a window system. Taking one
   away makes many programs smaller at once. Writing a shorter version
   of one program only saves its own lines, and that is t-IX's work,
   not u-IX's.
2. **Does it live inside the one system?** In u-IX, a new thing should
   be a function called at the toplevel, a pane, or an element in a
   page. It should not be a program with its own main loop, its own
   commands or its own way to draw.
3. **Does it reuse the shared machinery?** That machinery is the
   document model (`ui/Markdown`), the toplevel and its phrases, Graphics'
   few shapes, the panes, and the capabilities. A part that needs a
   second copy of one of them has found a layer it should have shared.
4. **Is its data a u-ML value, or a text that u-IX defines?** A file
   format taken from outside is a layer of compatibility. Data that is
   a value needs no format at all. Data kept in a file should be a text
   that a pane can show and a person can edit.

A "no" is not always a fault. It is a cost to name, with what it buys,
as the tiny note says of its own test.

## 2. The applications, judged

The four applications added in December 2026 were each shaped by the
test:

| part | how the test shaped it |
|---|---|
| `office/Sheet` | An element, so a page holds a sheet as the phrase that makes it (question 2). Its cells are a file of text, one line a cell, that any pane shows (question 4). |
| `apps/Music` | A tune is a text that u-IX defines (`e5 - b4 c5`), not a WAV, MOD or MIDI file (question 4). The speaker is a device behind a capability, `Cap.audio`, as the screen and the disk are (question 3). It plays one stream, so the mixer of voices in t-IX's kernel is a layer u-IX does not have. |
| `office/Paint` | A picture is a list of shapes drawn with Graphics' Polygon, Line and Text, which the rest of the system already used (question 3). There is no bitmap editor and no file format for images. |
| `games/Snake` | An element that a Tick moves, with no loop of its own (question 2). |

`apps/Calc`, `tools/Shell`, `tools/Utils` and `tools/Vcs` pass the test
in the same way. Shell and Utils are where it shows the most: t-IX's
shell language and its utility programs are one layer, and in u-IX
they are functions called at the toplevel.

## 3. Where u-IX departs from it, and why

Some parts of u-IX answer "no" to a question, each for a reason.

- **The network speaks other people's protocols.** `kernel/net/` has IP, TCP
  and DNS, `browser/Http` HTTP, and `browser/Html` reads HTML. None of these formats was
  defined by u-IX (question 4). What it buys is today's Internet:
  `Web.wp` shows a Wikipedia page. `browser/Html` keeps the cost small by
  turning a page into the document model at once, so that past that
  point nothing knows about HTML (question 3).
- **A document is kept as Markdown's marks.** Its file is still a text
  that `cat` shows, which is worth the few marks taken from outside.
  Only the marks are taken: an element is written as the phrase that
  made it (`{{Calc.element ()}}`), which is u-IX's own.
- **The sheet's formulas are a second small language.** A formula
  such as `=sum(b1:b3)` could have been a u-ML phrase, run by the
  toplevel. That would have answered question 3 better. But each
  phrase takes a root of the collector and some code that are never
  given back (gap 2 of `../plans/plan_micro_fundamentals.md`), and a
  sheet computes its formulas again at each change. So `office/Sheet`
  has its own reader and evaluator of formulas, about 120 lines. If gap 2 is ever fixed, the
  formulas could become phrases.
- **The hosts are outside the system.** `machine/` has hosts for Unix,
  for t-IX and for the web page, and they write PPM and WAV files for
  the tests. That is reach, not part of u-IX: no u-ML code sees those
  formats.

## 4. For a new part of u-IX

- Ask first which layer it would remove, or which layer it would live
  inside. When the answer is "neither", the part may belong in t-IX.
- Make it an element when it can be one, with `view` as a pane of
  that element, as `office/Sheet` and `apps/Music` do. A page can then
  hold it.
- Give it a capability only when it reaches a device, and a new device
  only when no existing one can do the job.
- Keep what it saves as a text that u-IX defines, or keep nothing, as
  `office/Paint` does.
- In its header, write what is u-IX's own and what was dropped against
  t-IX's twin (`dropped:`), as the other files of `apps/` do. A
  departure from the test that is named can be judged later.
