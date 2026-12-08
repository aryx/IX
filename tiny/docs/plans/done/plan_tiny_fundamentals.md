# Fundamental features missing from t-IX's programs

The author (2026-12-05): "we should avoid skipping fundamental things
for each program in m-ix and t-ix". And on tiny-ml: "tiny-ml has the
tiny spirit and could use some twist: and use its free spirit",
"(although we must remain compatible somewhere with ocaml, which can
also limit the freedom)".

A tiny program drops what is inessential to its kind, and may do things
its own way, but not without its core. This plan is a survey of the
core features t-IX's programs skip, made by reading the code and the
headers (four agents, 2026-12-05, together with m-ix's; nothing built
or run, so each gap is to be confirmed by a test before its fix).
m-ix's half is `docs/plans/done/plan_fundamentals.md`.

**Status: done (2026-12-08): the four clearly fundamental ones
(below), and the bounds check of the Debatable list. Left: the rest of
the Debatable list, each a decision not taken (notes beyond ^C,
tiny-cc's warnings, tiny-vcs' old versions, tiny-shell's `if not`,
forms, source lines, troff's flow, utilities, a stale comment).**

First, candidates. Done the same day, before the survey, three of
tiny-ml's ocaml-light quirks that plan_tiny_self_hosting.md had left
"with a decision about both": `/` and `mod` raise `Division_by_zero`
(TinyLibCore's Stdlib, the machine's divide gave 0); an index out of
bounds raises `Invalid_argument "index out of bounds"` (the runtime's
check jumps to the start's `ml_bound_error`; it was a fatal error);
stdout's buffer flushed before an uncaught exception is said (it was
lost). Proposed with them: `plan_bug_analyses.md`'s A16, a division by
a value that may be 0 (`-exn` says `Division_by_zero` for each of the
30 programs that divide, exn_tiny.txt).

**Done (2026-12-05):** 1 and 2 (the author: "pretty fundamental to
have sound compilers"). tiny-cc checks a call's argument count against
its prototype, with 5c's messages; tiny-ml checks a unit's .mli against
its .ml (Types.conforms()). t-IX had no mismatch for either (rebuilt
from nothing: 142 units, 12 C files): dune's OCaml checks its .mli
already, and its C is small. Then 3 and 4 (the author: "let's do
that"): ^C stops tiny-shell's loops (tiny-kernel's call 29,
interrupted, so that rc lives on; on the host its SIGINT handler), and
tiny-emacs' undo (C-x u, C-_). All four done.

## Fundamentals put back since t-IX's first version

The author (2026-12-05): "resize in windows was also fundamental, and
also ellipse in draw", "and was not part of the original t-ix
version; we added those features in the last few weeks". This plan is
the latest round of a question asked of t-IX since October; the
features the earlier rounds put back, which a next survey should not
propose again:

- **plan_tiny_gaps.md** (done 2026-10-08): what a person does with each
  program. tiny-shell's interactive prompt ("part of the essence of a
  shell, to be interactive"), tiny-editor reading its commands as they
  are typed, and its undo (sam's `u`), tiny-pi's input, tiny-cc's
  errors with their lines; then tiny-ml's records and arrays, and kill
  and ^C in tiny-kernel.
- **tiny-kernel's processes seen and ended from the shell** (2026-10-28,
  2026-10-29): /dev/ps, and ps and kill in tiny-utils; no zombies, a
  process freed whole when it ends, as in Plan 9.
- **Ellipses** (plan_tiny_ellipse.md, done 2026-11-17; the author:
  "right now t-ix can not draw circles or ellipses? Does it mean it can
  make games like tetris but not other games like spacewar?"): the
  kernel's `e` and `E`, TinyLibDraw, tiny-windows, the C runtime, the
  playground's `Ellipse` and `Disc`, TinyLibGUI, tiny-office's oval,
  tiny-troff's printouts, the orrery.
- **A window resized** (2026-11-18, a655aa11; the author: "resizing a
  windows seems pretty fundamental feature of windowing system, moving
  windows too"): tiny-windows' Resize, its program told the new size
  (Move was there). The same day, tiny-office's shapes resized by their
  corner, and arrows that follow the shapes they are on.
- **tiny-ml's exhaustiveness** (2026-11-18, 4b4794ea; the author: "It's
  a pretty fundamental check and a big pro for ML"): a match that
  misses a case and a case never used are errors (Maranget's
  usefulness), mini-ml's since 2026-12-05.
- **This plan's own** (2026-12-05): tiny-ml's Division_by_zero,
  Invalid_argument on a bad index, stdout flushed before an uncaught
  exception; the .mli checked against the .ml; tiny-cc's calls checked
  against their prototypes; ^C stopping tiny-shell's loops; tiny-emacs'
  undo.

Kept as twists, not gaps: tiny-ml's compiled interfaces (M.tmi) and
its link that leaves out what nothing reaches.

## Clearly fundamental

1. **(done)** **tiny-cc: a call's arguments are not checked against the
   prototype.** `call_args` (TinyC/Parser.ml) converts each argument
   to its parameter's type with `List.nth_opt` and never compares the
   counts; the variadic flag is ignored. `int f(int, int); f(1);` and
   `f(1, 2, 3)` compile without a word. Checking calls is what ANSI's
   prototypes are for; mini-cc says "too many function arguments"
   (languages/c/Check.ml). About 5-10 lines.
2. **(done)** **tiny-ml: a unit's .ml is not checked against its .mli.**
   `write_interface` (TinyML.ml) puts the .mli's val types in M.tmi in
   place of the inferred ones, unchecked: an .mli saying `val f : int
   -> string` over an `f` returning an int is accepted, and the units
   that use f misuse the value at run time; a val the .ml lacks shows
   up only in a client, as "unbound". The boundary of separate
   compilation's type safety. mini-ml checks it (Typing.unit_, "its
   interface's type isn't an instance of"). About 20-30 lines (an
   instance check by unify on a copy, a missing val's error).
3. **(done)** **tiny-shell: Ctrl-C cannot stop a loop.** `interactive()` ignores
   the interrupt for the shell ("An interrupt is only for the program
   running"), and `while` and `for` never look at a child's interrupt
   status: each ^C kills one child and the loop goes on, and a loop of
   builtins (`while() x=1`) cannot be stopped at all. mini-rc has it
   (shell/Eval.ml's `interrupted`). About 10-15 lines (a child ended by
   an interrupt raises back to the prompt; a pending flag for
   builtins).
4. **(done)** **tiny-emacs: no undo.** TinyEditorScreen.mli's "dropped:" names it
   (and its "exercises:" proposes it): a C-k on a block or a
   replace-string cannot be taken back. The tiny sam-like editor
   (TinyEditorLine) and mini-emacs have it. About 30-50 lines: the .mli
   notes that an earlier text shares all its lines but one, so a list
   of earlier states is cheap.

## Debatable

- **tiny-kernel: signals and notes**, but for ^C (the author: "C-c is
  the killer feature for signals/notes"). ^C stops tiny-shell's loops
  by a question polled, interrupted(), not by a handler: a handler run
  wherever the program is needs the kernel to save and resume it (the
  trap path, the machine's user state, both runtimes), and tiny-ml's
  heap could not take it in an allocation, so OCaml's runtime too only
  notes a signal and runs its handler at a poll. When a second case
  comes (an alarm, a window's hangup), Plan 9's notes, more general
  than Unix's signals (the author: "plan 9 notes are even more general
  than unix signals"): a note is a string, any program's own, with its
  data (a fault's address, where Unix added siginfo later); posted by a
  write to /proc/n/note, so over 9P and by the file's permissions,
  where Unix has kill(); queued, where two of a signal merge. Unix's
  part: each signal ignored, caught or blocked on its own, where Plan
  9's one handler compares strings. Here without handlers, polled:
  about 10 to 15 lines (KCalls.sys_interrupted()).
- **tiny-kernel:** users and permissions dropped (TinyKernel.mli); a
  reused partition not zeroed, so a new program can read a dead one's
  data (KMemory.mli: zeroing costs 35 million instructions an exec);
  `mem_address`'s `va + n` overflowed 31 bits and passed the bounds
  check: done (2026-12-06; the author: "yes, start with the
  bounds-check overflow test"). mltests' bounds() writes and reads
  0x3fffffff bytes at 0x3ffff000; the write was taken (the kernel's
  memory). KMemory.inside() compares `n <= limit - va`; then the read
  of an empty file gave 0 for any address (the bounce buffer checked
  the user's range only when bytes came back): KCalls.sys_rw() checks
  it first.
- **tiny-cc:** an incompatible conversion taken (`Tree.conv` makes a
  struct an int), int to pointer without a cast silent (5c warns),
  `return;` in an int function and `return e;` in a void one not said;
  an undeclared function taken as `int f()` (C89; 5c warns); a
  function redeclared with another prototype replacing the old. About
  10-15 lines for the conversions and returns.
- **tiny-vcs:** no way to get an old version back: `show` reads only
  the tip, `branch` starts only there; `diff` takes hashes. About
  10-20 lines (`show` and `branch` from a hash).
- **tiny-shell:** no `if not` (dropped); `c && a || b` runs b when a
  fails. About 10 lines.
- **tiny-www:** no forms (dropped; `s` and `?` search cover the common
  use; Mosaic had them from 1993).
- **tiny debug:** no source lines (tiny-cc and tiny-ml write no pc to
  line table): a machine-level debugger by design.
- **tiny-troff:** a text cannot flow onto the next page (a page of
  boxes). **tiny-office:** typing in a box cannot be undone apart from
  the box's edit. **TinyLibGUI:** a field's caret stays at the end.
- **t-IX's utilities:** no sed, tr, uniq, head (`sort -u` and `tail`
  cover some): how much of the system there is, rather than a program
  without its core.
- **Stale:** TinyLibGUI.mli says TinyWindows does not tell a program
  its size; TinyWindows.mli says each mouse message ends with it.

## Checked and present

Recorded so that the next survey knows the coverage. tiny-ml's types
with lines, exhaustiveness and unused cases, refutable lets, mutable
fields, tail calls; tiny-cc's undeclared variables, lvalues, pointers,
bad operands, "not a function", "no member", break outside a loop, a
constant division by zero; tiny-as's lines, ranges, unknown
instructions; tiny-lk's undefined labels, labels twice, alignment,
branches too far; tiny-ar; tiny-prof; tiny debug's breakpoints by
name, steps, backtrace, examine. tiny-kernel's protection (window,
segments, pages, copy-on-write), user pointers checked
(`KProcs.user`), a faulting process killed alone, kill, wait with a
status, preemption, a 16-slot limit, `fs_sync`, a disk that commits in
one block; tiny-machine's modes (csrr, csrw, eret, wfi illegal in
user), faults, devices out of user reach; KNetwork's checksums,
retransmission, order, close, giving up. tiny-shell's pipes,
redirections, `$status`, globbing, quoting, `&&` `||` `!`, `-e`;
tiny-utils' errors and statuses, `cp` on the same file, grep by
TinyLibRegex; the sam-like editor's undo, search, write errors, quit
warning; tiny-emacs' save errors, quit warning, incremental search,
kills joined; tiny-vcs' atomic commands, merge and pull refusing
uncommitted work, conflicts, undo; tiny-build's cycles, ambiguous
rules, stopping on a failure, rebuilding on contents and recipes;
TinyDatabase's atomic statements, duplicate keys. tiny-windows'
overlapping windows, focus, new, resize, move, delete, a window gone
with its pipes, bad draw messages dropped; tiny-www's back, links,
entities, UTF-8, pictures by budget, tables, a cut message; tiny-office's
save, reload, undo, refusal to quit unsaved; tiny-play's WAV.

## Order

The compilers' checks first, as mini-ml's were: 2, 1. Then 3 (a shell
a person cannot stop), 4 (lost work).
