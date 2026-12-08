# Plan: t-IX's host driver, one Makefile, the Buildfiles for the rest

The author (2026-11-30), after T1 of plan_simpler_builds.md (make
check's sessions as files, TinyKernel/Makefile 554 lines to 419): "that
is progress, but tiny/TinyKernel/Makefile is still very long, more than
400 LOC", then: "I wonder how much could be moved in the
TinyKernel/Buildfile; the toplevel tiny/Buildfile is nice and clean
and works both for building from the host and from t-ix [...] the
tiny/Makefile contains mostly a driver to then call tiny-build and the
Buildfile, so again wonder if we can do that for TinyKernel/Makefile
too, and move many of the comments in TinyKernel/Makefile to the
Buildfile when relevant; but the responsibility of what goes in a
Buildfile and what goes in a Makefile must be clarified first", and
"let's do it, starting with 1".

**Status: done (2026-11-30), steps 1 to 4.** Left: shorter comments
(below).

## The division

Written at the top of tiny/Makefile, and referenced from tiny/Buildfile:

- **A Buildfile** (tiny/'s, TinyLibCore/'s, TinyKernel/'s) is what
  t-IX makes of itself: the same file on the host and in /src under
  t-IX, every recipe rc running t-IX's tools. The programs, the
  library, the kernel, boot.img, build install. Its comments say what
  t-IX is made of.
- **A Makefile** is what the host alone does: stage 0's tools (dune),
  the disks from build install's directory (tiny-mkfs), tiny-machine's
  runs (run, check, self), a copy of tiny/ for a build of its own (git,
  tar). Its comments say how the host drives t-IX.
- A file that the host makes for a Buildfile, a generated source,
  breaks the division: it becomes a source, or a Buildfile's rule.

TinyKernel/Buildfile was already on the right side, but for kfont.s.
Everything else in TinyKernel/Makefile needs the host (dune, tiny-mkfs,
tiny-machine, git, tar), so the work is in the Makefiles: fewer of
them, and their comments about the system moved to the Buildfiles.

## Steps

1. **kfont.s a source, by .incbin (done).** tiny-as reads gas's
   `.incbin "file"`, the path from the .s file's directory, as C's
   `#include "x"` (about 10 lines). TinyKernel/kfont.s is committed,
   its bytes fonts/plan9.font's; KGraphics_test.sh takes its fonts the
   same way. Gone: both Makefiles' rules (the printf, od and awk), the
   copy's `cp kfont.s`, src.img's `echo`, the Buildfiles' "taken as it
   is". The font is now chosen by kfont.s's .incbin line (old: `make
   FONT=`), the same on the host and in /src. kernel.img byte for byte
   the same; t-IX's own as, in /src, makes the host's kfont.o.
   Later replaced (2026-12-01): .incbin made tiny-as's parse and read
   take a function to read other files. TinyKernel/Buildfile's FONT is
   now made into kfontdata.s by utils' data2s (Plan 9's), which runs on
   the host and in /src alike, so tiny-as reads only its own file.
2. **MEMORY without a build of its own (done).** MEMORY changes only
   /boot/memory, in boot.img, yet MEMORY=segments copied tiny/ to
   _make-segments and built everything there, the Makefile giving
   MEMORY and MEMSIZE by the environment. MEMORY is now a Buildfile
   variable (partitions), given on tiny-build's command line
   (`build MEMORY=segments boot.img`, the same in /src): tiny-build's
   stamp has the recipe with the Buildfile's variables by their values,
   not the environment's, so a changed MEMORY makes boot.img alone
   again (2 s; back to partitions, the first image byte for byte).
   boot.img's recipe counts the file's size (`echo $MEMORY | wc -c`).
   Gone: _make-segments and _make-pages (and their .gitignore lines),
   MEMSIZE, O's choice. A MEMORY run and a default one now share their
   O, so they cannot run at once there (nothing did; O=dir if needed).
3. **The header's paragraphs about the system go (done).** "../Buildfile
   says what is built" (the kernel's parts, boot.img's format, build
   install) was the Buildfiles' own comments again: gone, for five
   lines that point to them. "../user/ has the programs' main files":
   what the Buildfile did not say (a user/ file is one line running
   its module's main by TinyLibSystem.main; a C program is its user/
   file) is now two lines of its programs' paragraph. _make/'s
   contents stay, the host's. TinyKernel/Makefile 397 lines to 382.
4. **One host driver (done).** TinyKernel/Makefile is gone; TinyKernel/
   holds its Buildfile alone, as TinyLibCore/ does. tiny/Makefile has
   its host part: make images (boot.img by the Buildfile, build install,
   the two disks, in tiny/_make), run and run-window, the release
   tiny-machine (OCaml 5's on four cores). tests/TinyKernel_tests/
   Makefile, beside the sessions, runs them (make, make check-name,
   RECORD=1) and self and self-quick, asking tiny/'s make for the
   images; make self in tiny/ forwards with the release machine. PATH,
   the tools by their paths and BUILD are written once (old: twice, with
   `tool`). The sessions' tiny-machine serves ../www, not ../tests/www,
   and says so on two pages: getwww.expected and wwwlink.cksum
   recorded again (their only difference). Followed: lite.sh (O=$X's
   images), the top Makefile (test-long's sessions, self-tix), the
   ./tiny-machine launcher (make -C tiny images), the manuals, the
   READMEs, the comments naming TinyKernel/Makefile. Measured: the two
   Makefiles 518 lines (199 not comments), against 527 before (145 and
   382): one directory and one Makefile fewer, not fewer lines; the
   comments came along whole.

Measured before step 1: TinyKernel/Makefile 419 lines (229 of
comments), tiny/Makefile 135. Expected after step 4: tiny/Makefile
about 250, the tests' Makefile about 150, TinyKernel/Makefile gone.
Also considered, apart: one tiny-machine instead of three (dev,
_build_release, OCaml 5's _build5), if TinyMachine's parts were
modules of its executable rather than libraries (dune's dev profile
compiles a library -opaque, which is why the release build is 20%
faster); and shorter comments (history the plans and commits keep).
