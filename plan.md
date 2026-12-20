# What is next, system by system

This page was written on 2026-12-19 (D1 updated 2026-12-20), from
the Status sections of the open plans and from where the tidy pass
stands. It is a snapshot to choose from, not an order of work: each
item points to the plan or note that holds its details, and those
are the ones to keep up to date. When the picture changes a lot,
rewrite this page and change its date.

The direction behind it is the author's, from 2026-12-06: the
compilers are fast enough, so the literate documentation of t-IX and
m-IX comes first. Speed work is still worth it in two places only:
make self, and the web versions of mini-qemu and tiny-machine.

## The largest piece left: the literate books

The planned literate document has not been started.
`tiny/docs/literate/tIX.nw` and `tIX_extra.nw` are empty files, created
on 2026-11-24, and m-IX has no `.nw` file yet. Nothing else on this
page is as large, or as close to what the author asked for.

## t-IX (tiny/)

1. **The literate book, `tIX.nw`** (above).
2. **t-IX under m-IX**
   ([plan_tiny_under_mini.md](tiny/docs/plans/plan_tiny_under_mini.md)).
   Step 0, the measurement, was done on 2026-12-18. D1, the arm32
   tiny-machine's 64 MB memory, was settled on 2026-12-20: the memory
   is now a Bigarray (commit 8bdb480d). The next decision, D4, is
   under way: on arm32 mini-ml's ints have 31 bits, so tiny-machine's
   registers lose bit 31, and Int32 registers are being tried. After
   it come the Plan 9 front end
   (`TinyMachinePlan9.ml`, about 300 lines), t-IX on mini-9pi's card,
   tiny-machine in a rio window, and last the whole stack, with u-IX
   inside t-IX inside m-IX.
3. **The tidy pass** ([notes_tidying.md](docs/notes/notes_tidying.md), section 10,
   as of 2026-12-09). TinyUtilities' comment pass is still to do.
   TinyVCS has four candidates the author has not decided on yet. The
   next modules are TinyEditorLine or TinyDatabase.
4. **Smaller open plans.**
   [plan_tiny_generalize.md](tiny/docs/plans/plan_tiny_generalize.md)
   has been started.
   [plan_tiny_twists.md](tiny/docs/plans/plan_tiny_twists.md) has
   not. Threads in t-IX were raised by u-IX's plan, but no t-IX plan
   for them exists yet.

## m-IX

1. **The speed of make self**
   ([plan_9pi_self_speed.md](docs/plans/plan_9pi_self_speed.md)). This
   is one of the two places where speed work is still wanted. The whole
   build takes 42 minutes on four cores under QEMU, and mini-9pi's
   kernel lock is held 1,559 s of it
   ([notes_kernel_lock.md](docs/notes/notes_kernel_lock.md)). Step 0's profile is
   done; the steps after it are proposed but none is made. The plan
   was last brought up to date on 2026-11-30.
2. **The m-IX half of t-IX under m-IX.** Decision D4 may ask mini-ml
   for 32-bit ints on arm, and the card that carries t-IX is m-IX's
   build.
3. **The analyses at scale**
   ([plan_analysis_scale.md](docs/plans/plan_analysis_scale.md)). This
   has been paused since 2026-11-04. Step 3, the derived library
   summaries, is next: first the differences in `-bugs`, then the rest
   of lib_core.
4. **Everything else** in `docs/plans/` is either a survey to choose
   from (the gaps, the applications, the systems DOS, L4 and Xen,
   riscv, wifi, the kernel's swap) or on hold. None of it is urgent.

## u-IX (micro/)

1. **The tidy pass**, in the order the author agreed on 2026-12-19
   ([notes_tidying.md](docs/notes/notes_tidying.md), "Where the pass stands in
   micro/"). The six programs of `apps/` are done. Next is `ui/`, from
   its smallest module up: Console, Edit, Syntax, Texts, Doc, Viewers,
   Frames, System. Then come `lib/`, `graphics/` and `kernel/`, then
   `net/` along its chain (Ip, Udp, Tcp, Dns, Http, Html), and last
   `compiler/` and `machine/`. `compiler/Compile.ml` has 1,351 lines,
   past the 700 that section 6 aims at, so it should be split, in a
   commit of its own that only moves code.
2. **The budget.** u-IX is at 7,798 lines of its 7,800, so a new
   feature needs a cut first.
3. **Two open questions on Calc.** Should `12 * +` stay as a difference
   from calc, or should it replace the operator as calc does? Should
   the layout's numbers in Calc's and Snake's `draw()` get names?
4. **After the pass, nothing is decided**
   ([plan_micro_ix.md](micro/docs/plans/plan_micro_ix.md),
   "Resuming the work"). The plan's candidates are a new profile of the
   boot, now that comparing strings is one instruction, and threads,
   which would belong to t-IX's plans.

## A suggested order

First, carry on with u-IX's tidy pass at `ui/Console`, since its order
is agreed and the work is under way. Then start `tIX.nw`, the one large
piece that has not begun.
