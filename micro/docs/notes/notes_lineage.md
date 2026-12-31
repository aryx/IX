# Notes: u-IX's lineage, Oberon, STEPS and the others

The author (2026-12-11), after `notes_design_choices.md`: "maybe we
should add notes where we explain better the STEPS (and oberon)
lineage of u-IX, like the table you have above and explanations".

u-IX was planned as "Oberon's architecture, with ideas from STEPS"
(`../plans/done/plan_micro_ix.md`), and most of its modules say in their
header which ancestor they follow. This note gathers those debts in
one place: what each ancestor was, what u-IX took from it and where,
what it changed, and what it left out and why. `../layers.md` is the
other side of the account: what u-IX removed from t-IX.

The author (2026-12-20), after a comparison of u-IX with Oberon, STEPS
and other small systems: "I wonder if the analysis above about related
work should be also in a separate longer document, or maybe
notes_lineage.md can be extended". It was extended: sections 2 and 3
now also say where u-IX stands against each ancestor as a whole, and
section 5 compares u-IX with its neighbours, small systems it took
nothing from but that made some of the same choices. The sizes are
those of 2026-12-20, when u-IX had 7,813 lines (`make loc`).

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
| one address space, no processes, the language the only protection | the same, with capabilities added (below) | `kernel/Cap.ml` |
| modules linked by name when loaded (Modules) | the same, but from the source: the loader is micro-ml kept running | `kernel/image/Load.ml` |
| the central loop, which runs each event and each task in turn, with no threads | the system's loop, an application ticked each twentieth of a second; threads beside it (below) | `system/Desktop.ml` |
| no preemption: a command runs until it returns | the same: a thread runs until it yields, so a loop that never yields holds u-IX | `kernel/Thread.ml` |
| the screen cut into tracks of viewers, the user's track and the system's | the same, as columns of panes, the user's on the left two thirds | `ui/Panes.ml` |
| the System.Tool text and the Log | the Launcher and the Log panes | `system/Launcher.txt`, `system/Desktop.ml` |
| the three buttons: point, execute, select | point and execute the same; select by the left button held, as today's systems do, and the right button a menu, as rio's (Cut, Copy, Paste, Undo, Run); the buttons as plan9port maps them on a trackpad | `system/Desktop.ml` |
| texts whose pieces have a font and a colour | texts whose characters have a style | `ui/Texts.ml` |
| elements (Szyperski's Write): a character standing for an object that draws itself | the same, kept in the file as the phrase that made it | `ui/Texts.ml`, `ui/Markdown.ml` |
| commands that act on the last selection, wherever it is | `Edit.style` and the other commands | `editor/Edit.ml` |
| tool texts: a page of commands to click | the help's pages | `system/Help.md`, `docs/pages/` |

### What u-IX changes

- **The command.** An Oberon command is a procedure without arguments,
  `M.P`, which reads the text after its name for its parameters. A
  u-IX command is any u-ML expression, with its arguments, compiled
  against every loaded module, and its value printed with its type, as
  OCaml's toplevel prints it (`kernel/image/Toplevel.ml`). That is the Lisp
  machines' and Smalltalk's workspace more than Oberon.
- **Protection.** Oberon has none beyond the type safety of its
  language: any module may call the disk's driver. u-IX reaches a
  device only through a capability, a value of an abstract type that
  the boot hands out, and the toplevel passes them to a command as
  `env` (`kernel/Cap.ml`). They cost nothing at run time, and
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
  roots (`kernel/image/Heap.ml`). It is written in u-ML, as Oberon's is in
  Oberon.
- **The documents' format.** Oberon's texts are stored in a binary
  format of their own. u-IX's pages are Markdown, which `cat` shows and
  any editor edits (`ui/Markdown.ml`).
- **The language.** Oberon is an imperative language of Pascal's
  family. u-ML infers types and has closures, variants, pattern
  matching and exceptions, so its compiler is the bigger part of the
  system: 2,843 lines, more than a third of u-IX, which is why it went
  46% over its budget (`../plans/done/plan_micro_ix.md`).
- **Threads, not tasks.** An Oberon task is a procedure the central
  loop calls, which must return, so a protocol that waits is written as
  a state machine. A u-IX thread has a stack of its own and keeps its
  place in a function while it waits, as Plan 9's libthread's threads
  do (`kernel/Thread.ml`). Neither system preempts: both trust their
  code to give the machine back.
- **The machine.** Project Oberon 2013 runs on RISC5, a real processor
  on an FPGA, and its compiler makes RISC5's instructions. u-IX runs on
  a stack machine made for u-ML, which exists only as an emulator, on
  Unix, on t-IX and in a web page (`machine/`; `notes_machine.md`
  compares it with Wirth's Lilith, Ceres and RISC5).
- **What u-IX has that Project Oberon 2013 has not.** A network: IP,
  UDP, TCP, DNS, HTTP, and HTML read in a pane, in about 900 lines
  (`kernel/net/`, `browser/`). The disk's files kept by snapshots
  (`tools/Vcs.ml`), OCaml shown in colours (`editor/Syntax.ml`), and a shell
  of Unix's form translated to the toplevel's phrases (`tools/Shell.ml`).
  Each is small, and they are paid for by what u-IX leaves out (below).

### What u-IX leaves out

- **Oberon's file directory**, a B-tree (FileDir, 352 lines). u-IX's is
  one flat table read at each call (`kernel/Files.ml`).
- **Fonts.** Oberon has many, of several sizes, and a text's pieces
  choose among them. u-IX has one bitmap font, so a style is a kind
  (heading, code) that the text view shows in its own way.
- **Many kinds of viewers and frames.** Oberon's gadgets and graphics
  editors came later in its history; u-IX's panes show a text, or an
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
| **Nile** (Amelang) | a language of stream stages for rendering; Gezira, 2D graphics with anti-aliasing and compositing in a few hundred lines of it | taken, lightly: shapes become spans, which are clipped, then painted, each stage a function given the next; no coverage, so no anti-aliasing (`graphics/Graphics.ml`) |
| **Frank** | one kind of document as word processor, mail reader, slides and web pages, holding live objects | taken: every text is one model, with styles and elements; the editor, the Log, the Launcher and the help are edited alike (`ui/Texts.ml`, `ui/Markdown.ml`) |
| **OMeta** (Warth and Piumarta) | parsing expression grammars, extended to match any data, for every grammar of the system | planned, then not done: without operators of its own, u-ML's combinators read worse than recursive descent (`notes_language_choice.md`, section 9); `compiler/Parser.ml`'s helpers are the PEG's primitives without its combinators |
| **Worlds** (Warth, Ohshima, Kaehler and Kay) | first-class scopes of side effects: run code in a world, then commit its changes or drop them | not yet; a candidate (`notes_design_choices.md`, section 7) |
| **KScript** (Ohshima) | reactive values for the user interface, recomputed when what they depend on changes | not yet: it is the live documents of `notes_design_choices.md`, section 4 |
| **TCP/IP from the RFCs' diagrams** (Piumarta) | the packets' layouts, as the RFCs draw them in ASCII, parsed into the stack's code | not taken: the network was written by hand; the RFCs' diagrams are in its comments, for the reader, not parsed (`net/Tcp.ml`) |
| **Maru, COLA** (Piumarta) | a small self-describing Lisp whose compiler is extended from inside | left out: it means a language extended by its programs, against u-ML's fixed subset of OCaml |
| **problem-oriented languages** | a small language per problem | left out for u-IX's programs; the one other language is the Datalog of `kernel/analyze.dl`, run on the host by mini-analyze, not part of u-IX |

### Where u-IX stands against STEPS as a whole

- **One language against many.** STEPS' lever was its small languages;
  u-IX gave it up first, so that whoever reads t-IX reads u-IX. What
  u-IX takes from STEPS is therefore ideas written in u-ML, not the
  languages that expressed them.
- **Self-hosted against hosted.** STEPS' programs ran on Squeak's
  virtual machine and an operating system under it, and its counts left
  those out. u-IX counts everything above its machine: it boots, loads
  its modules from its own disk, and its compiler compiles itself
  there (`../../README.md`, "Status").
- **Static against late-bound.** STEPS comes from Smalltalk: objects,
  messages, programs that extend their language as they run. u-IX's
  types are fixed when a module is loaded, and its protection is in
  them, which a late-bound system cannot do.
- **Plain against rich.** STEPS' graphics had anti-aliasing,
  compositing and real typography, its demonstrations rivalled
  commercial programs. u-IX has one bitmap font and no coverage. Its
  budget went to the compiler, which STEPS got from its host.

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
  keeps a day's blocks once (`tools/Vcs.ml`); threads that each have a
  stack and give the machine up themselves are libthread's
  (`kernel/Thread.ml`).
- **Markdown**, for the format of pages.

## 5. Neighbours: what u-IX did not take from

Other small systems made some of u-IX's choices without u-IX taking
anything from them. They show which of its choices are common and
which are rare.

| system | close to u-IX in | apart from it in |
|---|---|---|
| **TempleOS** (Terry Davis, 2005 to 2017) | the nearest in spirit: one address space, the shell is the compiler's toplevel (HolyC, compiled when typed), and its documents (DolDoc) hold pictures and live objects in any text, source included | no protection at all, not even a typed language's; a C of its own; about ten times u-IX's size |
| **Smalltalk-80, Squeak; Lisp machines (Genera), Mezzano** | the toplevel as the shell, the compiler always running, every object reachable from a command | an image: the system's memory saved and restored whole, where u-IX keeps its source in files and compiles it at each boot; dynamic types |
| **Inferno** (Bell Labs, 1996) | Plan 9's lineage; one typed language with a collector (Limbo) on a virtual machine made for it (Dis); modules loaded by name | processes, a name space per process, Styx between them; much larger |
| **Singularity** (Microsoft Research, 2003 to 2010) | protection by the language, not by the memory's hardware | each process isolated in its own heap, talking through channels with contracts, all checked when it is installed; u-IX shares one heap, and its kernel's Mem goes around the types |
| **MirageOS** (OCaml unikernels) | an OCaml system in one address space, safe by its types | a library of services linked into one server's program, built on a host by OCaml's compiler; no screen, not self-hosted |
| **xv6** (MIT) | a whole system for teaching, in about 10,000 lines | keeps exactly the layers u-IX removes: processes, system calls, protection by the hardware, C; t-IX is its kin, not u-IX |
| **Forth systems (Collapse OS, Dusk OS); SectorLISP** | self-hosted and very small; the language is the shell | no types; no screen of viewers |

Two of u-IX's choices are common among them: one address space, and
the language's toplevel as the shell. Two are rare: protection by a
statically typed language in one address space without processes
(Singularity has processes; the others have no protection), and a
system that compiles itself from its source at each boot instead of
keeping an image or object files.

## 6. What is u-IX's own

Not much is new in u-IX's parts taken one by one; the combination is
what no ancestor had:
- a statically typed ML that compiles itself, on a machine made for it,
  with its whole system, in about 7,800 lines;
- capabilities that are abstract types, checked by that ML's compiler,
  as the only protection of one address space, and handed to commands
  by the toplevel;
- a shell that is that ML's toplevel, in any text, its values printed
  with their types.
