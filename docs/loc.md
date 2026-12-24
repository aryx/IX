# The lines of ix, over time

ix's goal is a whole operating system and its tools in a number of
lines a reader can go through. This is the log of that number: what
`make loc` prints last, without the tests. Fewer lines for the same
functionality and the same clarity is progress; more, for something new,
is to be weighed.

- **m-ix**: the mini programs (the faithful twins: the toolchain, the
  machines, the kernel, mk, rc, ed, the database, git, the generators)
  and the libraries (`lib_*/`: ix's own, the stdlib, the C library).
  OCaml, C and assembly.
- **Not in either number, from 2026-10-10**: the header comments, a
  module's documentation at the top of its `.mli` (or of its `.ml`
  when it has no interface), where its idea, its history and its
  references are told (`docs/tags.md`). `make loc` prints m-ix,
  t-ix and u-ix with them and without them; the log's numbers are without. A
  number to keep small must not be a reason to teach less.
- **A tiny program's interface** (`tiny/TinyShell.mli`) counted in
  t-ix since 2026-10-28, as any other, its header comment taken off:
  `tiny/` has modules with real signatures now (78 interfaces). From
  2026-10-10 to then it was in no number, when the thirteen interfaces
  were a header comment and the types of `main` and of one function
  (the program its `.ml`), so t-ix's lines before that day are about
  2,600 lower.
- **Not in m-ix's lines**: the alternatives and the optional, which ix
  builds and runs the same without (`make loc` lists them last, each
  with its lines and its reason):
  - `compat/`: kept for a reference's exact output;
  - `opti/`, `ssa/`: optimizations behind a flag, an optimizing back end;
  - the kernel's (since 2026-10-04; in m-ix before): `kernels/step0-5/`,
    the steps mini-xv6 was built up by; the reference kernels' own
    files (ocaml-light's and gcc's start and C library); mini-9pi's
    pixels in C (`lib_graphics/c/`);
  - the games' software platform (2026-10-07 to 2026-10-22; counted
    again since, `lib_graphics/software/` from `e833ae2a`, then
    `lib_playground/platforms/software/`'s 100 lines).
- **t-ix**: the tiny programs (`tiny/`), each a file, with what a
  program has beside its file, in a directory of its name:
  `tiny/TinyC/` (tiny-cc -tm's C library), `tiny/TinyML/` (tiny-ml's
  runtime), `tiny/TinyKernel/` (tiny-kernel's start and programs). Not
  tiny-os (since 2026-10-09; in t-ix before): `tiny/tiny-os/`, the
  other kernels of tiny-machine, in C, as `kernels/xv6/` is not in
  m-ix; what tiny-kernel took from it (the C library, six programs)
  is in those directories, tiny-os's own a link.
- **u-ix**, from 2026-12-09: u-IX, `micro/` (`micro/README.md`), its
  directories but `micro/tests/`; `micro/trial/`, stage 1's trial, was
  removed that day. Without its header comments, as m-ix and t-ix.

The budget (the author's, 2026-10-08): **100,000 lines for m-ix** and
**20,000 for t-ix**. On that day m-ix is at 85,312 and t-ix at 16,079:
about 14,700 and 3,900 lines left. What is planned is weighed against
what is left, and past the budget something is trimmed or moved apart
before something new comes in.

Since 2026-10-09 m-ix's budget is **125,000 lines** (the author:
"let's move the budget to 125 000 LOC"), the day `apps/` (mini-office:
"an Office is also pretty fundamental in an OS for a user"),
`lib_gui/` and `lib_playground/` came to be counted, which put m-ix
at 101,052: about 23,900 left.

Since 2026-10-13 t-ix's budget is **25,000 lines** (the author: "let's
extend the t-ix budget to 25 000 (and I think m-ix is at 150 000)"),
the day TinyGUI and its two programs came in, which put t-ix at
20,418: about 4,600 left. m-ix's is 150,000 since 2026-10-10, and m-ix
at 146,618: about 3,400 left.

Since 2026-10-21 t-ix's budget is **30,000 lines** (the author: "it's
fine for now, we can put back the budget at 30 000"), the day t-ix's
code was rewrapped to 80 columns (the author: "going up to 100 just to
try to reduce the LOC to stay in budget is not ok"), which put t-ix at
26,302: about 3,700 left.

Since 2026-11-18 t-ix's budget is **35,000 lines** (the author: "let's
stop here and settle for 35000 LOC for tiny"), t-ix at 34,052 once its
web page, its host on Linux, its examples and its tests' system calls
were put apart: about 950 left. A reading of all of `tiny/` that day
found little said twice in its code: about 870 lines to gain without a
change of behaviour (400 of them comments an `.ml` repeats from its
`.mli`), then only by a change of structure or a feature less (the
author: "diminishing return and possibly make the code less easy to
understand").

On 2026-12-09 the budgets are **175,000 lines for m-ix**, **35,000 for
t-ix** and **7,000 for u-ix** (the author: "so we have the line count
that matter for the budget (175 000 mini, 35000 tiny, 7000 micro)"),
the day `make loc` first gave u-ix's lines and put the libraries in
m-ix's mini group: m-ix at 176,238, t-ix at 37,007, u-ix at 6,126.
u-ix's header comments are not counted, as m-ix's and t-ix's are not
(the author chose it that day; `micro/docs/plans/done/plan_micro_ix.md`
had them counted).

Since 2026-12-24 the budgets are **250,000 lines for m-ix**, **50,000
for t-ix** and **10,000 for u-ix**, each system a fifth of the one
before, and the apps and the games count in each (the author: "maybe
we should change make loc to count the apps and raise the budget to
10000, and then t-ix to 50 000, and then m-ix to 250 000; maybe it
would simplify things"). They had been apart since 2026-10-29, which
had made a line to draw for each new app (u-IX's Calc apart, its Shell
counted). With them: m-ix at 218,956, t-ix at 41,271, u-ix at 9,331.
The same day the games went apart again, in all three systems (the
author: "ok let's not count games in make loc (same for tiny and
mini)"): `games/`, `tiny/TinyGames/` with tiny-kernel's `user/tetris.ml`
and `square.ml`, and `micro/games/`, so that a game can grow without
taking from a budget.
u-IX's games are in `micro/games/`, apart from `micro/apps/`, so that
they could be left out again alone.

The tables of README.md and tiny/README.md give each program's lines,
and since 2026-11-13 they count the same way as the numbers of this
log: all the lines of a program's files, comments and blank lines
included, but not its header comments. `make loc-readme`
(`scripts/stats/loc.py -r`) prints the lines of each row. Before that
day the tables counted in other ways, so their numbers went up that
day while the code stayed the same:

- tiny/README.md counted only the code lines, with no comments and no
  blank lines (tiny-ml was 2,860 lines, and is 3,800 counted the new
  way; tiny-kernel was 3,880, and is 5,720).
- README.md's m-IX table counted only the OCaml files, with their
  header comments (mini-ml was 8,400 lines without its runtime's C,
  and is 12,000 counted the new way).

The numbers in this log did not move: they were always counted this
way.

A line is added when a step lands that moves the numbers
(`scripts/stats/loc.py -l` prints it, for the commit it is run at),
with what moved them.

| date | commit | m-ix | compat/ (not in m-ix) | opti/ (not in m-ix) | the kernel's steps and references (not in m-ix) | t-ix | u-ix | what moved |
|---|---|---:|---:|---:|---:|---:|---:|---|
| 2026-10-02 | `579b564` | 80,559 | 2,452 | 1,548 | (in m-ix) | 15,964 | | the first entry. m-ix has just gained the C library (`lib_core/libc/`, 9,149 lines copied from goken, to trim), mini-lex and mini-yacc (1,246), and mini-ar; the stdlib is in it since 2026-10-01 (about 10,000 lines then, from ocaml-light) |
| 2026-10-02 | `fe18f11` (and step 3, the commit after) | 80,767 | 2,452 | 1,554 | (in m-ix) | 15,964 | | signal handlers in mini-ml's runtime and stdlib (+160), the rest of plan_mkfiles.md's steps 2 and 3 (the runtime's seeks, small changes in the stdlib); the mkfiles are not counted |
| 2026-10-04 | `93e0269` | 75,687 | 2,456 | 1,554 | 6,767 | 15,964 | | the kernel's steps, the reference kernels' own files and mini-9pi's pixels in C are counted apart (10,777 with compat/ and opti/: `make loc`'s last lines), and the steps' `libc.c` is one file (-1,179). Since the last entry m-ix also gained the Pi 4's and the Pi 1's kernels by ix's tools (their `l.s`, the mkfiles' `shim.c`), the runtime's callbacks and per-process stacks, mini-ld's raw images and system instructions |
| 2026-10-04 | `3b43f59` | 73,859 | 3,021 | 1,554 | 6,767 | 15,964 | | a day of trimming, the functionality the same: deriving for the compilers' four dumps (ppx_deriving's text, by mlpp in mini-ml: -284 for +35), `Set` and `Map` out of the stdlib (-506), `Format` to what ix uses and no `Fmt` (-389), `Either` and `Result` to their core (-247), `Asm.mli` and `database/Ast.mli` out (types said once), and moved to `compat/`: mini-cc's `-x` tree, the two disassemblers (objdump's text, 482). Also in: mini-xv6 and mini-9pi on the Pi 1 by ix (`kernel/lib/pi1/l.s`, 320) |
| 2026-10-04 | `1b3320e` | 69,038 | 3,030 | 1,528 | 6,767 | 15,964 | | the trimming, on: the stdlib to what is general and its comments shorter (an experiment), types said once in files of their own without a `.mli` (`Errors`, `P9`, `Tree`, `Arm64_isa` with the CPU's state, `Host_calls`, `Program`, `Bytecode`, `Ir`, `Ssa`), mini-cc's lexer by ocamllex, the C library's formatter and arm's vlongs ix's own (`lib_core/libc/ix/`: 940 lines for 3,634), and mlpp's `type t = [%mli]` in mini-mk and the MMUs (a pilot) |
| 2026-10-07 | after `b180cd1` | 84,340 | 2,956 | 1,479 | 6,592 | 15,852 | | three days of programs: mini-awk (2,437), dc, bc and hoc (2,317), sed, sort and other utilities, mini-9pi's filesystems and buses, mini-rio, the C library's Plan 9 files. Counted apart from now: the games' software platform (`lib_graphics/software/` and the playground's platform over it, 1,855), the other systems of `kernel/` and mini-smalltalk. Marshal in ML: 444 lines of C for 372 of ML (-130) |
| 2026-10-09 | after `f1222c2` | 83,967 | 2,956 | 1,492 | 5,971 | 17,880 | | t-ix's window system (plan_tiny_windows.md, done): TinyGraphics (270), TinyWindows (442) with TinyDraw (54), TinyPlayground (161) with TinyCalls and KRaw (55), TinyTetris (195); TinyKernel.ml 564 to 756 and TinyMachine.ml 415 to 598 for a screen, a mouse, a box, ready; tiny-kernel's C and assembly +330. 1,800 lines where the plan had 1,200. m-ix's number is the tree's that day, other sessions' work in it |
| 2026-10-09 | after `b998f87` | 101,052 | 2,956 | 1,492 | 5,971 | 17,880 | | counted from now: `apps/` (5,639: mini-office, the playground's TinyOffice, with its kits, parts and a sheet's formulas, plan_office.md; mini-colors), `lib_gui/` (3,480) and `lib_playground/` (7,219, its software platform apart as before): 16,338 lines that were there, apart or in no group; m-ix's budget 125,000, where it was 100,000 |
| 2026-10-09 | after `6742ccc` | 102,782 | 2,956 | 1,492 | 5,971 | 12,913 | | not counted from now: the `sdl/` and `tty/` directories, a program's hosts on Linux (about 300 lines of m-ix: mini-emacs's terminal, the playground's SDL platform), and `tiny/tiny-os/` (5,160 of t-ix: the other kernels of tiny-machine; t-ix's is tiny-kernel). What tiny-kernel took from tiny-os is t-ix's and moved: tiny-cc -tm's C library to `tiny/TinyC/libc/` (192), cat, echo, ls, wc, mkdir and rm to `tiny/TinyKernel/user/` (143), tiny-os's own links to them; tiny-ml's runtime is `tiny/TinyML/` (578). m-ix also has the day's programs, other sessions' |
| 2026-10-10 | `1021864` | 128,561 | 2,956 | 1,515 | 5,977 | 18,786 | | not counted from now: the header comments (`docs/tags.md`), 13,397 lines of m-ix's 141,958 in 1,168 files and 1,604 of t-ix's 20,390 in 101; a pilot of 30 of them written or extended (`lib_compression/`, `shell/`, `utilities/files/`, `utilities/calc/dc/`), 1,000 lines under a tag. m-ix also has the day's programs, other sessions' |
| 2026-10-10 | after `d219226` | 128,576 | 3,065 | 1,760 | 6,119 | 18,824 | | the header comments of the whole tree, written or extended (526 files, comments only): m-ix's 13,397 lines to 26,618 in 1,140 header comments, t-ix's 1,604 to 2,967 in 101, neither counted; 6,187 of m-ix's lines under a tag, in 716 paragraphs. m-ix's 15 lines and t-ix's 38 over the last entry are the day's programs, other sessions' |
| 2026-10-11 | after `f39145c` | 129,942 | 3,063 | 1,762 | 5,975 | 18,825 | | not counted from `137d482`: the tiny programs' interfaces (`tiny/X.mli`, thirteen since `d10592b`: a program's header comment, moved there from its `.ml`, and the types of `main` and of one function), in no row and in neither number; so t-ix's header comments read 1,248 lines in 101 where 2,967, the thirteen moved ones, about 1,730 lines, being counted nowhere. m-ix's header comments 26,948 lines in 1,151 (two rounds of their facts checked, `60e074e` and `f39145c`: comments only); 6,266 lines under a tag, in 722 paragraphs. m-ix's 1,366 lines over the last entry are the day's programs, other sessions' (mini-netscape's cookies and profile, the web kernel) |
| 2026-10-19 | after `d1799d6` | 153,554 | 3,066 | 1,762 | 6,359 | 18,527 | | t-ix: plan_tiny_self_hosting.md's steps 1 and 2: arm64 out (`TinyAssembler.ml`, `TinyCPUArm.ml`, `TinyLinker.ml`, tiny-cc's and tiny-ml's arm64 back ends: about 1,300 lines), then `tiny/TinyLibHost/` (7,100: its copy of `lib_core/`, runtime and C library; mini-mk builds the tools on `lib_core/` itself, dune on OCaml's stdlib). m-ix's number is the day's, what moved it since the last row not logged |
| 2026-10-21 | `6ef649ce` | 150,986 | 3,066 | 2,464 | 7,946 | 26,302 | | t-ix at 80 columns, 85 now and then (`21ded260`, layout only: about 2,800 lines past 85 columns, up to 381, rewrapped; t-ix 21,034 to 26,311), and what it prints within 80 too (`6ef649ce`); its budget 30,000, where it was 25,000 |
| 2026-10-22 | after `e833ae2a` | 155,246 | 3,066 | 2,464 | 7,338 | 27,304 | | counted from `e833ae2a`: lib_graphics' `software/`, `core/`, `geometry/` and `images/` (+3,200; the author: "yes the decoders should count, and as we currently optimize the playground, we might need more of lib_graphics to be counted"): every module of them is named by counted code, the decoders by the browser and the office, the rasterizers by `Shape_render_software`; "the software platform" apart is its own directory alone, 98 lines. Not counted: TLS 1.2 (`Tls12`, 386). The kernel's column is the steps, the reference build and the pixels in C, as its title says: since 2026-10-10 `-l` had taken web/ for the pixels in C (7,946 on 2026-10-21 was that). `tiny/TinyKernel/examples/` back in t-ix (70). The other 1,060 lines of m-ix since the last entry are the day's: mini-netscape's selection, clipboard and scrollbar, the page's fields edited, TLS 1.2's branches in `Tls13`, other sessions' |
| 2026-10-28 | after `fb1f36cd` | 162,192 | 3,068 | 4,175 | 7,355 | 32,070 | | counted from this day: the tiny programs' interfaces (78 `.mli`, 7,891 lines, 5,255 of them header comments, taken off), `tiny/` having modules with real signatures since `21da776f`; without them t-ix is 29,434 (the author: "I think we need to count the .mli for tiny/ now"); past its budget of 30,000, kept for now. m-ix 6,946 lines over the last entry, the days between |
| 2026-11-12 | after `fd343ddf` | 170,411 | 3,078 | 1,522 | 7,356 | 35,218 | | t-ix from 29,712 on 2026-11-05 (`958fd4c9`): counted from `f1ee4649` (2026-11-11), tiny-machine's assembly, named `.s` from `.tm` and so counted as m-ix's `*.s` are (+1,600 lines, no new code); the rest the week's own: TinyLibMachine, tiny-machine's instructions and assembly lines shared by tiny-as, tiny-cc and tiny-ml (+800), tiny-ml's types, Int32, -I and -L (+500), TinyLibCore's Fpath, channels and stdlib.a (+500), TinyLibSystem.mli's window calls (+500), `examples/` (+455), the disk and the second disk (+300). `make loc` had also counted the copies of tiny/ in untracked build directories (`tiny/TinyKernel/_make-claude/`: 124,688 lines for t-ix): `.gitignore`'s `_make*/` (old: `_make/`) (the author: "make loc seems to indicate tix is now at 35000 LOC without the header comments. What happened? I think it was 30000 LOC a few days ago") |
| 2026-11-13 | after `6c3c2568` | 170,416 | 3,078 | 6,124 | 7,356 | 34,143 | | TinyMachineSDL, the SDL window of tiny-machine on the host, is not counted from this day (257 lines with its header comment). TinyMachineWindow, the program that uses it, was already apart with the hosts on Linux, and TinyMachineSDL now goes with it. The other changes since the last row are other sessions' work. The READMEs' tables count from this day as this log does (see the paragraph above the table) |
| 2026-11-18 | after `4dc92711` | 172,616 | 3,078 | 6,124 | 7,368 | 34,154 | | not counted in t-ix from this day, 1,350 lines without their header comments (35,504 with them): tiny-machine's web page (`TinyMachineWeb.ml` and its `.mli`, 750 lines with the header comment), as m-ix's `web/`; `tiny/TinyLibSystem/unix/`, the tiny programs' system calls on Linux (286), as `sdl/` and `tty/`; `tiny/examples/` (457), as m-ix's `examples/` (the author, t-ix at 35,409 for a budget of 30,000, of what m-ix has apart and t-ix counted: "ok let's do 3, not counting the web, unix/ examples variants"). Each has its row in `tiny/`'s `make loc`. Still counted: `TinyLibSystem/teststub/` and `TinyKernel/fonts/Mkfont.ml`, not named |
| 2026-11-18 | after `0382d6c1` | 172,616 | 3,078 | 6,124 | 7,368 | 34,052 | | `tiny/TinyLibSystem/teststub/`, the system calls the tiny programs' tests run on (2 files, 111 lines, 98 without the header comments), is with the tests from this day, as a `tests/` or an `X_tests/` directory is (the author: "let's skip teststub/ too; we do not count tests or test infra code usually"); the 4 other lines less are other sessions' |
| 2026-12-05 | after `9a0485bc` | 175,258 | 3,078 | 6,124 | 7,406 | 36,126 | | t-ix +2,070 since `0382d6c1` (34,056 by today's `loc.py`), past 35,000 (the author: "up until recently t-ix was less than 35000 LOC ... It's now 36 126 LOC. What happened?"). More comments than code: code +832, comments +1,272 (+1,015 outside the header comments, which are taken off), blank +223; the comments of a `.mli`'s values count, `tiny/*.mli` being 538 lines of code and 3,556 of comments. By the commits' themes, with their comments: the `.mli` tidies, the interface telling the program's story in sentences (+690, 40 commits); tiny-windows, a window resized, `Cap.draw` and `Cap.mouse` (+474, 12); tiny-ml's `[%s]`, `[%mli]` and `[%view]` by a Pp pass, `let*`, `Mlinternal` (+419, 4); tiny-office's shapes picked, moved and resized and its ranges of cells (+312, 5); tiny-ld's `-map` and manifest, the `.texe` builds (+192, 24); 85 others (+713), none over 74 lines. Next: `type t = [%mli]` in t-ix, about 384 lines of types its `.ml` files repeat from their `.mli` |
| 2026-12-09 | after `adae3fe8f` | 176,238 | 3,571 | 6,134 | 7,406 | 37,007 | 6,126 | u-ix in the log from this day, its column empty before (`micro/`, its tests and header comments not counted). `micro/trial/`, stage 1's trial, removed (666 lines, never in a number). The libraries are in `make loc`'s mini group, the m-ix number unchanged. m-ix +980 and t-ix +881 since the last row are the work of those four days, not measured here |
| 2026-12-20 | after `d008ed8f` | 173,619 | 3,571 | 6,245 | 7,406 | 37,887 | 8,765 | One target counted for each system and program, the others apart (the author: "for sure tiny-machine can be compiled for the host (linux), but also for the web, possibly for m-ix, etc. we should count at least one", "ideally we do the same thing for make loc for other part of ix", "let's try to be consistent"). m-ix -1,574: Linux's system layer apart, its target being mini-9pi's (libc's `os/linux/` and `syscall/os/linux/`, mini-ml's Linux `Unix`, Linux's `Tcp` and `Udp`). t-ix -164: tiny-machine's front ends in folders (`d008ed8f`), Unix's counted, `plan9/` newly apart with `sdl/` and `web/`. u-ix +952: Unix's front ends counted (`machine/unix/`, `compiler/unix/`, `machine/host/`), `tiny/` and `web/` apart (D3 had all of them apart) |
| 2026-12-24 | `d376b7e8` and this change | 218,956 | 3,571 | 6,255 | 7,406 | 41,271 | 9,331 | counted from this day: the apps and the games, apart since 2026-10-29: `apps/` (22,046) and `games/` (22,526) in m-ix, `tiny/`'s TinyOffice, TinyPlay and TinyApp* (3,326) in t-ix, `micro/apps/`'s Calc and Paint and `micro/games/`'s Snake (about 480) in u-ix. The budgets 250,000, 50,000 and 10,000, where they were 175,000, 35,000 and 7,000 |
| 2026-12-24 | after `e6ba4991` | 196,430 | 3,571 | 6,255 | 7,406 | 40,901 | 9,837 | the games apart, in all three systems: `games/` (22,526) in m-ix, `tiny/TinyGames/` and tiny-kernel's glue for them (370) in t-ix, `micro/games/` (120) in u-ix. u-ix +626 since the row above: Sheet, Music and its speaker, Paint's tools, and other sessions' `net/` |
