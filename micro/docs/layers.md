# The price of each layer: what u-IX does without

u-IX aims at a fifth of t-IX's size by removing whole layers instead
of shrinking each part (see `../README.md`). This file keeps the
account of those layers. For each one: what it costs t-IX in lines,
what it buys t-IX and m-IX, and what u-IX does instead, with what that
costs u-IX in turn.

The numbers are `scripts/stats/loc.py -t` on 2026-12-08: a program's
`.ml` and `.mli`, comments included, without the `.mli`'s header
comment. When a row is only part of a program, the number is that
part's `.ml` files alone, and the row says so. t-IX in all:

    36,741 lines:  25,609 code, 7,814 comments, 3,318 blank

## Summary

| layer | what it costs t-IX | what u-IX has instead |
|---|---:|---|
| processes, system calls, memory protection | about 2,600 | one address space; capabilities as types |
| a second language, C | about 2,900 | u-ML alone |
| a runtime in C | about 1,700 | the collector and loader in u-ML, over `Mem` |
| separate compilation and linking | 2,532 | modules linked by the loader, by name |
| a shell language | 1,016 | the u-ML toplevel |
| a window system as its own program | 1,468 | panes inside the one program |
| debugging from outside a process | 1,159 | values inspected from the toplevel |
| a machine like a real one | 3,302 | a stack machine made for u-ML |
| a program for each use of text | 1,487 and more | one document model |
| the network | about 550 | IP, TCP, UDP and DNS in u-ML (`kernel/net/`), a device of packets |
| a browser, a database | 3,171 | a page read as a document (`browser/`); no database |

These rows overlap a little, and some of what t-IX spends here u-IX
spends differently (u-IX's collector is still a collector). So they
are not meant to add up exactly to the difference between 36,741 and
7,000.

## Program by program

The same account from the other side: each of t-IX's programs (its
`.texe` files, which m-IX's programs have a twin of), and what u-IX
has in its place. Most are gone with a layer, the section that says
so given; few are ported.

| t-IX program | u-IX | where |
|---|---|---|
| ml | micro-ml | `compiler/` |
| cc | nothing: no C | a second language |
| as, lk, ar, build | modules the loader links | separate compilation |
| rc, sh | the u-ML toplevel | a shell language |
| utils: cat, ls, wc... | functions applied at the toplevel | `tools/Utils` |
| windows | panes | a window system |
| debug, prof, trace | values inspected from the toplevel | debugging |
| emacs, ed | the text panes, edited where they are shown | `editor/Edit` |
| troff, office | one document model, and a sheet in its own file; slides as a document's sections | `ui/Markdown`, `office/Word`, `office/Sheet`, `office/Slides`; a program for each use of text |
| calc | the calculator | `apps/Calc` |
| tetris | a snake | `games/Snake` |
| vcs | snapshots of the disk's files, the unchanged kept once | `tools/Vcs`; hashes, branches, merges, diffs of lines |
| paint, draw | shapes, not pixels: strokes, polygons, boxes, arrows and texts, Graphics' Polygon, Line and Text | `office/Paint`; the picture is not saved |
| play | tunes written as text, synthesized, on a speaker of one stream | `apps/Music`; WAV files, the kernel's voices mixed |
| orrery | nothing: no float | |
| www | pages read as documents | `browser/Web`; a browser |
| get, ping | functions applied at the toplevel | `tools/NetUtils`; the network |
| db, put, httpd | nothing | a database; the network |
| bigmem, mltests, square, temp | t-IX's tests: `tests/` | |

## Processes, system calls, memory protection

**t-IX:** TinyKernel's KCalls, KScheduler, KProcs and KMemory (1,765
lines of `.ml`), the system call stubs on the user's side
(`runtime/c/sys.s`, 221; part of `runtime/ml/mlsys.c`), and the trap
entry (`TinyKernel/machine/kentry.s`, 280, shared with the interrupts).

**What it buys:** a program that crashes or loops forever does not
take the others down; programs in C and in ML share one machine
without trusting each other; a program is a file one runs, waits for
and kills; pipes join them.

**u-IX instead:** modules in one address space, a central loop, and
threads that take turns (`kernel/Thread.ml`): a thread runs until it
yields or waits for a device, and nothing takes the machine from it. A command that raises an exception is stopped by the toplevel's
`try`, as an Oberon command that traps is abandoned. Memory is
protected by the types, and devices by capabilities: a module reaches
the disk only if it was handed a `Cap.disk`, or a `Cap.read` to read it
only (README.md, "Capabilities"). Only the kernel's modules use `Mem`,
which gets around both.

**What it costs u-IX:** a command that loops forever holds the whole
system until ^C, or the machine's timer some seconds later, ends it by an
exception (`Trap`), where t-IX runs its other processes meanwhile. A module that
misuses `Mem` can break everything. Only one language can run, the one
whose types do the protecting.

## A second language, C

**t-IX:** tiny-cc (TinyC/, 2,174) and the C side of the runtime
(`runtime/c/`: libc, draw, `user.h`, `start.s`, `udivmod.s`, about 700
with `sys.s`).

**What it buys:** C is the language of real systems, and t-IX shows
it compiled by its own compiler; the runtime's hot spots are fast.

**u-IX instead:** u-ML for everything, including what C does in t-IX:
the collector, the loader and the drivers read and write memory
through `Mem`'s `peek` and `poke`, which the compiler turns into one
instruction each.

## A runtime in C

**t-IX:** `runtime/ml/ml.c` (1,345: the collector, Marshal, SHA-1,
Hashtbl, compare) and `runtime/ml/mlsys.c` (354). ix's
`docs/plans/plan_dsl.md` explains why they are in C: speed.

**u-IX instead:** a copying collector, Cheney's as t-IX's, of about 190
lines in u-ML (`kernel/image/Heap.ml`). `compare` and hashing are in u-ML
too; there is no Marshal. Slower, which u-IX accepts.

## Separate compilation and linking

**t-IX:** tiny-as (439), tiny-lk (534), TinyLibExecutable (504),
tiny-ar (91), tiny-build (964): 2,532 lines.

**What it buys:** objects from two languages put together; the
executable as the contract between the toolchain and the kernel; how
a real toolchain works, step by step, each step a file one can look
at.

**u-IX instead:** the compiler writes a module: its code, its
constants, the names it uses from other modules. The loader resolves
those names when it loads the module, as Oberon's Modules does (225
lines there). The order in which to compile follows from what each
module uses, so no build file is needed.

## A shell language

**t-IX:** tiny-rc (TinyShell, 1,016).

**What it buys:** the Unix way: small programs joined by pipes, text
as the common format, scripts.

**u-IX instead:** the u-ML toplevel. A command is an expression;
functions are composed by applying one to the other's result, not by
pipes. A script is a u-ML file, which `Utils.load` or `Edit.load` runs. What is lost: commands as separate
programs that know nothing of each other.

## A window system as its own program

**t-IX:** tiny-windows (645) and TinyLibGUI (823): 1,468 lines.

**What it buys:** programs that do not know each other share the
screen, each believing it has a screen of its own (Plan 9's rio).

**u-IX instead:** the screen cut into panes inside the one program,
as Oberon's into viewers; every pane shows a text or a document.

## Debugging from outside a process

**t-IX:** tiny-debug (673), tiny-prof (214), tiny-trace (272): 1,159.

**What it buys:** looking at a running program without changing it:
breakpoints, a profile, a trace. It needs processes and the kernel's
help.

**u-IX instead:** the toplevel looks at any module's values directly.
No debugger at first.

## A machine like a real one

**t-IX:** TinyMachine/ (2,820) and TinyLibMachine (482): 3,302.
Its CPU is ARM-like, with devices, and the machine runs under SDL, in
a browser, and on a socket.

**What it buys:** a compiler back end that looks like a real one;
assembly that resembles what one meets elsewhere.

**u-IX instead:** a stack machine of about 500 lines with its
devices, made for u-ML: the back end needs no register allocation.

## A program for each use of text

**t-IX:** the screen editor (TinyEditorScreen, 851), troff (636),
the office apps (TinyOffice/, 2,465).

**u-IX instead:** one document model, after STEPS' Frank: the
editor's buffer, the transcript of the toplevel, the help pages, a
small word processor.

## The network

**t-IX:** KNetwork (515 lines of `.ml`) and `runtime/c/net.c` (30).

**What it buys:** t-IX's programs dial other machines (IL, ICMP's
echo, UDP, names asked by DNS), the kernel runs the stack from its
timer while a process waits, and the protocol lives in one place for
the C and the ML programs.

**u-IX instead:** the whole stack in u-ML, in `kernel/net/` and `browser/` (932 lines by
`make loc`): IP, TCP with its retransmissions, UDP, DNS, HTTP and a
reader of HTML into the document model; one device of the machine
that sends and receives IP packets, with no Ethernet under them; and
the host's end of the wire (`machine/peer/Peer.ml`, not counted) that
relays TCP to the host's own connections. A thread that waits for a
packet runs the stack meanwhile, so `Web.wp` gets its page while the
window goes on.

**What it costs u-IX:** more than t-IX's KNetwork, since TCP and HTTP
are the price of reaching today's Internet, where t-IX speaks IL to
its own server. u-IX dials but serves nothing (`Tcp.listen` is the
peer's).

## A browser, a database

**t-IX:** TinyBrowser/ (2,332), TinyDatabase (839).

**What it buys:** a page drawn as it arrives, with its pictures and its
tables in columns; and data kept in tables, with indexes and queries.

**u-IX instead:** a page is turned into the document model's Markdown
(`browser/Html`, 221 lines) and shown in a pane as any text
(`browser/Web`, 124). A link is a phrase to click, so following one needs
nothing of the panes.

**What it costs u-IX:** no pictures, no columns, no address bar, and
nothing shown before the whole page is read. There is no database.

## What u-IX keeps, made different

- **Types.** u-ML keeps Hindley-Milner, with a signature on every
  toplevel definition of the `.ml`. It leaves out the check that a `match` covers every case,
  which t-IX and m-IX keep: a case that is missing fails at run time,
  with an exception that names the file and line.
- **A collector**, in u-ML instead of C.
- **Files**, flat or with one level of directories.
- **A compiler that compiles itself**, as tiny-ml does.

## What u-IX taught

Each stage of `plans/done/plan_micro_ix.md` adds here what it showed about
t-IX or m-IX: a layer whose cost turned out to be worth it, one that
was cheaper or dearer than it looked, or something to take back into
t-IX.

**The front of an ML compiler does not shrink** (stages 1 to 3). A
stack machine made for the language removes t-IX's assembler, linker
and object files, and micro-ml's back end is about TinyML's Compile
without its Machine. But the lexer, the parser and the type checker
came out at TinyML's size (2,489 lines against TinyML's 2,800 with its
machine), even with the check of a match's cases left out: they are
the price of ML's syntax and of its types, not of t-IX's layers. The
parsing library that was to make them small did not fit a language
without operators of its own (`notes/notes_language_choice.md`,
section 9).

**Types pay for themselves at run time too.** With them, `=` and `<`
on ints are one instruction; without them, a call to the polymorphic
`compare`. On the corpus's loops that is 3x.

**A compiler compiling itself finds what its machine is**
(stage 4). micro-ml was written and tested on the host, where OCaml's
ints have 63 bits; on micro-machine they have 31, and the first image
it made of itself differed from the host's in bit 31 of its large
ints and of its strings' bytes. t-IX met the same in tiny-ml (an int beyond 31 bits refused):
self-hosting is the test that the language a compiler is written in
is the one it compiles, not the host's.

**A collector in the language it collects** (stage 4). t-IX's
collector is C, in the runtime; u-IX's is u-ML, about 300 lines with
its interface, and the language made it harder: u-ML allocates where
it does not say so (a call with two arguments of a function not known
makes a closure), and
the collector must not allocate, nor keep its variables in the heap
it moves. So it is written with one argument per function, loops, and
words read and written by address, like C without its locals or its
globals. That is what t-IX's second language buys: code below the
allocator written in a language that does not allocate.

**A loader is a compiler kept running** (stage 4). Without object
files, separate compilation and a linker (t-IX's TinyLinker), loading
a module is compiling it with the tables of the modules loaded before:
names are resolved where they are compiled. Oberon's loader read
object files; Lisp machines and Smalltalk did what u-IX does.

**To take back into t-IX:** `type t = bytes` in TinyLibCore's Bytes
(tiny-ml refuses `Bytes.t`), and the stdlib names tiny-ml lacks that
u-ML's code reached for (`List.split`, `Bytes.fill`,
`Array.fold_left`, `read_line`).

**The network is the protocols, not the kernel** (the network,
2026-12-15). Of u-IX's 932 lines of network, TCP is 428 and IP 173,
and the part that is a kernel's, the driver (`Net`), is about 100:
a device that moves packets, and a loop that polls it. t-IX's
KNetwork spends its lines on the kernel's side instead (descriptors,
the timer, a process woken), and speaks IL to its own server, a
protocol simpler than TCP. Reaching the real Internet is what
costs, whichever the system: a TCP worth the name, then HTTP, then
HTML. Asking names by DNS over UDP rather than by a question to the
host's own service cost about 100 lines (UDP 70, DNS 75, the host's
side apart), and made the stack the one a real machine has.

**Threads need no machine of their own** (threads, 2026-12-16). A
thread is a stack, and a switch is sp, fp and the innermost exception
handler changed: micro-ml gives it as one external of eleven
instructions (`Mem.switch`), with nothing new in the machine. The
collector scans each thread's stack from its sp, which only it knew
how to find; and the table of the stacks had to live where both the
image's collector and the loaded Thread could reach it, since the boot
loads the kernel's modules again but not the collector. The threads do
not use the machine's timer, which only ends one that runs too long: the
time is the sum of the threads' waits that ended
with nothing: they come one after the other, so it follows the time
while u-IX waits, and is exact under recorded events. Plan 9's
libthread, in small, is about 150 lines without its channels, against t-IX's
processes and scheduler (1,765 lines with the system calls): what the
processes buy that threads do not is a protection, which u-IX has from
its types.
