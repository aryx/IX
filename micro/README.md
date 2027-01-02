# micro/

This directory holds u-IX, the third and smallest of ix's systems:

| system | directory | size | what it is |
|---|---|---:|---|
| m-IX | the rest of ix | about 197,000 lines (budget 250,000) | faithful twins of Plan 9's programs, and more |
| t-IX | `tiny/`, inside ix | about 41,500 lines (budget 50,000) | a free variant of m-IX: each program's idea, without compatibility |
| u-IX | `micro/`, beside t-IX | about 11,000 lines (budget 10,000) | a free variant of t-IX: whole layers removed |

u-IX is derived from t-IX but shares none of its code, so it has its
own directory beside `tiny/`, not inside it. Nor does it follow t-IX's
conventions for files (a program in one `TinyXxx.ml` of up to 1,000
lines): its unit is the module, with a short name.

From m-IX to t-IX, each program was made smaller and the architecture
stayed: a kernel and user programs, two languages, an assembler, a
linker, a shell. u-IX cannot get four times smaller the same way,
because each of those parts has a size it cannot go below. So u-IX
removes whole layers instead, as Wirth and Gutknecht's Oberon did. It
also takes some ideas from Kay's STEPS:

- **one language, u-ML**, a subset of OCaml: every file of `micro/`
  also compiles with OCaml and with tiny-ml, so whoever reads t-IX
  reads u-IX;
- **one address space**, no processes, no system calls: the kernel is
  a loader, a collector and a file system, all in u-ML;
- **protection by the language**: a device is reached only through a
  capability, a value of an abstract type that the boot hands out;
- **no assembler, no linker, no build system**: the compiler writes a
  module, and the loader links it by name when it loads it;
- **the u-ML toplevel is the shell**: a command is an expression, such
  as `Utils.ls env.read`, selected in any text and run; and a shell of
  Unix's form, `ls` or `cat notes | head 5` typed, is translated to
  such a phrase (`tools/Shell`), on the console and in a pane;
- **texts in panes** (Oberon's viewers), **one document model** for
  every text (STEPS' Frank), **one parsing library** for every grammar (STEPS'
  OMeta), **graphics as a short pipeline** (STEPS' Nile);
- **a stack machine** made for u-ML, emulated by `micro-machine`.

What comes from Oberon, from STEPS and from u-IX's other ancestors is
in `docs/notes/notes_lineage.md`.

The name says size, as mini and tiny do (u for the Greek mu). It does
not mean a microkernel: u-IX has no separate kernel at all.

## Capabilities

u-IX has one address space and no system calls, so nothing in the
machine stops a module from touching a device. The language does it
instead. Each device has a type in `kernel/Cap.ml`:

| capability | lets you |
|---|---|
| `Cap.disk` | read and write the files |
| `Cap.read` | read the files only |
| `Cap.screen` | draw on the screen |
| `Cap.input` | read the keys and the mouse |
| `Cap.net` | send and receive packets |
| `Cap.clock` | read the date (`Clock`, device 6) and u-IX's own clock (`Thread.now`) |
| `Cap.audio` | play samples on the speaker (`Speaker`, device 7) |

Every function of a driver takes its device's capability: `Disk.write`
takes a `Cap.disk`, `Disk.read` a `Cap.read`. So a function can reach
a device only if a capability was handed to it, and its type says
which: `ls /bin` in the shell shows `cat : Cap.read -> string ->
string` and `rm : Cap.disk -> string -> unit`. A capability costs
nothing at run time; its value is the int 0.

Four things make this hold:

- **Nobody can make a capability.** Each type has one constructor
  whose name ends in `_` (`type disk = Disk_`), and micro-ml lets no
  other module name such a value (`docs/language.md`, rule 8;
  `tests/errors/abstract/`). Only `Cap.boot()` makes them.
- **The boot hands them out.** Only Boot, Desktop and Console may call
  `Cap.boot()`, and only once: a second call fails, so a phrase cannot
  make them again (the image and the system each have a Cap of their
  own, the image's for Boot, the system's for Desktop or Console).
  They give the capabilities on as `env`, a `Cap.t` record with all of
  them. The toplevel gives a command the one its type asks for
  (`Types.capability`): clicking `Edit.save` runs `Edit.save
  env.disk`.
- **A capability can be narrowed, not widened.** Who holds `Cap.disk`
  gets a `Cap.read` with `Cap.read d`, as Plan 9 opens a file `OREAD`.
  Nothing turns a `Cap.read` back into a `Cap.disk`.
- **The ways around the types are checked.** `kernel/analyze.dl` has
  rules that mini-analyze checks (`tests/analyze.sh`, in `make test`):
  1. only `Mem` may declare the machine's memory primitives;
  2. only the kernel may use `Mem`;
  3. only a device's driver may call a device (`io_`);
  4. only the boot may call `Cap.boot`;
  5. a driver's function that reaches its device takes a capability,
     so no way to a device is left open;
  6. a function takes only the capabilities it uses: `cat` holding a
     `Cap.disk` but only reading is reported, since `Cap.read` is
     enough;
  7. only the library and three of the kernel's units (Toplevel,
     Thread, Boot) may use Stdlib's primitives that go around the
     types: `magic_`, a block's fields, its tag and size, a string's
     bytes unchecked;
  8. a function that gives its parameter as an index to a primitive
     that checks nothing compares it first;
  9. no check in those units compares a sum, which may overflow:
     `start > length s - n`, and not `start + n > length s`.

  `tests/analyze/` has modules that break each rule, and the test
  checks that each one is reported. Those rules run on the host, on
  u-IX's sources; on u-IX, micro-ml itself refuses to a phrase, and to
  a module loaded after the boot, what goes around the types: `Mem`,
  Stdlib's names that end in `_`, and `external` (`Types.resolve`,
  `tests/shell/lines`' last lines).

t-IX and m-IX do this with OCaml's object types: a function asks for
`< Cap.open_in; Cap.stdout; .. >`, any object with those methods, so
one value carries several capabilities. Their `capabilities.dl`
reports what a function holds but may not need
(`tiny/tests/checks/caps.txt`). u-IX has seven capabilities, so it needs
no such types: a function that needs two capabilities takes two
arguments.
`Cap.t` is the exception. It holds all seven, for the boot and for who
hands them on (Desktop, Console). A few clicked commands that use no
device (`Calc.view`, `Panes.close`) also take it, so that the
toplevel runs them on a click. Rule 6 does not check `Cap.t`.

The capabilities protect the devices, not the memory: `Mem` gets
around them, which is why rules 1 and 2 keep it in the kernel.

## Why write it

To see the whole system at once: one person can read all of it in a
week. And to look back at t-IX and m-IX: each layer u-IX removes
shows what that layer costs and what it buys. `docs/layers.md` keeps
that account. It starts from t-IX's measured sizes, and each stage of
the work adds to it what it taught. `docs/notes/notes_micro_spirit.md`
turns it into a test for a new part of u-IX: which layer it removes,
or which one it lives inside.

## Status

u-IX is written: the nine stages of its plan were done on 2026-12-24
([`docs/plans/done/plan_micro_ix.md`](docs/plans/done/plan_micro_ix.md),
with the budget of each part and the author's decisions). It boots
from its own disk to its panes, compiles itself, and runs its
applications, on the host and under t-IX:

- the language (`docs/language.md`), its compiler (`compiler/`) and its
  library (`lib/`); micro-ml compiles itself on the machine
  (`tests/self.sh`);
- the machine (`machine/`, `docs/machine.md`);
- the kernel (`kernel/`): the collector, the files, and the loader,
  which compiles the rest of the system from the disk at the boot
  (`tests/boot.sh`);
- the debugger (`debugger/`): the profiler, the heap's picture, live
  values and the trace of a function's calls, which read the machine as
  the kernel does;
- the panes and the texts (`ui/`, `system/`), where a phrase clicked in
  any text is run by the toplevel (`tests/screen.sh`). The help has a
  page for each layer, with its commands to click (`docs/pages/`);
- the applications: the utilities, a calculator, the versions of the
  files (`apps/`, `tools/`), a web browser (`browser/`, over `kernel/net/`), an office suite whose
  documents hold each other (`office/`), and games (`games/`).

What is left is in
[`docs/plans/plan_micro_fundamentals.md`](docs/plans/plan_micro_fundamentals.md):
the fundamental features that are still missing, and the budget.
[`docs/plans/plan_combinations.md`](docs/plans/plan_combinations.md)
lists features made of u-IX's parts, a few lines each.

u-IX builds itself in three stages, as t-IX and m-IX do. From
`micro/`, `make stage0` builds the host's micro-ml and micro-machine
(OCaml and dune), `make` builds u-IX's boot image with that micro-ml
(the boot compiles the rest of the system from the disk), and `make
self` has micro-ml compile itself on u-IX, to the same image. `make
run` runs u-IX with its shell on the console, `make run-window` in a
window (`make run-jit` and `make run-window-jit` by the machine's JIT,
on an arm host), `make test` runs u-IX's tests, `make check` checks its rules
and its types, and `make loc` counts its lines; the `Makefile` says
more.

## Reading it

Start with `docs/layers.md`, then the modules layer by layer, each
explained by the comment at its top:
the machine, `Mem` and the collector, the loader, the files, the
compiler, then the screen's modules and the toplevel. `docs/boot.md`
draws what the boot image holds, what it loads from the disk, and how
the loaded system reaches the image's toplevel. `docs/ui.md` draws how
the interface's modules fit: the panes, their views and texts, the
elements' callbacks, and Desktop's loop that gives each event to them.

`docs/literate/uIX.nw` is the book that explains all of this
(`mini-mk pdf` there makes it). A file it has contains syncweb's marks,
comments such as `(*s: function [[Heap.copy]] *)`: leave them as they
are when you change the code between them, then run `sync` in
`docs/literate/` to give the change to the book (its check is
`../tests/literate.sh micro uIX`).
