# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What ix is

A whole computer system in small OCaml programs, after Plan 9: kernels,
compilers, a shell, editors, a window system, a browser... Its goal is code
that one person can read and understand, so fewer and simpler lines win over
features and speed. It exists in three sizes:

| system | where | what it is |
|---|---|---|
| m-IX, `mini-xxx` | the top directories | faithful twins of Plan 9's programs, their output the same byte for byte |
| t-IX, `tiny-xxx` | `tiny/` | the idea of each program without the compatibility, one file `TinyXxx.ml` each |
| u-IX | `micro/` | the whole system again in about 10,000 lines, with whole layers removed: one language (u-ML), one address space, no processes, no linker |

t-IX does not depend on m-IX, and u-IX shares no code with t-IX. Read
`tiny/README.md` or `micro/README.md` before working in one of them: each has
its own conventions. `docs/README.md` indexes the plans, tutorials and notes
of each program, and `docs/projects.md` says who builds what, and what runs on
which machine.

## Commands

From the root. The programs are in `bin/`, a link into dune's build, which the
mkfiles and many tests need first in the PATH: `export PATH=$PWD/bin:$PATH`.

```bash
./configure             # once: checks the tools, installs the opam packages
make host               # everything, by OCaml and dune, into bin/
make                    # ix built by ix's own tools (stage 1), into _mk/7
make tix                # t-IX alone, by dune; make mix: m-IX alone
dune build ./shell      # one directory

make test               # the gate, before each commit: about 3 minutes
make test-tix           # one system's part of it (test-mix, test-uix)
make self-quick         # after a change to a toolchain, a kernel or an emulator
make test-all           # every suite, half an hour (tests/all.sh -l lists them)
make check              # mini-analyze's reports against their recordings
make loc                # the lines of code, against each system's budget

./mini-pi               # run m-IX, t-IX and u-IX, in a window
./tiny-machine
./micro-machine
```

One test alone (`grep '^ *job ' tests/lite.sh` lists what `make test` runs,
with the command of each):

```bash
dune build ./shell/tests && ./_build/default/shell/tests/Test.exe
./_build/default/shell/tests/Test.exe run -s glob   # its tests with this word
tiny/tests/TinyShell_test.sh                        # a tiny program's
micro/tests/shell.sh                                # one part of u-IX's
```

`docs/testing.md` says which test to run when. A job that `make test` skips
says what this machine lacks, and is not a failure.

## How it is built

ix compiles itself, and this constrains most changes. Stage 0 is dune with
OCaml; stage 1 is ix built by stage 0's tools; stage 2 is ix built by stage
1's, to the same bytes. So:

- **OCaml code compiles with several compilers**: OCaml 4.14 and 5.5 (dune),
  and mini-ml, a subset. `tiny/` code that runs on t-IX must also pass tiny-ml,
  which is smaller, and `micro/` code micro-ml, smaller still
  (`micro/docs/language.md`). dune accepts what these refuse, so check an edited
  file with them at once: `cd shell && MINI=mini- mini-mk` builds one directory
  with mini-ml.
- **C code compiles with mini-cc**: no gcc or clang extension.
- **Several build descriptions list the files**: a directory has a `dune` and a
  `mkfile`, `tiny/` and `micro/` also a `Buildfile`. When a unit of `tiny/`
  starts to use another one, its line in `tiny/.depend` needs it too.
- `lib_core/` is shared by all of m-IX. Its `commons/` is ix's own library,
  also used under dune; the rest is mini-ml's standard library and the C
  library, which dune does not build.
- What a build writes is in `_build*`, `_mk` and `_make*`, never in git.

## Conventions

- An `.ml` has an `.mli`, unless it only defines types. The `.mli` starts with
  the header comment that explains the module (`docs/tags.md`), and has no
  copyright. An `.ml` starts with two lines, the author and
  `Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.`
- Names are qualified, with a short alias if needed (`module P = ...`);
  `open Common` is the usual exception.
- Access to the system goes through capabilities: a program declares them in
  its `caps` type and passes them to `Cap.open_in`, `Cap.readdir`..., and never
  calls `Unix.openfile` directly. u-IX has its own, in `micro/kernel/Cap.ml`.
- Lines have at most 80 columns. Comments and documentation are in plain, full
  sentences, and need no `claude:` tag here.
- An optimization has an `opti:` comment with its gain, and `old:` keeps the
  simple code that it replaced. Do not remove these.
- The marks `(*s: ... *)`, `(*e: ... *)` and `(*x: ... *)` are syncweb's: leave
  them alone.

## Working here

- Several sessions may work in the same checkout. Commit by path
  (`git commit -- <paths>`), and never `git stash`, `reset` or `revert`.
- Commit or push only when the author asks, one commit per feature. The
  message is a short title, a blank line, then paragraphs.
- A plan (`docs/plans/`, `tiny/docs/plans/`, `micro/docs/plans/`) says its
  status at its top, and moves to `done/` when finished.

## The literate books

`micro/docs/literate/uIX.nw` and `tiny/docs/literate/tIX.nw` contain the code
of u-IX and t-IX with its explanation, and syncweb keeps each the same as the
sources. After changing code that is in a book, run `MKSHELL=mini-rc mini-mk sync`
in the directory of the book. `tests/literate.sh micro uIX` (or `tiny tIX`), from
the root, checks it, and
`mini-mk pdf`, with the same MKSHELL, builds the PDF.

The author's lines in a book (`%`, `\l`, `\t`, `\n`, `%pad:`) are never removed
or moved. The paragraphs need no `%claude:` tag. To continue the author's
review of uIX.nw (the `%yoann:` lines), follow Step 5 of
`micro/docs/plans/plan_uix_nw.md`.
