# tIX.nw: one literate book for the whole of t-IX

The author (2026-12-26): "maybe we should now do something similar for
t-IX! [...] Maybe t-IX can also fit in a single book (it would be far
bigger, but maybe it can still be less than 2000 pages)."

`tiny/docs/literate/tIX.nw` and `tIX_extra.nw`, both empty today, will
hold t-IX's code, and syncweb will keep them and the sources of `tiny/`
the same, as `uIX.nw` does for `micro/`
([plan_uix_nw.md](../../../micro/docs/plans/plan_uix_nw.md), whose
conventions for the chunks, the prose and the links hold here too).

**Status: the pilot is written (2026-12-27): the chapters Shell and
Build System, with all of TinyShell and TinyBuildSystem, and the tools
of the book. The author has reviewed them, and the next chapters follow:
Instructions and Object Files, Assembler, and Linker and Archiver are
written too (TinyLibMachine, TinyLibExecutable, TinyAssembler,
TinyLinker, TinyArchiver), The System Interface (TinyLibSystem and
its tinykernel/), Version Control (TinyVCS), and Utilities and Regular
Expressions (TinyUtilities, TinyLibRegex). So are the
Introduction and the Overview, with a command followed from the keyboard
to the disk.**

## Does it fit in one book? Yes: about 1,600 pages (my range is 1,500 to 1,800)
- t-IX is 41,475 lines by `make loc`, against 10,609 for u-IX. In raw
  lines, that is 39,300 of code and 12,200 of `.mli`, 7,000 of them
  header comments.
- I made the bare lpizer draft in a scratch copy: 822 pages for the ML
  and C code. u-IX's draft was 323 pages and its book is 507. The same
  growth gives about 1,300, plus about 290 for the `.mli` files.
- Not in that count: `steps/`, `examples/`, the tests, sam's editor, and
  tiny-machine's sdl, unix and web hosts.
- If it is too long to print, the PDF can be cut into two volumes at a
  part, still from one `tIX.nw`.

## Table of contents (lines of code, without the `.mli`)
Before the parts: Introduction; Overview (Plan 9's ideas kept, what is
dropped, one command followed from the shell to the disk).
- **I Foundations** (3,300): The Machine (tiny-cpu, the devices); The
  Core Library; The System Interface (`TinyLibSystem`)
- **II The Toolchain** (11,100): Instructions and Object Files;
  Assembler; Linker and Archiver; The C Compiler (front end, stack code,
  code generation); The C Runtime; The ML Compiler (lexing and parsing,
  typechecking, compilation, optimizations, code generation); The ML
  Runtime and its Collector
- **III The Kernel** (5,800): Overview; Traps and Assembly; Memory;
  Processes and Scheduling; System Calls; Files and Pipes; The File
  System; Devices; Graphics; Sound; Networking; Booting
- **IV The Programmer's Tools** (6,000): Shell; Utilities and Regular
  Expressions; Editor; Build System; Version Control; Debugger and
  Tracer; Profiler
- **V The Graphical Interface** (2,300): Drawing; Windows; Widgets; The
  Playground; The Desktop
- **VI Applications** (7,000): Web Browser; Network Programs; Database;
  Office; Typesetting; Small Applications and Games
- **VII Beyond the Basics** (1,300): t-IX Builds Itself; The JIT;
  Several Cores; t-IX on m-IX and on the Web; Conclusion
- **Appendices**: Debugging and Tests; Error Management; The Host's Side
  (network peer, mkfs, fonts); Interfaces; Extra Code
  (for syncweb, printed only with `\allcodetrue`); Glossary; Indexes

## What differs from uIX.nw
- **Interfaces.** 32 files write `type t = [%mli]` (158 times), so those
  types are only in the `.mli`. A chapter shows each such type from the
  `.mli`. The signatures and headers go in an appendix, and the prose
  reuses what the headers teach.
- **C.** syncweb gives back all 272 ML, `.mli` and C files, once the
  tabs that lpizer drops in C are restored.
- **Assembly.** A comment in the 9 `.s` files is `;`, so tiny-as refused
  the marks. It now skips a line that starts with `/*s:`, `/*e:` or
  `/*x:` (the author: "let's skip those markers in tiny-as"). lpizer
  does not read assembly, so these files are cut into chunks by hand.
  syncweb was tried on `runtime/c/start.s` (`-lang C`): with its marks,
  it assembles to the same object.
- **Same names.** tiny-cc and tiny-ml each have a `Lexer`, `Parser`,
  `Tree`, `Types`, `Machine` and `Opti`, and syncweb stops on an
  ambiguous name. The index must put the program first:
  `TinyML.Lexer.token`.
- **Overlap with u-IX.** Each book stands alone. This one refers to
  `\book{uIX}` where the two designs differ.

## Steps
1. (done, but for C and assembly) Extend `docs/latex/mkcommon` to `.mli`, `.c`, `.h` and `.s`, with an
   index per program.
2. (done) Write the skeleton in `tIX.nw`, and share `literate.sh`'s
   check between the two books.
3. Pilot of two chapters, Shell (`TinyShell`) and Build System
   (`TinyBuildSystem`), which the author reviews. The plan was the file
   system and the traps, but the author (2026-12-27): "there are lots of
   files in t-IX that didn't go through the tidy process, so better to
   take as a pilot a program that went through already [...] then we can
   add gradually the programs that were tidy, and then tidy more
   programs, and add those programs to the book gradually."
   The author on the pilot (2026-12-27): "the pilot looks good", with
   two changes, made in both chapters and to follow in the next ones:
   - `main()` comes right after the data structures, "so the reader has
     in his head an overview of the whole thing, and then detail the
     different parts of the pipeline". Its section ends with the plan of
     the sections that follow.
   - `[<TinyShell.run()>]` for the code named in the text, wherever it
     is defined. The full name, since a short one (`[<run()>]`) stops
     syncweb once two programs of the book have it.
   - Each chapter of a program begins with "a condensed intro", with
     "some of the structure of the 2 intro chapter of the principia
     book" (0.3 has it for both): a section Introduction (motivations
     and questions, the program of t-IX, the others, getting started,
     with an example really executed), then Overview (the principles,
     the pipeline, the interface, and a table of the code: section, main
     entities, lines). It refers to the principia book for more.
4. So a chapter is written once its program is tidied, not in the order
   of the book. The programs already tidied
   ([notes_tidying.md](../../../docs/notes/notes_tidying.md), section
   10) come first: TinyCPU, TinyLibMachine, TinyLibExecutable,
   TinyAssembler, TinyLinker, TinyArchiver, TinyLibSystem, TinyVCS,
   then TinyUtilities (both done). Then each
   program is tidied, and its chapter follows. One commit per
   chapter; a file gets its marks with its chapter.
5. For each part: `make test` and `make self-quick-tix`. In u-IX the
   marks added 20% of lines, and `/src` is on t-IX's disk too, so
   recorded counts and `make self`'s time may change. The pilot measures
   it.
- Time: u-IX's chapters took me about an hour and a half. t-IX has
  almost four times the code, so I expect 5 to 7 hours after the pilot.

## Still open
1. **The features of `plan_tiny_next.md`** (windows, source lines and
   name spaces, 1,650 lines) change the chapters of the programs they
   touch, so for these programs they come before the chapter.
2. **sam's editor and `steps/`.** `make loc` does not count them. I
   recommend leaving sam out, and describing `steps/` in the kernel's
   overview without its code.
3. **The JIT** (1,157 lines, for arm32 and JavaScript). uIX.nw only
   describes its own. I recommend showing the arm32 one here.
