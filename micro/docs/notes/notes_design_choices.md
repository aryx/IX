# Notes: why u-IX looks like Oberon, and what else it could have been

The author (2026-12-09): "for u-IX the budget is 7000 LOC and the
current system is quite similar to Oberon. Did we have to follow
Oberon? There was no way with the 7000 budget to come up with
something very different and also very powerful?" Then: "ok let's
save those related design choices and alternative somewhere".

The short answer: no, u-IX did not have to follow Oberon, but most of
the resemblance comes from earlier decisions and from the budget, not
from imitation. The part that really is Oberon's is also the part that
would be cheapest to change.

## 1. What the budget forced

The plan (`../plans/done/plan_micro_ix.md`) fixed four things before any
design of the system itself: a statically typed language like ML,
readable by whoever reads t-IX; a system that compiles itself; a
bitmapped screen with a GUI; and 7,000 lines in all. Those four spend
most of the budget before the first choice of architecture:

| part | lines |
|---|---:|
| the compiler (lexer, grammar, types, code), 46% over its 1,700 | about 2,500 |
| the machine, the library and the graphics | about 1,500 |
| what remains for the kernel, files, loader, interface, editor and applications | about 3,000 |

Oberon's compiler is 3,124 lines and its whole system 7,722
(`../plans/done/plan_micro_ix.md`, "The budget"), so u-IX ending near
Oberon's size is not a coincidence: it is the same equation.

With about 3,000 lines for the whole system, only one architecture is
known to fit, and every system built at that size has it: one address
space; no processes and no system calls; a loader that links modules
by name instead of an assembler and a linker; one central loop of
tasks instead of threads. That is Oberon's architecture, but it is
also that of the Alto's Smalltalk and of the Lisp machines. Oberon is
simply the one existence proof of a whole self-compiling system at
this size.

## 2. The language chose the family

The deeper cause is the language. Systems of one address space split
in two families:

| family | language | the unit | what persists | examples |
|---|---|---|---|---|
| modules | typed, compiled | a module, compiled to a file and loaded | files | Oberon, Cedar, u-IX |
| images | dynamic | an object, edited live | the whole heap, as an image | Smalltalk, Interlisp-D, Lisp machines |

Wirth's choice of a typed language with modules is what gives Oberon
its shape: separate compilation, a loader, files on a disk, commands
as procedures exported by modules. Choosing ML put u-IX in the same
family. A dynamic language (a Scheme, a Smalltalk) would have given a
system that looks different, and a far smaller compiler (an evaluator
of a few hundred lines), freeing about 2,000 lines. It would have lost
what the plan wanted most: that a reader of t-IX and m-IX reads u-IX
without learning a new language, and that capabilities be abstract
types checked by the compiler.

## 3. What was a real choice

What makes u-IX look like Oberon on the screen was chosen in stage 6,
and is not forced by anything above:

- the screen cut into columns of panes (Oberon's
  tracks of viewers);
- the Launcher and the Log texts;
- a command run by a middle click on its text;
- text as the medium of everything, commands included.

Other interfaces of about the same cost were possible: one zoomable
canvas instead of columns (Pad++), a single text without applications
(Raskin's Canon Cat and Archy), stacks of cards with scripts
(HyperCard).

u-IX already departs from Oberon where it chose differently:

- **the shell** is the ML toplevel: a command is a typed expression
  with arguments, and its value is printed with its type, as on the
  Lisp machines; Oberon's commands are procedures without arguments
  that read the text after their name;
- **protection** by capabilities that are abstract types
  (`kernel/Cap.ml`); Oberon has none;
- **documents** stored as Markdown and holding live elements, after
  STEPS' Frank (`ui/Markdown`, `UI.element`);
- **graphics** as a short pipeline of spans, after STEPS' Nile;
- **the machine**, a stack machine made for ML instead of a real RISC
  (`notes_machine.md`).

## 4. Two alternatives that would change what the system is

Both fit in hundreds of lines, not thousands, and neither has been
done at this size.

**A persistent heap instead of files.** The memory itself survives a
reboot, as a Smalltalk image does, or as in KeyKOS's single-level
store. The collector already starts from the modules' globals, so
writing the heap to the disk and reading it back is cheap. `Files`
could go, and the version control (`tools/Vcs`) would become snapshots
of the heap. The hard part, and what would make it new, is static
types across a recompilation: when a module's type changes, what
happens to the values of the old type already in the heap? Smalltalk
avoids the question by having no static types; no ML system has
answered it simply.

**Live documents.** Every expression in a page is a cell, recomputed
when what it depends on changes, as in a spreadsheet, Observable or
Eve. u-IX already has the parts: elements in texts and a toplevel that
compiles a phrase against every loaded module. What is missing is the
tracking of dependencies between cells, perhaps 300 to 500 lines. A
document would become a program, and the editor, the shell and the
applications one thing. That goes further than Oberon's texts with
commands, and it is the cheaper of the two.

Either one would need its lines taken from somewhere: the compiler is
over its budget and the slack under 7,000 is a few hundred lines, so
most likely from the applications.

## 5. Where this leaves u-IX

Keep the skeleton the budget forces; it is not Oberon's so much as the
only one known at this size. If u-IX is to have an identity of its own
rather than Oberon's, the cheapest lever is the interface of stage 6,
and the most promising is live documents, built on what stage 7
already made. Nothing is decided here.

## 6. Ideas from the alternatives, and the author's verdict

Asked which ideas of the alternatives could go into the present
design, the list was: the saved image, live documents (cells recomputed
by running the whole page again, which needs no graph of dependencies
and so perhaps 100 to 150 lines), buttons as elements (HyperCard's),
and replacing a module while it runs (the image systems'). The author
(2026-12-10): "I don't see something fundamental missing from u-IX
from the list above". Each of them adds to what u-IX does rather than
fills a gap: what u-IX lacks are the layers it removed on purpose
(processes, protection between applications, several users), and the
network, left for later.

**The saved image** was partly done the same day, for another reason:
stage 8's D4 (`../plans/done/plan_micro_under_tiny.md`) lets micro-machine
stop at the console's end of input, write its registers and memory,
and resume from them, so that t-IX skips the boot's compiling. A
`Desktop.save ()` in u-IX itself would be about 30 lines: a console
operation that writes the state and returns like `fork` (0 after the
save, 1 after a resume, or the resume would save again), a call to it
behind a capability, and the command. It was judged not worth it now:
a session's work is already in files, kept by `Vcs.commit`; the native
boot takes a few seconds; and a state resumed against a disk changed
since would no longer match it. Oberon's way to the same comfort is
cheaper: a text naming what to open at boot.

## 7. From STEPS: Worlds

Asked for more of STEPS (its ideas and what u-IX took of them are in
`notes_lineage.md`), one idea stood out as fitting u-IX better than it
fitted STEPS: Warth and Kay's Worlds, first-class scopes of side
effects. A world is sprouted, code runs in it, and its changes are
then committed to the world it came from or dropped.

In u-IX a world would be a second disk capability whose writes go to
an overlay of sectors in memory: a read looks in the overlay first,
then the disk; `World.commit` writes the overlay to the disk and
`World.discard` drops it. Any phrase can then run in a world (a
`Vcs.restore`, an application under test, a phrase that removes
files) and its changes be looked at before they are kept. No module
that takes a `Cap.disk` needs to know, and `Files` needs no change,
since it keeps nothing in memory between two calls: it reads the
directory from the disk each time (`kernel/Files.ml`).

The cost is the one change to the capabilities: today a capability is
the int 0, and a world's must carry its overlay, so `Cap.disk` becomes
a small value that `Disk.read` and `Disk.write` look at. About 40 to
60 lines in `Cap`, `Disk`, a `World` module and a command. It is the
idea that uses u-IX's own design most: Oberon could not have it,
having no capabilities, and STEPS needed its language changed for it.
It is also, on the fly, what `Vcs` does by snapshots. Not taken: the
author (2026-12-13), "I don't think Worlds is very important. I would
discard the feature".

OMeta, STEPS' other candidate, is not one: `notes_language_choice.md`,
section 9, already found that u-ML's combinators, without operators of
their own, read worse than the recursive descent they would replace.
