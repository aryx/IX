# Plan: u-IX, a whole system in about 7,000 lines (`micro/`)

The author (2026-12-08): "in IX we have m-IX, in about 175000 LOC, and
t-IX in 35000 LOC. Is it possible to have a full system in less? If I
want to keep the same proportion difference between m-IX and t-IX,
that would mean something u-IX (micro? IX) how many LOC would it be?
Would that be possible?" Then: "would it be possible to have a u-IX
but using another language than oberon and using a free spirit again,
so taking possibly inspiration from oberon but being free to be
something else; I also remember the STEPS project by Alan Kay [...].
Actually could the language of this u-IX be something similar to ML
(so it would still be readable easily by people familiar with ocaml,
and so people familiar with m-IX and t-IX". Then: "yes let's write a
plan document", and: "it's an interesting exercise I think to try to
write u-IX, which might help make you appreciate t-IX and m-IX".

So u-IX is also an exercise that looks back at t-IX and m-IX. Each
layer it removes shows what that layer was buying them: what
processes, a linker or a second language cost in lines, and what they
give in return. Each stage therefore ends with a note on what it
taught about t-IX or m-IX, collected in "What u-IX taught" at the end
of this plan.

u-IX is to t-IX what t-IX is to m-IX: a free variant, written after
it and from what it taught. It is a whole system: a machine, a
language and its compiler, a collector, a file system, a screen with
texts and commands, and a few applications. It is about five times
smaller than t-IX: **about 7,000 lines, comments included but the
header comments, or about 4,900 lines of code**. It is written in
**u-ML, a subset of OCaml**, so that whoever reads t-IX reads u-IX.

**Status: done (2026-12-24).** Stages 1 to 9 are done: u-IX boots
from its own disk to its viewers, compiles itself, runs its
applications, and fetches web pages, natively and under t-IX. It is
described by `micro/README.md`, `micro/docs/layers.md` (what each
layer cost and taught), `machine.md`, `language.md` and `ui.md`. What
is left went to `../plan_micro_fundamentals.md`: the fundamental gaps
(three of them fixed on 2026-12-22) and the budget, its F1 (8,487
lines by `make loc` on 2026-12-22 for 7,800, part of it a change in
the way of counting). The history below is as it stood, under the
earlier status line: "stages 1 to 3 done, 4 to 6 under way, 7
started" (2026-12-09); "Resuming the work" kept the state after that.
The author's decisions are in "Decisions" at the end.
`micro/README.md` and `micro/docs/layers.md` are written. Stage 1's
trial is done (`micro/trial/`, removed on 2026-12-09 once
`micro/kernel/` and `micro/ui/` had replaced it): it does not reopen the language, and
its findings for stages 2 to 4 are in
`micro/docs/notes/notes_language_choice.md`, section 8. The grammar
is `micro/docs/language.md`, the corpus `micro/tests/corpus/`. Stage 2
is done: `micro-machine` (`micro/docs/machine.md`) runs its tests,
`micro/tests/machine.sh`, in 507 lines for a budget of 500 (the disk
and the screen still to come). Stage 3 is done: `micro-ml`
(`micro/compiler/`) parses, type-checks and compiles the corpus and
the trial, with the library `micro/lib/`; they run on
`micro-machine` with OCaml's outputs, and `micro/tests/errors/` holds
what it must refuse. But it is 2,489 lines for a budget of 1,700,
46% over, and its parser is not the PEG library of decision 3.
The rule for the budget stopped the work there, and the author
accepted the size (decision 9): stage 4 is under way. micro-ml compiles
itself on micro-machine to the same image as on the host
(`micro/tests/self.sh`, notes section 10), in a heap that never frees;
then with the collector (`micro/kernel/image/Heap.ml`, a copying collector,
notes section 11), which runs the corpus in the machine's 4 MiB, and
the loader (`micro/kernel/image/Load.ml`), which compiles and links each
module it loads against those before it. Compiling itself took 30 s
in 64 MiB, too long for `make test` then; at 14 s (2026-12-09) it is
one of `make test`'s jobs. micro-ml checked the `.mli`
files (decision 10) until they went (2026-12-12). Stage 5 is under way: the machine has a disk
(device 2), the kernel a driver (`Disk`) and a flat file system
(`Files`), and the boot makes the disk, writes to it the files that
come on the console, and loads what its file `init` lists
(`micro/tests/boot.sh`, which boots twice, the second time from the
disk alone). The disk is made by u-IX itself from the start, not by
the host first: the file system's format is written once, in u-ML.
micro-ml compiles itself from the disk: the boot loads it as a
program, it reads its sources from the disk and writes its image
there, the same bytes as the host's (`micro/tests/self.sh`, 59 s then, 14 s on 2026-12-09:
the compiler is compiled twice, by the boot, then by itself). What
remains of stage 5: the check that refuses `Cap.boot` and `external`
outside the kernel, with the toplevel of stage 6 that hands the
capabilities out. Stage 6 is under way: the machine has a screen and
the keys and mouse (devices 3 and 4; on the host t-IX's
tiny-machine-window, or a file of events for the tests), the kernel
their drivers (`Screen`, `Input`, and `Cap.boot` gives the three
capabilities), and `micro/graphics/` the font (Plan 9's, a text file
on the disk) and the drawing pipeline after Nile: shapes to spans,
clipped, painted (`micro/tests/screen.sh`, which checks a screen by
its checksum). The machine is now 832 lines for 500 (66% over: the
devices 3 and 4 took 205, 137 of them the host's display; kept for
now, decision 12), the kernel
738 of 850, the graphics 188. Then the toplevel as the shell and the
viewers: u-IX boots to Oberon's two tracks, the Tool and the Log, and
a phrase clicked with the middle button in any text is compiled
against every module loaded, run with env, the capabilities, and
printed with its type in the Log (`micro/ui/`, `kernel/image/Toplevel.ml`;
`micro/tests/screen.sh`'s scenario system, and its screen.png). The
loaded system reaches the image's toplevel through the kernel's entry,
a word the machine keeps (`Command`). Drawing a whole screen took 8 s
of the machine's: a span is now filled by one instruction (`FILL`,
`Bytes.fill`), 0.7 s an event, still too slow for typing: the next
step draws only the viewers that changed (done). The check that only
the kernel goes around the types is four Datalog rules,
`micro/kernel/analyze.dl`, run by ix's mini-analyze -bugs
(`micro/tests/analyze.sh`). Stage 7 is under way: an application is
a viewer whose body its module draws (`Viewers.handler`: draw, click,
key, tick), given the keys, the left button's clicks, and a tick each
tenth of a second while it is open (time in a test's events is a line
`t n`). The calculator (`micro/apps/Calc`) and the game, a snake
(`micro/apps/Snake`), opened from the Tool (`micro/tests/screen.sh`'s
scenario apps). The utilities are functions applied at the
toplevel (`micro/apps/Utils`: ls, cat, cp, rm, wc, grep, head, sort;
`micro/tests/boot/Shell.ml`), and `../../layers.md` now lists each of
t-IX's programs with what u-IX has in its place. Next, the document
model ("Stage 7: the document model" below; its steps 1 and 2 done,
239 lines, more than half of the 400 the four were given); the VCS's
form is still to decide. Measured: the machine 847, the kernel 874 of
850 (Toplevel and Command 121 of them), the library 716, the graphics
186, the interface 862 of 1,000, the applications 358 of 1,700; 6,664
lines in all. Done, after stage 6 (2026-12-12):
micro-machine as a classic machine that knows words, not ML
(`plan_classic_machine.md`, `../../notes/notes_machine.md`, which
compares it with Wirth's Lilith, Ceres and RISC5).
Measured: the machine 627 lines for 500 (25.4% over, the disk 47 of
them: past the rule's 25%, accepted, decision 11), the kernel 688
of 850 (Mem 74, Heap 243, Cap 23, Disk 46, Files 192, Load 60, Boot
50). The
line counts of t-IX are `make loc` in tiny/ on 2026-12-08. The
budgets are estimates until a stage measures them.

## Why 7,000 lines, and why it is possible

t-IX on 2026-12-08 (`scripts/stats/loc.py -t`):

    36,741 lines:  25,609 code, 7,814 comments, 3,318 blank

The ratio m-IX/t-IX is about 5 (175k/35k), so u-IX aimed at 36,741/5,
about 7,300 lines. On 2026-12-09 the author set the budgets at 175,000,
35,000 and 7,000: u-IX's is t-IX's budget over 5, not its measured
size, so 7,000 lines. This has been done once. Project Oberon 2013,
measured for ix's `docs/plans/done/plan_system_oberon.md`, is a whole
system that compiles itself:

| part of Project Oberon 2013 | lines |
|---|---:|
| the system: kernel, files, loader, display, viewers, texts, editor, commands | 4,598 |
| its compiler (ORS, ORB, ORG, ORP, ORTool) | 3,124 |
| **total** | **7,722** |

STEPS (Kay's group at VPRI) aimed at a whole personal computer in
about 20,000 lines, as I remember the proposal's number. Its counts
were of programs that ran on top of a host (Squeak's VM and an OS
underneath), so it never had a whole self-hosted system at that size
(ix's `docs/plans/plan_dsl.md`, "t-ix's size, a second look"). Its
lesson for u-IX is its other lever, the one that plan excluded for
t-IX: to redefine a feature instead of porting it. Nile is not Cairo
made smaller. It is rendering redefined as a few stages over streams of pixels.
Why u-IX ended up close to Oberon all the same, what of it the budget
forced and what was chosen, and two alternatives that would change
what the system is: `micro/docs/notes/notes_design_choices.md`.
What u-IX takes from Oberon, STEPS and its other ancestors, and what
it changes or leaves out: `micro/docs/notes/notes_lineage.md`.

## Removing layers, not shrinking each part

From m-IX to t-IX, the parts were mostly cut down and the architecture
was kept. At 7,000 lines that does not work, because each part has a
size it cannot go below:

| t-IX group | lines | divided by 5 |
|---|---:|---:|
| machine: TinyCPU, TinyMachine/, TinyLibMachine | 3.4k | 700 |
| toolchain: TinyML/ 4.7k, TinyC/ 2.2k, as, lk, exe, ar, build, debugger, profiler, tracer | 10.6k | 2.1k |
| kernel, runtime/ in C, user/, TinyLibSystem | 10.8k | 2.2k |
| libraries: core, draw, GUI, regex, playground | 3.4k | 700 |
| apps: shell, editors, utilities, troff, VCS, DB, windows, browser | 8.3k | 1.7k |

A toolchain of 2,100 lines cannot hold two compilers, an assembler and
a linker. So u-IX removes whole layers:

| t-IX has | u-IX has instead |
|---|---|
| ML and C, a runtime in C | u-ML alone; its collector and loader in u-ML |
| an assembler, a linker, an archiver, a build system | a compiler that writes a module the loader loads |
| processes, system calls, user and kernel modes, an MMU | one address space, one thread, a central loop |
| protection by the MMU | protection by the language: capabilities as abstract types |
| a shell language (tiny-rc) | the u-ML toplevel: a command is an expression |
| an editor, a shell, a window system, utilities | texts in viewers; any text can be run |
| a CPU decoded like ARM's, with devices | a stack machine designed for u-ML |

What u-IX gives up teaching: processes and their isolation, C, how
objects are linked, `make`. t-IX and m-IX already teach those. What
it teaches instead is the whole system at once: one person can read
all of it in a week.

## The language: u-ML

**Every u-ML file is also an OCaml file and a tiny-ml file.** OCaml
4.14 builds u-IX's modules on the host for their tests. Because tiny-ml
compiles them too, u-ML's compiler could also run on t-IX. This is
the rule t-IX already follows with tiny-ml (`plan_dsl.md`: "a file of
tiny/ is also OCaml's").

Kept:
- `let`, `let rec`, `fun`, `function`, `match`, `if`, `while`, `for`
- variants, records with mutable fields, tuples, lists, `ref`,
  arrays, strings, chars, ints
- exceptions, `try`
- one module per file, with no `.mli` since 2026-12-12; `M.x` names
  another module
- types inferred by Hindley-Milner inside the bodies; a signature
  written on every toplevel definition, which removes generalization
  (decision 8; annotate over type checker: an error says what to
  annotate)

Left out: functors, nested modules, objects, labels, optional
arguments, polymorphic variants, GADTs, floats, `printf` and its
formats, or-patterns that bind names, `open` except `open Common`,
and the check that a `match` covers every case (decision 4).

**Primitives for the machine.** One module, `Mem`, has `peek`,
`poke`, `addr_of` and `obj_of`. The collector, the loader and the
drivers use them, so u-IX needs no C and no assembler. In u-IX the
compiler turns `Mem.peek` into one instruction. On the host, `Mem` is
an OCaml file over a `Bytes` that plays the memory, so the collector
and the loader can be tested there too. One `.mli` and two `.ml`
files, as TinyLibSystem has its `unix/` version.

**Values** are represented as in OCaml: an int has its low bit set, and
a block has a header word with its tag and size. The collector and the
compiler agree on that representation and on nothing else.

## The machine

A stack machine of 32-bit words, emulated by `micro-machine` on the
host. Its instructions are chosen for u-ML:
- push, pop, and load or store at a frame slot
- load and store at an address (`Mem`)
- arithmetic and comparisons on tagged ints
- jumps, call and return, a tail call
- one instruction to allocate, which calls the collector in u-ML when
  the heap is full
- one instruction to the host for the devices: the screen, keys and
  mouse, the disk, the clock

It is low-level on purpose. If the emulator did the allocation or
the collection, the collector would be in the host's OCaml and would
not belong to u-IX. A stack machine makes the compiler's back end
short: no register allocation, and its code reads like the expression
it came from.

Why not t-IX's CPU (TinyMachineCPU, already written and tested)? Its
instructions are ARM-like, so the compiler's back end would be longer,
and u-IX's line count must include its machine anyway, just as t-IX's
includes TinyMachine/. So a new machine of about 500 lines
(decision 2).

## The system

**Kernel.** The loader compiles a module's source, resolves its
references to the modules loaded before by name, writes its code
outside the heap and runs its initialization: it is micro-ml kept
running, without object files (stage 4 chose it, notes section 11;
object files can come with the disk, as what the loader writes, saved
with its tables). Then there is the collector (copying, from the
roots: the modules' globals and the stack; mark and sweep fragmented),
and a file system, flat or with one level of directories. No B-tree: Oberon's FileDir alone is
352 lines.

**Capabilities.** One address space has no protection but the
language's. u-IX makes that protection real: a device is reached only
through a value of an abstract type (`Cap.screen`, `Cap.disk`...). The
boot creates these values and passes them to who needs them. They cost
nothing at run time, as in tiny-ml since be36f1cd. Only `Mem` gets
around them, and only the kernel's modules use `Mem`. A check, written
later, verifies that.

**Texts and viewers** come from Oberon. The screen is cut into
viewers, and each viewer shows a document. One document model serves
as the editor's buffer, the transcript of commands, the help pages and
a small word processor. That last idea is from STEPS' Frank.

**The toplevel is the shell.** In any text, selecting `Files.ls ()`
or `Edit.open "notes"` and clicking compiles the expression, loads it
and runs it. Its result is printed in the transcript. There is no
other command language. This is what Lisp machines and Smalltalk's
workspaces did, and it is where u-IX differs most from Oberon, whose
commands are procedures without arguments that read the text after
their name.

**One parsing library**, after STEPS' OMeta. A PEG of combinators in
u-ML parses u-ML itself, the document markup, the file formats, and
maybe network packets later. This is the one place where ix's "ocamlyacc
for real grammars" rule cannot hold: u-IX has no room for a parser
generator. `plan_dsl.md` warns that combinators make a closure per
call in tiny-ml, so stage 3 measures the compiler compiling itself.

**Graphics as a pipeline**, after STEPS' Nile. Shapes become spans of
pixels, and the spans are composed onto the screen. Lines, glyphs and
viewers all go through the same few stages instead of each having its
own drawing code. Fonts stay bitmaps.

**Applications:** a game, a calculator, a small version control
system.

**Room for the network, later** (decision 5). It is not in the budget,
but nothing should have to change for it (now planned, with a budget of
its own: "The network: TCP/IP and a web reader", below):
- the machine's instruction to the host names a device by a number,
  so a network device (a packet in, a packet out) is one more number;
- the central loop runs a list of tasks, as Oberon's does, so a
  network handler is one more task, with no threads;
- a `Cap.net` is one more capability made by the boot;
- the PEG library can read packet layouts, as STEPS did for TCP/IP.

## The budget

| part | lines |
|---|---:|
| machine: the stack VM, the screen, keys, disk, clock | 500 |
| u-ML compiler: lexer, grammar, types, code | 1,700 |
| kernel in u-ML: allocation and collection, loader, files, boot | 850 |
| libraries: Common, PEG, document model, graphics and fonts | 1,500 |
| interface: viewers, text frames, the toplevel as shell | 1,000 |
| applications | 800 |
| **total** | **about 6,350** |

That leaves about 650 lines of slack under 7,000 (1,000 under the
7,300 of before 2026-12-09). Lines count as in
`make loc`, whose u-ix row and line are this budget's (a row for each
directory of `micro/`, its tests not counted), comments included but
the header comments, as for m-IX and t-IX: they are the teaching, and
must not cost budget (the author, 2026-12-09, who also gave u-IX's
budget as 7,000 that day). Until then this plan counted the header
comments too.

**Raised to 7,500 (2026-12-11)**, for the shell (below), u-IX then
at 6,959: "let's raise the budget to 7500 for now; we can always try
to save LOC later" (the author). The candidate cuts stay the way back
under 7,000.

**Raised to 7,800 (2026-12-16)**, for the threads, UDP and DNS, and the
web pages' links, u-IX then at 7,741 after factoring ui/, apps/, net/,
kernel/ and lib/ (from 7,834) and moving micro-ml's host command line
to compiler/unix/: "let's commit and raise to 7800 then" (the author).
The cuts left were each a feature that earns its lines (the inliner,
`{ r with }`, guards, or-patterns); merging Compile's tables of
constructors and fields into Types' was looked at and left, as it
would tie the code generator to the type checker for about 12 lines.

**The rule for the budget:** a stage that ends more than 25% over its
part's budget stops, and what to remove is decided before the next
stage starts.

## Where it lives

`micro/`, beside `tiny/` (decision 7). u-IX shares no code with t-IX,
and tiny/'s tools treat everything under tiny/ as t-IX (`loc.py -t`,
the files copied into `src.img`, `make test`'s jobs), so inside it
each would need an exclusion. t-IX's rules for its files do not apply
in `micro/`: a tiny program is one `TinyXxx.ml` of up to 1,000 lines,
while u-IX's unit is the module. The modules have short names without
a prefix (`Files`, `Texts`, `Viewers`, `Compiler`), because in one
address space the module is the unit, as in Oberon. The host programs
are `micro-machine` and `micro-ml` (the compiler, built by OCaml for
stage 0). `micro/README.md` says how to read it: module by
module, in layer order.

Names without a prefix have one catch: for the host build, a `List`
or `String` in `micro/` would shadow OCaml's Stdlib modules. Common's
nested `List_` style avoids that.

## Stages

Each stage ends with a fast test (under a minute) in `make test`, and
its line count compared with the budget.

1. **u-ML, tried, then written down.** First a trial
   (`micro/trial/`): the three hardest kinds of code, about 100 lines
   each, in u-ML with a signature on every toplevel definition: a
   mark-and-sweep collector over `Mem`, a disk driver behind a
   capability, a command typed at the toplevel. OCaml and tiny-ml
   compile them. If ML used as C reads badly, or the typed toplevel is
   clumsy, the choice of language is reopened with that code in hand
   (`micro/docs/notes/notes_language_choice.md`, which keeps the
   analysis and the trial's findings). Then the grammar and the list
   of what is left out, in `micro/docs/`, and a corpus of small
   programs that OCaml and tiny-ml compile, the compiler's tests.
2. **The machine.** `micro-machine`: its instructions, with the
   screen, keys, disk and clock. Tests are programs written by hand in
   its assembly text (the emulator reads that text, so no assembler).
3. **The compiler on the host.** The PEG library, the grammar, the
   types, the code generator. Built by OCaml, it compiles the corpus,
   and the programs run on `micro-machine` with an allocator that never
   collects. The measure: its size against 1,700, and the PEG's speed.
4. **The kernel and self-hosting.** The collector, the loader and the
   boot, in u-ML. Then the compiler compiles itself on `micro-machine`,
   and does it again with what it produced: the two must be the same
   bytes (the fixpoint). From then on, u-IX builds itself.
5. **Files and the disk.** A disk image made by the host, then by
   u-IX itself.
6. **The screen.** The graphics pipeline, fonts, viewers, the document
   model, the toplevel as shell. u-IX boots to its screen.
7. **Applications.** The game, the calculator, the VCS.
8. **Under t-IX** (optional). `micro-machine` and the compiler built by
   tiny-ml and run on tiny-kernel: one system shown running inside the
   other. Its plan: `plan_micro_under_tiny.md`, with the next step,
   t-IX under m-IX, in `tiny/docs/plans/done/plan_tiny_under_mini.md`.
9. **The network** (2026-12-15). IP and TCP in u-IX, a web page fetched
   and shown as a document, on both hosts: "The network: TCP/IP and a
   web reader", below.

## Risks

- **The compiler's budget is the tightest.** TinyML/'s core is about
  2,800 lines (Lexer 183, Parser 821, Types 584, Compile 733, Machine
  452). Reaching 1,700 depends on the PEG grammar replacing the lexer
  and parser, and on the stack machine shortening the back end.
  The check that a `match` covers every case, about 150 lines, is
  already left out (decision 4).
- **PEG speed.** If the compiler compiling itself is too slow on
  `micro-machine`, the expressions go to a Pratt loop, as `plan_dsl.md`
  proposed for TinyML.
- **Staying a subset of OCaml** rules out syntax that would save
  lines, and the shell's expressions must type-check. That is the
  price of readability, accepted.
- **No protection between applications.** A bug in one breaks them
  all, as in Oberon. The capabilities protect devices, not memory
  from a module that uses `Mem` badly.
- **A machine counted twice.** If the stack machine turns out close
  to t-IX's CPU after all, stage 2 says so, and reusing TinyMachineCPU
  is asked again.

## After stage 3: the compiler's size

To decide before stage 4 (the rule for the budget). Measured on
2026-12-08, code / comments / blank:

| part | lines | code | comments | blank |
|---|---:|---:|---:|---:|
| Lexer | 223 | 147 | 50 | 26 |
| Parser | 676 | 575 | 39 | 62 |
| Types | 605 | 470 | 77 | 58 |
| Compile | 843 | 668 | 90 | 85 |
| Tree, the driver | 142 | 108 | 21 | 13 |
| **micro-ml** | **2,489** | **1,968** | **277** | **244** |
| the library, `micro/lib/` | 645 | 459 | 78 | 108 |

Against TinyML/'s core (2,800 with its machine's 452), micro-ml is
2,489 without one: the stack machine shortened the back end, but the
parser and the checker are TinyML's size. The 1,700 counted on the
PEG library to make the lexer and the parser small; it was not
written (decision 3 is reopened by that finding:
`notes_language_choice.md`, section 9). And micro-ml's comments, 11%
of it, are fewer than u-IX's teaching wants (t-IX: 21%).

The choices, each with what it saves:

1. **Accept about 2,500.** The total goes from 6,350 to about 7,150,
   which takes almost all of the 1,000 lines of slack under 7,300.
   Nothing else may then go over. (Under the 7,000 of 2026-12-09, that
   estimate is 150 over: the other parts must end under their
   budgets.)
2. **Leave out language.** Each is a few dozen lines across Parser,
   Types and Compile: `for` and `while` (recursion instead, about
   60), `{ r with ... }` (about 30), guards (`when`, about 25),
   string patterns (about 15), `let rec ... and` (about 20). Together
   about 150: u-ML moves away from the OCaml people write.
3. **No type checker in micro-ml** (section 4 of the notes): about
   −600, to 1,900. OCaml and tiny-ml still check the types on the
   host, but u-IX would compile itself unchecked, and a field would
   be found again by its name and the annotations (the stopgap of
   section 9, about 30 lines back).
4. **A smaller parser, rewritten** after the size of the rest is
   known: a Pratt loop for expressions, and the grammar cut to
   language.md's. Perhaps −150, not measured.

The author chose 1 (below, decision 9). My recommendation was 1 with
4 later: the checker is what makes u-ML
ML (and gave a 3x speedup on the corpus's loops, its comparisons of
ints being instructions), and the language left out in 2 saves little
for what it costs the reader.

## Stage 7: the document model

STEPS' Frank made one kind of document do the work of a word
processor, a mail reader, slides and web pages: a page of text with
looks, holding live objects, edited where it is shown. Oberon's Texts
did the same with fewer words: a text is characters with attributes,
and an element (Write's elements, Szyperski) is a character that
stands for an object that draws itself. u-IX takes both, in place of
t-IX's troff, office and help: every text is one model, so the
editor, the Log, the Tool and a page of notes are edited by the same
commands, and a document holds what applications hold.

1. **Looks** (done). Each character has a look: plain, heading,
   strong, emphasis or code (`Texts.look`), kept by insert and delete
   (typed text takes the look of the character before it). Frames
   draws them with the one bitmap font: a colour, strong by drawing
   twice a pixel apart, a heading underlined, code on grey. The
   commands set the look of the last selection, wherever it is
   (`Edit.look Texts.Strong`), as Oberon's commands act on the last
   selection, not on the viewer clicked.
2. **The file's format** (done; `micro/system/Help.md` the first page,
   `micro/tests/screen.sh`'s scenario doc). A document is stored as Markdown's few marks
   (`# `, `**`, `*`, `` ` ``) and read back into looks (`ui/Doc`):
   the editor opens a `.md` file as a document, any other as plain
   text. The marks are written by u-IX, so they come back the same;
   a `*` meant as a star is read as a mark, as in Markdown.
3. **Elements** (done, 2026-12-09, 110 lines; the doc scenario puts
   a calculator in Help.md and computes 7 + 8 in it). A character,
   `'\001'`, stands for an object that paints itself in its box and
   takes the left button's clicks there (`Texts.element`, its
   `size`, `paint` and `press`; `Calc.element`), put at the last
   selection by `Edit.insert (Calc.element ())`. Its box takes room in
   the line: a line is as tall as its tallest box (`Frames.layout`).
   Then (the author's request, 52 and 34 lines) an element is kept as
   the phrase that made it, `{{Calc.element ()}}`, which `Doc.read`
   runs again (`Command.value`, the toplevel giving a value of a type
   checked by name), and an element takes the keys after a click and
   the ticks (`on_key`, `on_tick`; `Snake.element`).
4. **Pages** (done, 2026-12-09, no line of code). The help: a page
   per layer of u-IX (`micro/docs/pages/`: the machine, the kernel,
   the language, graphics and the interface, the applications), each
   with its commands to click, linked from `system/Help.md` by
   `Edit.view` phrases, as Oberon's tool texts. What the office and
   troff did in t-IX, without a second program or a second format.
   `tests/pages.sh` runs every page's phrase on u-IX and checks each
   file a page opens is on `run.sh`'s disk, so a page stays true to
   the interfaces. Not done: the plan's status as a page (it would be
   a copy of this file, out of date).

The measure: the four steps in about 400 lines, the interface and the
applications together under their 2,700.

## The shell: commands typed, translated to phrases (2026-12-11)

The author: "it's hard to explore u-IX from the Oberon interface, it's
hard to know the commands available like one can do ls /bin on unix in
an interactive window [...] a window again but where you can type
interactively and return send the command, and where one can type just
'ls RET' and get listing of the disk, and possible of the possible
commands, and this 'ls' get translated maybe in Utils.ls env". Then:
"yes let's make the console be the shell".

Oberon's interface runs a command you already know (a phrase clicked
with the middle button); it does not tell you what there is. Unix's
shell does both, with one idea: a command is a file in `/bin`, so `ls
/bin` lists them. u-IX's commands are the functions of `Utils`, and the
toplevel knows each one's type: that is u-IX's `/bin`.

**A line typed, translated** (`apps/Shell`), then run by the toplevel:

| typed | run |
|---|---|
| `ls` | `Utils.ls` (the toplevel gives `env.read`: `Types.capability`) |
| `cat notes` | `Utils.cat "notes"`: a word is a string |
| `cat notes \| head 5` | `Utils.head 5 (Utils.cat "notes")`: a number is an int; a stage's value is the next one's last argument |
| `1 + 2`, `List.length (Utils.ls env.read)` | as typed: a line whose first word is not a command is u-ML |

A command is a value of `Utils`: adding one is adding a function
there, as a program in `/bin` on Unix.

**A command's answer as a shell's:** a string as it is, a string list
a line each, unit nothing, any other value as the toplevel shows it,
without its type (`Toplevel.answer`). A phrase's answer as the
toplevel's, its type with it, `- : int = 3`: the shell and the
toplevel mixed, each line saying which it was. Errors as the toplevel
says them.

**What there is:** `help` lists the commands, `Utils`' values with
their types; `help M` a module's values; `help` also names the modules
(`Toplevel.names`, the type checker's table of the values loaded).

**Where it runs:**
- in a viewer, `Shell.view` (the Tool, the background's menu): a
  text viewer whose Return, at the end of its text, runs the last line
  after its prompt `% ` and appends the answer and a new prompt
  (`Viewers.open_shell`, the viewer's `enter`). The rest is a text
  viewer's: a line above can be clicked with the middle button, edited,
  copied;
- on the console (`system/Console`, `./micro-machine u-ix`): each line is
  a command, the same translation, in place of a phrase. A phrase is
  still a command, as above.

**Directories, and /bin and /mod (2026-12-11)**, the author: "could
we extend the shell with a 'cd' builtin? could ls list the top
directory instead of all files?", then for "a kind of virtual /bin
directory that when listed would list all the possible commands", and
of `/mod`, every module a directory: "nice, I like this /mod too".
`Files` has no directories, one flat list of names; the shell makes
them of the names' `/`, as Plan 9's archives are read: `ls` lists the
current directory, a subdirectory once with its `/` (`micro/`), `cd`
and `pwd` change and print it (the shell's, one for the console and
every viewer). A disk command's words (its type starts with `Cap.read`
or `Cap.disk`: `cat`, `cp`, `rm`) are files from the current
directory, a filter's (`grep`, `head`) are not: the types tell them apart, so no list of
commands is kept. Two directories are made of the toplevel's values,
as Plan 9's `/proc` is of its processes: `/bin`, `Utils`' values with
their types, the commands and the filters together as Unix's `/bin`
holds `cat` and `grep`; `/mod/M`, any module's. `ls`, in a pipe, is a
list: `ls /mod | List.length`. `Files` and `Vcs` see the same flat
names as before. Its cost: 75 lines (estimated 60 to 70), u-IX at
7,252.

**What it is not:** no quoting beyond a word (an argument with a space
is a phrase's string: `Utils.cat "my file"`), no redirection, no
variables, no jobs, and a pipe joins only what types allow: `cat f
| grep x` is a string list, which `wc`, taking a text, refuses. The toplevel is the language, and the shell only
spares the dots, the quotes and the parentheses of the common case.
A shell of OCaml values, as Plan 9's `rc` is a shell of files: what
flows is a value, typed, not bytes.

**Its budget:** estimated at about 100 lines, measured at 218: the
applications +94 (Shell and its interface), the kernel +69 (Toplevel's
answer and names, Command's two more functions), the interface +40
(Viewers' enter, System's Return and the menu's item), the compiler
+15 (types printed as OCaml does, `int -> int` and not `(int ->
int)`, for help). u-IX at 7,177 of the 7,500 it was raised to for it.
Its speed: a click in Help.md costs as much more as Help.md is longer
(its section, 11% of the text, +9% to `speed.sh`'s session): a click
lays out the whole text, the next thing to make faster.

## The network: TCP/IP and a web reader (2026-12-15)

The author: "one thing that is missing for u-IX is networking; Is
there any way we could add some form of useful networking?", then
"not sure if we can take inspiration from Oberon, Steps, and other
'micro OS' for networking", then: "Ideally I would get a mini TCP/IP
library in u-IX, and some commands that can fetch web page (and even
better rendered a bit like we render the .md). no need for https, this
could be emulated from the host, but http would be good; in any case
it needs to run for tiny-machine when running on the host and when
running under t-IX. we have a budget of 1000 LOC".

This section replaces decision 5 ("no network for now") and fills the
room that "Room for the network, later" left.

### What the other small systems did

| system | its network | what u-IX takes |
|---|---|---|
| Project Oberon (2013) | `Net.Mod`, a few hundred lines: a protocol of its own over a radio link, between Oberon machines only; a server task in the central loop; commands clicked in a text (`Net.SendFiles`) | the server as a task of the loop, and the commands as phrases to click |
| Oberon System 3, A2 | a full TCP/IP, with mail, FTP and a browser, in thousands of lines; on Unix, the host's sockets | nothing: too big |
| STEPS | TCP/IP in under 200 lines: the headers are the RFCs' ASCII diagrams, which the OMeta grammar turns into code | the RFCs' diagrams as the documentation of the headers (decision N2) |
| uIP (Dunkels, Contiki) | TCP/IP for 8-bit machines: one packet buffer, no buffer of what was sent, the program asked to write again what was lost | a small, fixed window and no reordering: a segment that comes early is dropped and sent again |
| Squeak, Pharo | sockets in a plugin of the VM; HTTP and the rest in Smalltalk | nothing: u-IX makes its own packets, as asked |
| QEMU's user mode (slirp) | the emulator itself is the other end of the guest's TCP and relays each connection to a socket of the host | the shape of the host's end (below) |
| t-IX | KNetwork, 515 lines: IP, ICMP, Plan 9's IL; `tiny-machine` is the wire's other end and relays to the host's TCP (`-net-out`), and fetches https itself with ix's TLS | the wire's other end in the host, its addresses (10.0.0.1 and 10.0.0.2), its name service on port 53, its way of fetching https |

### The design

u-IX makes real IPv4 and TCP packets, which tcpdump reads. The wire
stops at the host, as with QEMU's user mode: the host's end answers u-IX's
TCP and relays each connection's bytes to a connection of its own.

    u-IX, 10.0.0.2                         the host's end, 10.0.0.1
    Web.open "http://example.com/"
      Http: GET / HTTP/1.0
      Tcp: segments, acks, sent again      Tcp (the same file): the other end
      Ip: the envelope, the checksum       Ip
      Net: device 5, a packet out  ======>  micro-machine's peer
                                 <======      relays the bytes to
                                              Unix: a socket to example.com:80
                                              t-IX: TinyLibSystem.dial, IL to
                                                tiny-machine, which relays to
                                                its host (-net-out)

Under t-IX, a connection crosses three ends: u-IX's TCP to
`MicroMachineTix`, then t-IX's IL to `tiny-machine`, then the host's
TCP. Each relay knows only the next one, so the same u-IX image runs
on both hosts unchanged.

**The machine: device 5, the network** (`Machine.ml`, `machine.md`).
Operation 0 sends the packet of b bytes at a. Operation 1 copies the
next packet that has arrived to a, at most b bytes, and returns its
length, or 0 when none has. A packet that arrives is also an event of
device 4, of kind 3, so that the loop's wait returns for it as it does
for a key. The host keeps the packets in a queue. There is no clock
device: the loop's wait of 100 ms at most is the clock, and TCP counts
the ticks.

**The kernel: `Net`** (`kernel/Net.ml`). The driver: `Cap.net`, made
by the boot as `Cap.disk` is; `send` and `receive`, with the same
`Mem.addr` as `Disk`; and the task that the central loop (`System.loop`)
runs on each event of kind 3 and on each tick: it reads the packets
and hands them to `Ip`.

**The library: `micro/net/`**, a new directory, a layer of its own (and
a line in `scripts/stats/loc.py`'s list of u-IX's directories). The
files hold no state of the machine: a packet in is a string, a packet
out is a function's argument. So OCaml and tiny-ml compile them for
the hosts too, and the host's end of the wire is the same code as
u-IX's (as t-IX's `TinyMachinePeer` reuses KNetwork):
- `Ip`: a 16-bit number read and written, the Internet checksum (RFC
  1071), the IPv4 header read and made, ICMP's echo (for `ping`);
- `Tcp`: a connection's states, its opening by three packets,
  actively (`connect`) and passively (`listen`, for the host's end and
  for a server); sequence numbers kept relative to the first one, as
  Wireshark shows them, because u-ML's int has 30 bits and TCP's
  numbers 32: only the header's reading and writing add the first
  number back, in two halves of 16 bits; a fixed window of a few
  segments; a segment sent again after some ticks without its ack
  (go-back-n); a segment that comes early is dropped (uIP); FIN in
  each direction, RST for a port nobody listens on. A connection is
  read and written as a stream: `Tcp.write`, `Tcp.read`, `Tcp.close`.
  The blocking read runs the loop's network task until bytes come or
  the connection ends;
- `Http`: a URL split in its parts, a relative one resolved against
  the page's; `GET` in HTTP/1.0, so the answer ends with the
  connection, with no chunks to decode; the status and the headers;
  a redirection (301, 302) followed, five times at most. A name is
  turned into an address as t-IX does (`reach`): it is written to the
  host's end on port 53 and the address is read back, as text. An
  https URL is asked of the host's end as a proxy's request, `GET
  https://... HTTP/1.0` on 10.0.0.1's port 80; the host fetches it.
  That is what `tiny-machine` already answers;
- `Html`: a page to a document, `Texts.t` with its looks, as `Doc`
  makes one from Markdown. The tags as tokens, their attributes
  read only for `href`; `h1` to `h6` a heading; `p`, `div`, `br`
  and `li` new lines (an item starting with "- "); `b`, `strong`
  strong; `i`, `em` emphasis; `code`, `tt` code; `pre` keeping its
  spaces; `script`, `style` and `head` skipped; the spaces collapsed;
  the common entities (`&amp;`, `&lt;`, `&gt;`, `&quot;`, `&nbsp;`,
  `&#n;`); UTF-8's letters outside the fonts as `?`. A link is shown
  as Oberon would show it: its text followed by `[3]`, and the page's
  end lists `[3] Web.open "http://..."`, a phrase to click. So
  following a link needs no code in the viewers.

**The commands: `apps/Web`**, and their words in `Shell`:

| typed | run | what it does |
|---|---|---|
| `www example.com` | `Web.open "http://example.com/"` | the page rendered in a new viewer |
| `get example.com/a.txt` | `Web.get "..."` | the body as text, for a pipe |
| `ping 10.0.0.1` | `Web.ping "10.0.0.1"` | an echo, there and back |

**The hosts.** Their files are counted apart (D3 of
`plan_micro_under_tiny.md`), as is the peer that both share:
- the peer: from u-IX's packets to connections of the host. It is
  `Tcp`'s `listen` for any address and port (slirp's way), and the
  relay. 10.0.0.1's port 53 is answered by the host (a name's address);
  its port 80 takes proxy requests (https). Every other address is
  dialed. There are also `-net dir` (pages kept in a directory answer
  instead, for tests without the Internet, as `tiny-machine -net`),
  `-net-trace` (each packet said on the standard error) and `-net-pcap`
  (the packets written for tcpdump);
- Unix (`MicroMachine.ml`): `Unix.socket` and `connect`; the wait made
  with `Unix.select` on the window's pipes and the connections; https
  fetched by t-IX's helper `tiny-machine-fetch`, which links ix's TLS
  and HTTP;
- t-IX (`MicroMachineTix.ml`): `TinyLibSystem.dial` for every
  connection, 10.0.0.1's ports 53 and 80 included, which `tiny-machine`
  answers; the wait made with `TinyLibSystem.ready` on the window and
  the connections. t-IX's `Cap.network` is added to its capabilities.
  `tiny-machine` must run with `-net-out` to reach the Internet, or
  with `-net dir`.

### Its budget: 1,000 lines

| part | lines |
|---|---:|
| the machine: device 5, the event of kind 3 | 25 |
| the kernel: `Net`, `Cap.net`, the boot, the loop's task | 50 |
| `Ip`: bytes, checksum, header, echo | 100 |
| `Tcp` | 320 |
| `Http`: URL, request, answer, redirection, names | 110 |
| `Html`: tokens, tags to looks, entities, links | 220 |
| `apps/Web` and the shell's words | 70 |
| **total** | **about 900** |

The 100 lines left are the slack for what the stage teaches, or for a
server (below). The rule for the budget holds: past 1,250, the stage
stops and what to remove is decided.

### The steps, each with its test in `make test`

1. `Ip` and `Tcp` on the host, with no machine (`tests/net/`): two ends
   over a wire in memory that loses 0, 10 and 30 packets in a hundred,
   by several seeds; every byte arrives once and in order, as t-IX's
   KNetwork test. The packets written as a capture, which tcpdump reads
   with no checksum called bad.
2. Device 5, `Net` and the peer: `ping 10.0.0.1`, then `get` of a
   page kept with `-net dir`, on the Unix host (`tests/net.sh`).
3. `Html` and `Web.open`: a kept page rendered, its screen compared
   (`tests/screen/web/screen.png`), and a link followed by its phrase.
4. Under t-IX: the same `get` in `MicroMachineTix` on tiny-kernel,
   `tiny-machine -net dir` answering (`plan_micro_under_tiny.md`'s
   tests).
5. By hand, not in `make test`: a real page over the Internet, http and
   https, on both hosts.

**Step 1, done (2026-12-15):** `net/Ip.ml` and `net/Tcp.ml`, 482 lines
against the 420 planned for them (+15%). `tests/net.sh` runs
`tests/net/Laws.ml` (16 laws) with OCaml and on micro-machine; the two
outputs are the same bytes, packets included, so the 30-bit ints hold
TCP's 32-bit numbers. tiny-ml compiles the files. tcpdump reads the
capture: the handshake with its MSS option, the data, both FINs, every
checksum correct. 20,000 bytes arrive in order with 2, 10 and 30
packets lost in 100, for each of five seeds. `make check`'s analyses
will see `net/` once the boot loads it (step 2).

**Step 2, done (2026-12-15):** device 5 (`Machine.ml`, `machine.md`),
`Cap.net`, `net/Net.ml` (the driver) and `net/Http.ml`, `Utils.get`
and `Utils.ping`, and the host's end of the wire,
`machine/host/Peer.ml`, which the Unix host runs
(`unix/Network.ml`: `-net dir`, `-net-out`, `-net-trace`). It
differs from the design above in three places:
- No event of kind 3, and no task in the loop: a command that uses
  the network drives it itself (`Net.poll`), as an Oberon command
  blocks, since the console has no loop at all. Device 5's receive
  waits a number of milliseconds, and an empty wait is TCP's tick.
  A server, later, will need the loop's task after all.
- The driver is in `net/`, beside what it drives, and is a kernel
  unit and a driver by `analyze.dl`'s rules.
- `get` and `ping` take `Cap.net`, not `Cap.t`. The toplevel gives a
  command the capability its type asks for (one line more in
  `Types.capability`), and the shell takes only a `Cap.t` command's
  words for files, so a URL is not made a path. The toplevel now also
  prints a `Failure`'s message.

`tests/net.sh` boots u-IX on the console with `-net tests/net/www`:
ping, get by a name, by an address, by https (the host's proxy),
a 404, a pipe. By hand, with `-net-out`: `get http://example.com/` and
`get https://example.com/` fetch the real page; `ping example.com`
gets no answer, since only 10.0.0.1 answers echoes (the host cannot
send ICMP without root). Its lines, counted as `make loc` does:
`net/` 647, the machine +18, the kernel +6, `Utils` +9, the compiler
+1: about 680 for the 605 planned (+13%), u-IX at 7,085. The host's
code, counted apart: `Peer.ml` 236, `Network.ml` 106. The boot runs
31% more instructions (`tests/speed/counts`): it compiles the four
modules at each boot, at what the others cost per byte.

**Step 3, done (2026-12-16):** `net/Html.ml` and `apps/Web.ml`, with
`wp`, which the author asked for: "a command like wikipedia (or wp)
that given a word (e.g., OCaml) fetch its wikipedia page and render it
like we render markdown". It differs from the design above in four
places:
- `Html` makes Markdown, not a `Texts.t`: `Doc.read` gives the looks,
  so no second way of setting them is written, and `Html` is a
  function from string to string, tested as such by OCaml and on the
  console (`tests/net/lines`). A heading is one level, Doc's.
- The commands are `Web.www` and `Web.wp`, `open` being a keyword.
  They are in `Web`, not `Utils`, because they open a viewer and
  `Utils` is loaded by systems without a screen (`tests/boot.sh`).
  The shell takes `Web`'s values as commands too (two lines).
- `wp` asks for Wikipedia's REST HTML
  (`/api/rest_v1/page/html/OCaml`), as t-IX's browser does: the
  article without the site's menus. Its links are `./ML`, so they stay
  in that API; `<base>` is not read.
- A paragraph is one line, and `Frames` now breaks a line between
  words. It measures a word only when it starts in the last 24
  columns: measuring every word cost 16% of the session's
  instructions, against 2% this way.

`tests/screen/web/` opens a kept page by `Web.wp "OCaml"` and follows
its link by a click on its phrase (`screen.sh` runs every scenario
with `-net tests/net/www`). By hand, with `-net-out`: Wikipedia's
page on OCaml (263 KB) is fetched in 1.3 s, made Markdown in 2 s (82
KB, 564 links) and read by `Doc` in 1.2 s. The letters beyond ASCII
are a `?`, the font having none. Lines: `Html` 170 counted, `Web` 11,
`Frames` +17, `Http` +4, `Shell` +2, about 210 for the 290 planned;
the network at about 890, u-IX at 7,295. The boot runs 8% more
instructions, and the session 2% (the words measured), then 3% more
for Help.md's new section, which the session reads.

**Step 4, done (2026-12-16):** micro-machine on t-IX has the network,
`-net` and `-net-out`, as on Unix (`tiny/MicroMachineTix.ml`, +95
lines of the host's, counted apart). The peer is the same,
`host/Peer.ml`, which the Buildfile compiles with `net/Ip.ml` and
`net/Tcp.ml`; t-IX gives it its means: a connection is a dial of
tiny-kernel's, which tiny-machine relays with its own `-net-out`; a
name is asked of tiny-machine's port 53, and a URL's answer and a kept
page of its port 70, as t-IX's programs ask them. tiny-kernel's
connections are messages, and have no half closed: u-IX's FIN is not
passed on, which HTTP/1.0 does not need. tiny-ml takes no record of
another module written out, so `Peer.link` and `Peer.host` are
functions. `tests/tiny.sh` runs `tests/net/Get.ml` on t-IX: two pages
got (http and https) and one made Markdown, tiny-machine `-net
tests/net/www` answering, the same output as on Unix
(`tests/net/get.expected`).

By hand, with `-net-out` on both machines: `http://example.com/` and
`https://example.com/` in 6 s, boot of tiny-kernel included. A big
page is slow: 96 KB take 110 s, as fast from a kept copy as from the
Internet, and as fast with tiny-machine's `-rate 0` (its host's speed)
as without: the emulator runs flat out either way. u-IX's code takes
25 million instructions for those 96 KB (about 260 a byte, mostly the
checksums' shifts and ors), and each costs some 300 of tiny-cpu's in
micro-machine.texe. Wikipedia's page on OCaml (263 KB), got and made
Markdown, takes 13.6 minutes. On Unix, the same 96 KB take 0.3 s.

**Step 5, done (2026-12-16):** the by-hand runs above are its checks.
`make run` and `make run-window` now start micro-machine with
`-net-out`, so `get http://example.com/` on the console and
`Web.wp "OCaml"` in the window reach the Internet with no option to
add.

### Later, if the slack allows

- A server: `Tcp.listen` exists already for the peer, so a task that
  answers `GET` with the disk's files (`Web.serve`), or a remote
  toplevel that reads a phrase and writes back its value, is about 40
  lines. The host forwards a port of its own to it, as `tiny-machine
  -net-forward` does.
- UDP and a real DNS, instead of the host's port 53: planned in the
  next section.

The author (2026-12-16), on these: "I don't think we need the small
server, but it could be nice to extend the kernel and programming model
to allow some form of concurrent programming."

### Decisions

- N1. Does the network's 1,000 come on top of the 7,500 (u-IX then at
  8,500), or must cuts make room for it?
- N2. The headers: written as functions that read and write their
  fields, with each RFC's ASCII diagram in the header comment (not
  counted). Or STEPS' way, the diagrams themselves read by a grammar,
  which spends lines on a reader of diagrams (about 60 more) for the
  idea that the RFC is the program. The first is proposed.
- N3. The peer counted apart with the hosts (D3), as proposed, or
  counted in u-IX's 1,000 because it is the same `Tcp` code.

The author (2026-12-15): "1: we can go above the budget for now, but
not too much; 2: whatever leads to less code in total; for sure you can
add the ASCII diagram in the header comment as it does not count for
the budget. 3: host code can be counted apart".

- N1, decided: the network's lines come on top of u-IX's 7,500 for
  now, without going far past it. Its own 1,000 and the rule for the
  budget still hold. The candidate cuts remain the way back.
- N2, decided: whatever is shorter in all. This means functions that
  read and write the fields, with each RFC's ASCII diagram in the
  header comment of `Ip` and `Tcp`, since header comments are not counted.
- N3, decided: the peer and the rest of the hosts' code are counted
  apart (D3); `micro/net/` is counted in u-IX's lines.

## Names and threads: UDP, DNS, and concurrency (2026-12-16)

The author (2026-12-16): "I like the idea of looking up names ourselves
over DNS, and UDP, makes the network stack more real; hopefully not too
many LOC. Wonder also if t-IX kernel was implementing also UDP and DNS
lookup." Then, on the proposal: "yes write the plan, DNS/UDP first, and
maybe add it also to tiny-kernel". t-IX's part, and whether t-IX
gets threads too, is `tiny/docs/plans/plan_tiny_udp_dns.md`.

### Where things stand

- **u-IX** asks a name of the host's port 53 over TCP: the name
  written as text, the address read as text (`Net.address`). The peer
  answers it from its `name` function: the host's resolver on Unix,
  tiny-machine's own port 53 on t-IX, 10.0.0.1 for a kept page.
- **Concurrency.** u-IX has one thread and a central loop; the network
  plan's task in that loop was never needed, so it was not written.
  A command that waits on the network freezes the window: `Web.wp
  "OCaml"` for about 4 s on Unix, minutes under t-IX. t-IX has
  processes (`fork`, `spawn`, `wait`, `pipe`, `box`) and `ready`, a
  select of one descriptor that its windows' loops wait with. Its
  interface says why: Plan 9 and m-IX use threads and channels, and
  t-IX has neither.

### UDP and DNS in u-IX

```
    u-IX, 10.0.0.2                              the peer, 10.0.0.1

    Net.address "example.com"
      Dns.query: id, one question,
        the name as labels, type A
      Udp.make: ports 1053 -> 53       ====>    Udp.read, port 53
      Ip.make: protocol 17                        Dns: the question's name
                                                  host.name: the address
    Dns.answer: the id checked,        <====      the query sent back with
      the answers' names skipped                  one answer, the name a
      (a pointer, c0 0c, or labels),              pointer to the question's
      the first A's four bytes                    (c0 0c), type A, 4 bytes
```

- `net/Udp.ml`, about 30 lines: the 8-byte header written and read,
  its checksum over the pseudo-header with `Ip.sum`, and the
  datagram's ports and data.
- `net/Dns.ml`, about 60 lines: a query for a name's A record, and its
  answer read. The answer's names are only skipped, never read: a
  pointer is two bytes, labels end at a zero. A CNAME before the A
  record (Wikipedia's names have one) is skipped as any other record
  whose type is not A.
- `Net`: packets of protocol 17 go to `Udp`, and `Net.address` sends
  the query and waits for its answer, sending it again after a second,
  three times, before it fails. The TCP code to port 53 goes.
- The peer (host code, counted apart), about 40 lines: it answers a
  query on UDP port 53 itself, with the `name` it has now. It does not
  relay to a real server: the tests with kept pages must answer with
  no Internet, and t-IX's kernel has no UDP to relay with yet. The
  host still resolves the name; what is real is that u-IX speaks DNS
  over UDP.

Budget: about 100 lines in `micro/net/`, less the 15 of the TCP
question; the header diagrams of UDP and DNS in the comments.

Test: `tests/net/lines` asks names, `Net.address "example.com"` with
the kept pages giving 10.0.0.1, and a name that has no address;
`tests/net/Get.ml` gets pages by name on both machines, as now.

### Threads and channels in u-IX

Plan 9's libthread, in small: cooperative threads in the one address
space, and channels to pass values between them.

- **The machine needs nothing new.** It has `SETSP` and `SETFP`, and
  the innermost exception handler is a word of the image's header
  (word 5, `docs/machine.md`). A thread's state is then three words:
  sp, fp and that word. A switch saves them and loads the next
  thread's, then returns, now on the other thread's stack.
- `kernel/Thread.ml`, about 80 lines: `spawn f` gives f a stack of
  its own (taken from the area under the main stack, at the size the
  kernel chooses), puts it on the run queue, and returns; `yield ()`
  moves to the next thread; a thread whose function returns, or
  raises, is removed. The main thread is the first.
- Channels, about 40 lines: `chan ()`, `send c v` and `recv c`, which
  wait when no thread is at the other end, as Plan 9's unbuffered
  channels. A thread that waits is off the run queue; when no thread
  can run, the loop waits on the machine's events.
- `Heap`: the collector scans every thread's stack, from its saved sp
  to its top, and not the main one only. About 10 lines.
- `Net`: a read with no bytes yet yields instead of polling in a loop,
  and the device's packets are taken by whichever thread runs.
- `System`'s loop is a thread like the others: it yields when it has
  no event, so a command run in a thread of its own (`Web.wp`) leaves
  the window working while the page comes.

There is no clock interrupt: a thread that never yields (a loop that
does not end) still hangs u-IX, as in Oberon. Oberon's tasks, called
by the central loop, would take about 20 lines, but each protocol would
then have to be written as a state machine; with threads, `Tcp.read`
stays a plain function that waits.

Budget: about 150 lines, of which the kernel's 130. With UDP and DNS,
u-IX would be at about 7,550, a little past the 7,500.

### The steps, each with its test in `make test`

1. UDP and DNS in u-IX: `Udp`, `Dns`, `Net.address` by DNS, the
   peer's DNS answer on both hosts.

   **Done (2026-12-16):** `net/Udp.ml` and `net/Dns.ml`; the stack
   (`Tcp.stack`) keeps the datagrams that come, and `Udp.take` hands a
   port's to its reader. `Net.address` sends the query from port 1053
   and takes only an answer from 10.0.0.1's port 53 (RFC 5452's first
   check). The peer answers a query to any address's port 53 from its
   host's `name`, and the TCP question of port 53 is gone. `micro/net/`
   went from 824 lines to 931 (+107). Tests: `tests/net/Laws.ml` has
   four laws more (a datagram made and read, one with no checksum, one
   damaged; a query's bytes; an answer with an alias first, as
   Wikipedia's; another query's, a cut one, no such name), and tcpdump
   reads the query and the answer (`A? en.wikipedia.org`, its CNAME
   and A), their UDP checksums right. `get example.com/...` in the
   shell and `tests/net/Get.ml` on t-IX now ask by DNS. By hand, with
   `-net-out`: Wikipedia's name (an alias) resolved, and
   `nosuchhost.invalid` gives "no address".
2. Threads in u-IX: `Thread`, the collector's stacks, a test program
   whose threads print in turn.

   **Done (2026-12-16):** the machine has nothing new. micro-ml has
   one external more, `Mem.switch sp` (`Compile`'s "switch", eleven
   instructions): fp and the innermost handler pushed on the stack
   left, its sp kept in the header's word 6 (the exception raised,
   which is free when no exception is on its way), sp taken from the
   argument, the other stack's handler and fp popped, the old sp the
   result. A stack never run is made as a switch would leave it, and
   `Thread.go_`, the code after the switch, sees the slot is fresh and
   runs the thread's function. `Heap` keeps a table of the stacks (each
   thread's sp while it sleeps, and its top) and scans each from its sp
   to its top. T1, as decided: the first thread keeps the upper half
   of the stack's area, the 15 others share the lower half (34 KB each
   in 4 MiB, 546 KB in run.sh's 64 MiB); a stack that overflows into
   the next is not caught. `kernel/Thread.ml`: `spawn`, `yield`,
   `count`; an exception a thread lets out is said and ends it alone.
   About 70 lines (Thread 55, Heap 15, the external a line). Test:
   `tests/threads.sh`, eight laws, among them lists built by three
   threads while the first allocates two heaps' worth at each turn;
   with the sleeping stacks not scanned, that law fails
   (Match_failure in two threads), checked by hand. `Thread` is not
   in the system yet, so its functions are recorded as dead until
   step 3.
3. Channels, and the network and the window on threads: `Net`'s read
   yields, `System`'s loop is a thread, `Web.wp` runs in its own. The
   screen test clicks in the window while a page comes.

   **Done (2026-12-16):** one wait for all, `Thread.wait poll ms`: a
   device's wait (Input's, Net's) lasts 10 ms at most when there are
   other threads, which run between two, and the whole time when there
   are none, as before. The machine has no clock, so `Thread` keeps
   one: the sum of the waits that ended with nothing, which come one
   after the other; it follows the time while u-IX waits more than it
   computes, and goes as the events go under `-events`, so the tests
   stay the same to the instruction. `Net.poll` and `Input.wait` wait
   through it, and nothing else in `Net` or in `System`'s loop
   changed: a read with nothing yet lets the window run, and the loop
   waits a tenth of a second rather than for ever when another thread
   may open a viewer. The peer ticks its stack each 100 ms waited, not
   each empty poll. T2, as decided: a command asks for its thread;
   `Web.www` (so `Web.wp`, and a link's click) gets its page in one,
   and a page that fails says why in its viewer. `kernel/Chan.ml`:
   `create`, `send`, `recv`, unbuffered; a wait yields until the other
   end comes, and fails when no other thread is left (a deadlock, where
   Plan 9's would hang). No part of the system needs a channel yet,
   so Chan is recorded as dead, the programs' to use.

   **Chan removed (2026-12-16)**, u-IX at 7,834 lines, over its 7,500:
   nothing sent on a channel. The network and the window went on
   threads through `Thread.wait`, and the page's thread opens its
   viewer itself, the threads sharing the heap. It comes back (55
   lines, git's 2345c7538) with the first program that has two threads
   to pass values between, a server's connections, say.

   The boot loads the kernel's modules again, but not Heap (its
   initialization would reset the collector), so a loaded Thread could
   not reach Heap's table: the table moved to Mem, at the stack's
   area's bottom, under the threads' stacks, where the image's Heap and
   the loaded Thread both find it. The analyzer learned u-ML's
   `getidx` and `setidx` (a block's field by its index, as tiny-ml's
   `ml_array_get`): without them a function kept in an array (Thread's
   bodies) was lost, and `Web.www`'s page code reported dead. Its rules
   count `Mem.switch` among the machine's primitives, and Thread among
   the kernel's units.

   Tests: `tests/threads.sh` has 13 laws (channels: order, a send done
   once received, two senders, a deadlock; `Thread.wait`: ten polls of
   10 ms beside a thread, one whole alone). `tests/screen/web/` types
   in the Tool between `Web.wp`'s click and its page, then waits
   (`t 30`); its screen shows both. The boot's count went from 822 M
   instructions to 888 M (+8%, recorded): compiling Thread (24 M) and
   Chan (15 M), and each module compiled after them a little slower,
   evenly over the profile (`Stdlib.compare_bytes`, `List.assoc_opt`:
   the compiler's names in lists, a cost each module adds; a table
   would be the general fix). The session's count moved less than 2%.
   About 120 lines (Thread 30 more, Chan 55, Mem 15, Input, Net, Web
   and System a few each, Heap 25 fewer).

### Decisions

- T1. The thread's stack size: fixed (64 KB, say, at most 16 threads
  in the area under the main stack), or given to `spawn`. Fixed is
  proposed.
- T2. A command run from the window: in a thread of its own always,
  or only when the command asks it (`Web.wp` spawning itself). Always
  is more general; it changes what the Log shows when a command
  fails, which then comes from another thread.

## Resuming the work (2026-12-09, updated 2026-12-17)

Where a session stopped, for the next one, on any machine.

**Done in stage 7 so far** (commits b96b4dc8, d564d2e6, 5e8a6cb8;
before them 781dc11b, the Datalog rules): applications in viewers
(`Viewers.handler`, `open_app`; ticks each 100 ms while one is open),
`apps/Calc`, `apps/Snake`, `apps/Utils`, the table "Program by
program" in `../../layers.md`, steps 1 and 2 of the document model
(`Texts.look`, `Frames.selection`, `Edit.look`, `ui/Doc`,
`system/Help.md`), step 3, elements (`Texts.element`, `Edit.insert`,
`Calc.element`), and step 4, the help's pages (`docs/pages/`,
`tests/pages.sh`): the document model is done. Then OCaml's
highlighting in the editor (`ui/Syntax`, 89 lines with Frames' part,
the classes scanned at each draw, about 25 ms for 5 KB) and the VCS
as snapshots (`apps/Vcs`, 117 lines; the author's choice of the three
forms, 2026-12-09): u-IX at 6,464, the interface at 977 of 1,000, the
applications at 443 of 1,700. Then a phrase's function is given the
capability it wants when the phrase does not give it (`Types.var`,
the author's request): `Edit.store`, `Files.list`, the menus as
Oberon's, no global added. Then elements kept in their document as
their phrase, and given keys and ticks (86 lines), with two fixes
found on the way: a viewer closed gave its room to both neighbours,
and an element taller than the room left was drawn past its frame. u-IX
at 6,579; the interface at 1,028, over its 1,000 (to weigh with the
cuts).

**Stage 7 is closed** (2026-12-13). `plan_smaller_micro_ml.md` is done:
u-IX is at about 6,100 lines of its 7,000, so the candidate cuts that
are left are not made (below). Stage 8, under t-IX, is done too
(`plan_micro_under_tiny.md`), and so is the classic machine
(`plan_classic_machine.md`), whose end lists what could come next.

The interface is fast again (2026-12-14). The classic machine's plan,
which moved calls, exceptions and allocation from the machine to
micro-ml's code, had made a click or an arrow key cost three times what
it did. Now a caret moved draws its bar alone, and a frame remembers the
lines it has on the screen, moves them when it scrolls, and draws only
those that differ (`Frames.draw`).

micro-ml is fast again too (2026-12-15): a cheaper allocate, small
constants in the instructions, and above all a known function given
all its arguments called at once, without a closure an argument. The
boot and opening Help.md went from 12.7 s to 4.5 s (5.4 s on 12-11), a
click from 57 ms to 18 ms (`plan_classic_machine.md`, "What could
come next").

micro-ml's names in tables (2026-12-16): Types' values, types,
constructors and fields, Compile's constructors and fields, the
lexer's keywords and the opcodes' numbers were lists, walked with the
polymorphic compare, whose cost grew with every module loaded (Thread
and Chan had made the boot 8% slower). Now hash tables (`Hashtbl`
gained `find_opt` and `fold`, OCaml's). The boot went from 888 M
instructions to 467 M (-47%), 6.1 s to 3.3 s on the Mac; micro-ml
compiling itself (`tests/self.sh`) from 12.9 s to 6.8 s, its image the
same. What is left on top of the profile is string equality itself
(`Stdlib.compare_bytes`, 15%, a call a byte): an instruction of the
machine to compare bytes, as `Blit` copies them, would be the next
step.

That instruction (2026-12-17): `CMP k`, memcmp on the machine's bytes;
`Stdlib.compare_bytes` compares the common bytes by it, then the
lengths. The boot went from 441 M instructions to 392 M (-11%), the
session from 145 M to 143 M.

**Where things stand** (2026-12-18). u-IX is at 7,798 lines (`make
loc`) of its 7,800, raised from 7,000 on 2026-12-16 (its budget,
above): the network (`net/`: IP, TCP, UDP, DNS, a web reader), threads
(`kernel/Thread.ml`; the web reader fetches in one), then a pass that
factored the interface, the applications, the network's headers, the
kernel and the compiler's parser, some 150 lines less, and micro-ml's
command line moved to `compiler/unix/`, a host's front end like
micro-machine's. The code area is an eighth of the memory (`Heap`),
no longer a sixteenth: the whole interface's code, some 350 KB, did
not fit in 7 MiB, the most micro-machine has on t-IX, which broke
`tests/tiny_long.sh` (u-IX booted natively, resumed on t-IX). The
swipe's scrolling took u-IX 20 lines further over; a pass on the
interface (`System`'s click giving the keys as a phrase does, and
smaller ones in `Viewers`, `Frames`, `Web` and `Snake`) brought it
back under.

**Next:** nothing is decided. Candidates: the fundamental features
still missing (`../plan_micro_fundamentals.md`); the boot's profile again,
now that string equality is one instruction; threads in t-IX, which would be planned in t-IX's own plans
(`tiny/docs/plans/`), not here.

**How to test** (from the repo's top):
- `micro/tests/screen.sh [hello system apps doc]`: scenarios in
  `micro/tests/screen/x/` (modules, files, events, out, md5,
  screen.png). `RECORD=1` records md5 and screen.png;
  `KEEP=dir` keeps `dir/x.ppm` to look at (`pnmtopng x.ppm > x.png`).
  Events: `m x y buttons` (1 left, 2 middle, 4 right; a press then a
  release), `k text`, `t n` (n ticks). The Tool's lines are 16
  pixels apart from y 36 (a long one wraps); a character is 8 wide
  from x 4 in a frame. Get coordinates from a KEEP screen, not by
  counting.
- Adding a line to `system/Tool.txt` changes the system and apps screens:
  re-record them and check that only the Tool differs. RECORD also
  rewrites hello's png with the same md5: restore it.
- `micro/tests/boot.sh` (the toplevel's phrases in
  `tests/boot/Shell.ml`, outputs in `Shell.out`),
  `micro/tests/analyze.sh` (the Datalog rules), `micro/tests/self.sh`
  (the fixpoint, 14 s, in make test), `micro/tests/ocaml_check.sh` (every directory
  under OCaml), `micro/tests/tiny.sh` (u-IX's programs on t-IX, in make
  test) and `micro/tests/tiny_long.sh` (its boot, micro-ml and its window
  on t-IX, some 3 minutes, in make test-long). `make test` before each
  commit.
- A private build while another session holds dune's lock:
  `dune build --build-dir <dir> micro`, then `ML=<dir>/default/micro/
  compiler/unix/MicroML.exe MM=<dir>/default/micro/machine/
  unix/MicroMachine.exe micro/tests/screen.sh`.

**What u-ML refused this time**, which OCaml accepts: `let a = ...
and b = ...` (two lets instead), `s ^ if ...` (parentheses around the
if), `List.find_opt` (not in `lib/`), `match ... with exception` (a
`try`). Lines are counted by `make loc`, its rows `micro/x/` and its
line `u-ix: micro`.

## Candidate cuts

What could go if the whole of u-IX ended over 7,000 (decision 10).
Decided at the end of stage 7 (2026-12-13), with u-IX at about 6,100:
what `plan_smaller_micro_ml.md` removed is marked done, and the rest
stays, since each saves at most some 60 lines (the type checker aside)
and makes the code that uses it worse to read.

| candidate | lines saved | what it costs |
|---|---:|---|
| `for`, `while`, `to`, `downto`, `do`, `done` | about 60 (parser 16, types 8, code 35) | recursion instead; the collector's loops become toplevel recursive functions of one argument, which allocate nothing either (a local one would: its closure) |
| `downto` alone | about 4 | done 2026-12-12: `for` counts up only |
| `fun` | about 10 (parser; a lambda stays, for local functions) | a local `let f x = ... in` before the call: `List.map (fun x -> ...) l` gets a name; 85 uses today |
| `function` | about 4 | done 2026-12-12: `fun x -> match x with` |
| or-patterns `p \| q` | about 15 (types 5, code 10) | the case written once per alternative |
| `begin ... end` | about 4 | parentheses |
| the machine's text form (`MicroMachine`) | about 60 | the machine's tests written in u-ML, or as words; `micro-ml -S` read but not run |
| `{ r with ... }` | about 30 | records written out |
| guards, `when` | about 25 | an `if` in the case |
| string patterns | about 15 | `if s = "..."` chains |
| `let rec ... and` | about 20 | mutual recursion through a ref |
| the `.mli` files | about 540 (200 when first listed; `plan_smaller_micro_ml.md`, part D) | the `val` lines repeat the `.ml`'s signatures; done 2026-12-12 with the next row, -680 lines: the headers are in the `.ml`, and `Cap` protects by a constructor of its own |
| micro-ml's check of the `.mli` | about 80 | done with the files above |
| micro-ml's type checker | about 600 | option 3 above |

## What u-IX taught

Kept in `micro/docs/layers.md`, not here: each stage adds what it
showed about t-IX or m-IX there, where it stays after this plan is done.

## Decisions

The author (2026-12-08): "1: yes I think the names are good. [...] For
the rest I agree with your recommendation. For 4 yes let's skip the
exhaustive check. let's skip network for now (but possibly design
things so it can be added later). maybe we can have a a micro/docs/
and a micro/README.md with this discussions about those layer price
and what micro skip and so on."

1. The names: u-IX, `micro/`, `micro-machine`, `micro-ml`.
2. A new stack machine, not t-IX's CPU.
3. The PEG library also parses u-ML in the compiler.
4. No check that a `match` covers every case. A case that is missing
   fails at run time, with an exception that names the file and line.
5. (Replaced on 2026-12-15 by "The network: TCP/IP and a web reader",
   with its own decisions N1 to N3.) No network for now, but room is
   left for it (see "Room for the
   network, later").
6. `micro/README.md` says what u-IX is and how to read it.
   `micro/docs/layers.md` says what each layer costs t-IX, what it
   buys, and what u-IX does without it.

The author, after: "we could even move the micro plan document to
micro/docs/plans/", then: "or maybe it sould be under tiny/ ? like t-ix
is under m-ix? do a tiny/micro/... ? What do you think?"

The author, after the arguments for each: "ok let's do a top-level
micro/".

7. u-IX lives in a top-level `micro/`, and this plan in
   `micro/docs/plans/`.

The author, on the language: "imposing signatures for every toplevel
entities, which maybe can simplify some typechecking code? (and still
remain valid OCaml code)", and "we could change a few things here and
there to make our life easier".

8. u-ML stays the language, a subset of OCaml, with a signature on
   every toplevel definition and the other restrictions of
   `micro/docs/notes/notes_language_choice.md`, section 6. Stage 1's
   trial can reopen it.

The author, after stage 3: "let's keep it at 2500 LOC and revisit
later; let's move forward on the other parts."

9. micro-ml stays at about 2,500 lines, its recursive descent parser
   included, and stage 4 starts; option 4 of "After stage 3: the
   compiler's size" may come back later. Decision 3 holds for the
   other grammars, not for u-ML's (`notes_language_choice.md`,
   section 9).

The author, on cutting now or later: "maybe we should first move
forward with the current set of features and drop things only later
when we have the full view of the full micro-IX ?", then: "yes list
the candidates cuts as we go. Let's move forward".

10. No cut before the end of stage 7: "Candidate cuts" lists each
    candidate as the stages go, and the decision is taken with the
    whole system's count. The `.mli` files stay meanwhile, checked by
    OCaml on the host; whether micro-ml checks them is decided at the
    end of stage 4, before the drivers rely on `Cap`. Decided
    2026-12-08: micro-ml checks them (each `val` defined, as general;
    abstract types hidden), so that `Cap` protects on u-IX itself
    (2026-12-12: the files gone, by a constructor whose name ends in
    `_`, `plan_smaller_micro_ml.md`, part D);
    the check is a candidate cut like the rest.
11. The machine at 627 lines for 500 (25.4%, past the rule's 25%) is
    accepted, as micro-ml's size was (decision 9), and more candidate
    cuts are listed instead (2026-12-08): the author's `fun`,
    `function` and the loops' keywords, and the machine's text form.
12. The machine at 832 lines, with the screen and the keys (2026-12-08):
    kept as it is for now, its budget revisited with the whole
    system's count.

The author (2026-12-19), on `ls /bin` showing `cat : Cap.t -> ...`
where `www` shows `Cap.net`: "maybe instead of those Cap.t I should
see Cap.disk [...] For t-ix and m-ix we use a complex object system
where one can combine multiple caps together, but maybe for micro it's
less needed", then: "I like the read only cap idea, and Cap.clock. And
yes let's switch to Cap.disk if they only use the disk from Cap.t".

13. A function takes the capabilities it uses, each its own argument,
    not `Cap.t`, which stays for who hands them on (System, Console).
    There is no object type that combines them, as t-IX's
    `< Cap.open_in; Cap.stdout >`: u-IX has few devices, and a
    function that needs two takes two arguments. Two capabilities are
    new. `Cap.read` is the disk read only (`cat`, `ls`, `Edit.view`,
    the shell itself); who holds `Cap.disk` makes one with
    `Cap.read d`, as Plan 9 opens a file `OREAD`. `Cap.clock` reads
    u-IX's clock (`Thread.now`, `Utils.uptime`); waiting needs none.

The author, asked what enforces that code using the disk holds
`Cap.disk`, as mini-analyze's rules and OCaml's object types do in
m-IX and t-IX: "yes let's do it, and maybe let's document this new
capability "system" in the micro README".

14. Two rules join `kernel/analyze.dl`'s four. Rule 5: a driver's
    function that reaches its device takes a capability. Rule 6: a
    function takes only the capabilities it uses (it reaches a
    function of a device's unit that asks for it); `Cap.t` is not
    checked. `tests/analyze/` breaks each (`Evil.peek_init`, and
    `driver/Disk.ml` in place of the kernel's). `micro/README.md`,
    "Capabilities", describes the whole system.
