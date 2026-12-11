# Notes: u-IX's lineage, Oberon, STEPS and the others

The author (2026-12-11), after `notes_design_choices.md`: "maybe we
should add notes where we explain better the STEPS (and oberon)
lineage of u-IX, like the table you have above and explanations".

u-IX was planned as "Oberon's architecture, with ideas from STEPS"
(`../plans/plan_micro_ix.md`), and most of its modules say in their
header which ancestor they follow. This note gathers those debts in
one place: what each ancestor was, what u-IX took from it and where,
what it changed, and what it left out and why. `../layers.md` is the
other side of the account: what u-IX removed from t-IX.

## 1. The ancestors at a glance

| ancestor | what it was | what u-IX takes |
|---|---|---|
| Oberon (Wirth and Gutknecht, 1985 to 1992; Project Oberon 2013) | a whole workstation system, compiler included, in about 7,700 lines of one typed language | the architecture: one address space, modules loaded by name, the central loop, texts in viewers, commands clicked in any text |
| STEPS (Kay's group at VPRI, 2006 to 2012) | a personal computer's software redefined in about 20,000 lines, as a set of small languages | the method: redefine a feature instead of porting it; and three of its ideas, Nile, Frank and OMeta |
| Lisp machines, Smalltalk | systems of one address space with a dynamic language | the shell as the language's toplevel, a phrase with arguments whose value is printed; the loader as a compiler kept running |
| OCaml, and Leroy's ZINC machine | a typed functional language and its abstract machine | the language (u-ML, a subset of OCaml) and the shape of the machine (`notes_machine.md`) |
| Plan 9 | ix's own ancestor, through m-IX and t-IX | the mouse's buttons as plan9port gives them, a flat directory whose names hold `/` as its archives do, the version control's snapshots as its dump |

## 2. Oberon

Oberon is the one system built at u-IX's size that compiles itself
and has a screen, so it is the proof that 7,000 lines can be enough.
`notes_design_choices.md` explains why u-IX ended up with Oberon's
architecture: the budget and the choice of a typed, compiled language
leave about 3,000 lines for the whole system, and only that
architecture is known to fit in them.

### What u-IX takes

| Oberon | u-IX | where |
|---|---|---|
| one address space, no processes, the language the only protection | the same, with capabilities added (below) | `kernel/Cap.mli` |
| modules linked by name when loaded (Modules) | the same, but from the source: the loader is micro-ml kept running | `kernel/Load.mli` |
| the central loop, which runs each event and each task in turn, with no threads | the system's loop, an application ticked each tenth of a second | `ui/System.mli` |
| the screen cut into tracks of viewers, the user's track and the system's | the same, the user's on the left two thirds | `ui/Viewers.mli` |
| the System.Tool text and the Log | the Tool and the Log viewers | `ui/Tool.txt`, `ui/System.mli` |
| the three buttons: point, execute, select | the same, as plan9port maps them on a trackpad | `ui/System.mli` |
| texts whose pieces have a font and a colour | texts whose characters have a look | `ui/Texts.mli` |
| elements (Szyperski's Write): a character standing for an object that draws itself | the same, kept in the file as the phrase that made it | `ui/Texts.mli`, `ui/Doc.mli` |
| commands that act on the last selection, wherever it is | `Edit.look` and the other commands | `ui/Edit.mli` |
| tool texts: a page of commands to click | the help's pages | `ui/Help.md`, `docs/pages/` |

### What u-IX changes

- **The command.** An Oberon command is a procedure without arguments,
  `M.P`, which reads the text after its name for its parameters. A
  u-IX command is any u-ML expression, with its arguments, compiled
  against every loaded module, and its value printed with its type, as
  OCaml's toplevel prints it (`kernel/Toplevel.mli`). That is the Lisp
  machines' and Smalltalk's workspace more than Oberon.
- **Protection.** Oberon has none beyond the type safety of its
  language: any module may call the disk's driver. u-IX reaches a
  device only through a capability, a value of an abstract type that
  the boot hands out, and the toplevel passes them to a command as
  `env` (`kernel/Cap.mli`). They cost nothing at run time, and
  `kernel/analyze.dl` checks that only the kernel goes around them.
- **The loader compiles.** Oberon's loader reads object files made by
  the compiler. u-IX has no object files: loading a module is
  compiling it with the tables of the modules loaded before it, which
  is what Lisp machines and Smalltalk did (`../layers.md`, "What u-IX
  taught").
- **The collector.** Oberon marks and sweeps from the modules' globals,
  between two commands, from the central loop, since the stack is then
  empty and need not be scanned. u-IX's is Cheney's copying collector,
  which runs whenever an allocation does not fit, the stack among its
  roots (`kernel/Heap.mli`). It is written in u-ML, as Oberon's is in
  Oberon.
- **The documents' format.** Oberon's texts are stored in a binary
  format of their own. u-IX's pages are Markdown, which `cat` shows and
  any editor edits (`ui/Doc.mli`).
- **The machine.** Project Oberon 2013 runs on RISC5, a real processor
  on an FPGA, and its compiler makes RISC5's instructions. u-IX runs on
  a stack machine made for u-ML, emulated (`notes_machine.md` compares
  it with Wirth's Lilith, Ceres and RISC5).

### What u-IX leaves out

- **Oberon's file directory**, a B-tree (FileDir, 352 lines). u-IX's is
  one flat table read at each call (`kernel/Files.mli`).
- **Fonts.** Oberon has many, of several sizes, and a text's pieces
  choose among them. u-IX has one bitmap font, so a look is a kind
  (heading, code) that the frame shows in its own way.
- **Many kinds of viewers and frames.** Oberon's gadgets and graphics
  editors came later in its history; u-IX's viewers show a text, or an
  application drawing in its rectangle.

## 3. STEPS

STEPS ("STEPS Toward the Reinvention of Programming", Kay's
Viewpoints Research Institute, funded from 2006 by the NSF) aimed at
the whole personal computer, from the graphics to the applications,
in about 20,000 lines, as the proposal's number is remembered. Its
lever was not to shrink each program but to find, for each problem, a
small language in which the problem is short (a "problem-oriented
language"), and to write the problem in it. Its counts were of
programs running on top of a host (Squeak's virtual machine and an
operating system under it), so it never had a whole self-hosted
system at that size.

u-IX takes its method more than its programs: to redefine a feature
instead of porting it. Nile is not Cairo made smaller, it is rendering
redefined as a few stages over streams; Frank is not a word processor
made smaller, it is one kind of document doing the work of several
programs. u-IX does not take STEPS' many languages: one language,
u-ML, readable by whoever reads t-IX, was the plan's first decision.

### Its ideas, one by one

| STEPS | what it was | in u-IX |
|---|---|---|
| **Nile** (Amelang) | a language of stream stages for rendering; Gezira, 2D graphics with anti-aliasing and compositing in a few hundred lines of it | taken, lightly: shapes become spans, which are clipped, then painted, each stage a function given the next; no coverage, so no anti-aliasing (`graphics/Graphics.mli`) |
| **Frank** | one kind of document as word processor, mail reader, slides and web pages, holding live objects | taken: every text is one model, with looks and elements; the editor, the Log, the Tool and the help are edited alike (`ui/Texts.mli`, `ui/Doc.mli`) |
| **OMeta** (Warth and Piumarta) | parsing expression grammars, extended to match any data, for every grammar of the system | planned, then not done: without operators of its own, u-ML's combinators read worse than recursive descent (`notes_language_choice.md`, section 9); `compiler/Parser.ml`'s helpers are the PEG's primitives without its combinators |
| **Worlds** (Warth, Ohshima, Kaehler and Kay) | first-class scopes of side effects: run code in a world, then commit its changes or drop them | not yet; a candidate (`notes_design_choices.md`, section 7) |
| **KScript** (Ohshima) | reactive values for the user interface, recomputed when what they depend on changes | not yet: it is the live documents of `notes_design_choices.md`, section 4 |
| **TCP/IP from the RFCs' diagrams** (Piumarta) | the packets' layouts, as the RFCs draw them in ASCII, parsed into the stack's code | room left for it, with the network (`../plans/plan_micro_ix.md`, decision 5) |
| **Maru, COLA** (Piumarta) | a small self-describing Lisp whose compiler is extended from inside | left out: it means a language extended by its programs, against u-ML's fixed subset of OCaml |
| **problem-oriented languages** | a small language per problem | left out for u-IX's programs; the one other language is the Datalog of `kernel/analyze.dl`, run on the host by mini-analyze, not part of u-IX |

## 4. The other debts

- **Lisp machines and Smalltalk.** The toplevel as the shell, which
  `notes_design_choices.md` counts as where u-IX departs most from
  Oberon; and the loader that compiles instead of reading object files.
- **OCaml and the ZINC machine.** u-ML is a subset of OCaml, so every
  file of `micro/` also compiles with OCaml and tiny-ml. The machine's
  instructions for closures, blocks and exceptions resemble those of
  OCaml's bytecode, Leroy's ZINC machine (`notes_machine.md`).
- **Cheney** (1970): the copying collector.
- **Plan 9.** The middle button runs, as in acme; a file's name may hold
  `/`, as in Plan 9's archives, so directories cost no code; the
  version control keeps a snapshot's unchanged files once, as the dump
  keeps a day's blocks once (`apps/Vcs.mli`).
- **Markdown**, for the format of pages.

## 5. What is u-IX's own

Not much is new in u-IX's parts taken one by one; the combination is
what no ancestor had:
- a statically typed ML that compiles itself, on a machine made for it,
  with its whole system, in 7,000 lines;
- capabilities that are abstract types, checked by that ML's compiler,
  as the only protection of one address space, and handed to commands
  by the toplevel;
- a shell that is that ML's toplevel, in any text, its values printed
  with their types.
