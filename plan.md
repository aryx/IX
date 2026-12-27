# What is next, system by system

This page was rewritten on 2026-12-24 (and updated on 2026-12-26),
from the Status sections of the open plans. It is a snapshot to choose
from, not an order of work: each item points to the plan or note that
holds its details, and those are the ones to keep up to date. When the
picture changes a lot, rewrite this page and change its date.

The direction behind it is the author's, from 2026-12-06: the
compilers are fast enough, so the literate documentation of t-IX and
m-IX comes first. Speed work is still worth it in two places only:
make self, and the web versions of mini-qemu and tiny-machine. The
web pages' JITs were done on 2026-12-22 and 23, so make self is the
one left.

Since 2026-12-24, `make loc` counts the applications in each system,
and the budgets are 250,000 lines for m-IX, 50,000 for t-IX and
10,000 for u-IX. The games are apart in all three systems: `games/`,
`tiny/TinyGames/` and `micro/games/`.

## The largest piece left: the literate books

Nothing else on this page is as large, or as close to what the author
asked for. Each system has its own state:

- **u-IX**'s book, [uIX.nw](micro/docs/literate/uIX.nw), is written:
  every chapter of its plan
  ([plan_uix_nw.md](micro/docs/plans/plan_uix_nw.md)), 507 pages. The
  author's review of Parts II to VII is next.
- **t-IX** has a plan with its table of contents,
  [plan_tix_nw.md](tiny/docs/plans/plan_tix_nw.md): one book too, of
  about 1,600 pages. Its pilot, the chapters Shell and Build System, is
  written and reviewed. The next chapters are those of the
  programs already tidied, then each program is tidied before its
  chapter.
- **m-IX** has no `.nw` file yet.

## t-IX (tiny/)

1. **The literate book, `tIX.nw`** (above).
2. **The tidy pass** ([notes_tidying.md](docs/notes/notes_tidying.md), section 10,
   as of 2026-12-09). TinyUtilities' comment pass is still to do.
   TinyVCS has four candidates the author has not decided on yet. The
   next modules are TinyEditorLine or TinyDatabase.
3. **Smaller open plans.**
   [plan_tiny_generalize.md](tiny/docs/plans/plan_tiny_generalize.md)
   has been started.
   [plan_tiny_twists.md](tiny/docs/plans/plan_tiny_twists.md) has
   not. Threads in t-IX were raised by u-IX's plan, but no t-IX plan
   for them exists yet.
4. **What the desktop left**
   ([done/plan_tiny_desktop.md](tiny/docs/plans/done/plan_tiny_desktop.md),
   section 7). Both items wait for the author's answer:
   - A short click can be lost while the machine is busy, because the
     kernel's mouse is a box that keeps only its last message. Plan 9's
     mouse keeps a queue of the buttons' changes. Should tiny-kernel's
     mouse, and tiny-windows' boxes, do the same?
   - `make run-window` could boot straight into the desktop, as t-IX's
     web page has done since 2026-12-26. The page types `desktop` at
     the shell's first prompt (`typed` in `TinyMachineWeb`), so sh
     needs no startup file. Should tiny-machine's window do the same?

## m-IX

1. **The speed of make self**
   ([plan_9pi_self_speed.md](docs/plans/plan_9pi_self_speed.md)). The
   baseline of 2026-12-23 is 38 minutes of mk on four cores under
   QEMU, the kernel's lock held 1,457 s of it. The small fixes now give
   only 2 to 8% each, so the plan's section "Past the small fixes"
   lists the decisions to reconsider. Its two measurements were made
   on 2026-12-24: 85% of the 2.39 GB read are files read again, and
   Kfs's cache already serves 99% of them, but a hit costs too much
   (1 KB blocks through Xv6fs, about 12 MB/s). The next step is a
   cache of files rather than of the card's blocks, in the kernel
   alone; the tools keep compiling one unit at a time.
2. **The analyses at scale**
   ([plan_analysis_scale.md](docs/plans/plan_analysis_scale.md)). This
   has been paused since 2026-11-04. Step 3, the derived library
   summaries, is next: first the differences in `-bugs`, then the rest
   of lib_core.
3. **Everything else** in `docs/plans/` is either a survey to choose
   from (the gaps, the applications, the systems DOS, L4 and Xen,
   riscv, wifi, the kernel's swap) or on hold. None of it is urgent.

## u-IX (micro/)

1. **The literate book, `uIX.nw`** (above).
2. **The remaining gaps**
   ([plan_micro_fundamentals.md](micro/docs/plans/plan_micro_fundamentals.md)).
   Gaps 1, 5, 6, 7 and 9 are fixed; 2, 3, 4, 8 and 10 to 16 are left.
   A new feature needs its lines found first (below).
3. **The budget.** u-IX is at about 10,400 lines, over its 10,000,
   since the applications count (Sheet, Paint, Music, Word, Slides,
   Time were added on 2026-12-24). A survey that day found no
   duplicated code; the only cuts that lose nothing were about 35
   lines of host code, which the author judged not worth it. The open
   choices: cut or shrink an application, raise the budget, or count
   `office/` apart.
4. **Two open questions on Calc.** Should `12 * +` stay as a difference
   from calc, or should it replace the operator as calc does? Should
   the layout's numbers in Calc's and Snake's `draw()` get names?

The tidy pass of `micro/` was finished on 2026-12-24, and
[plan_micro_ix.md](micro/docs/plans/done/plan_micro_ix.md) is done.

## A suggested order

First, go on with `uIX.nw`: the book's tools, then the pilot chapter.
u-IX is the smallest system, and what the pilot teaches will serve
`tIX.nw`, which comes after it.
