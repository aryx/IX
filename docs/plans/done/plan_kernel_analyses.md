# Plan: analyses of a kernel's own rules (`analyzers/`, mini-9pi, tiny-kernel)

The author (2026-12-06): "We can probably start to think of some special
analysis for the kernel, checking for special property to add to
mini-analyzer, just when checking mini-9pi or tiny-kernel; kernels have
specific invariants and checks that are important to have." Then, on the
list below: "excellent! Let's write a plan document for it and let's
start it".

The short answer: **a kernel has rules that no other program has: what
a user gives it is checked before it is used, a check cannot be fooled
by an overflow, an action comes after its permission's check, an
interrupt never sleeps, a lock is not held across a sleep, what a call
takes it gives back when it fails, and only the kernel's own error
leaves a system call. Each is an analysis of mini-analyze's -bugs,
over the facts it already has (points-to, the call graph, mini-ml's
SSA), given a small table of the kernel's own names: where a user's
values come from, what checks them, what locks, what sleeps. Each
kernel writes that table in its directory (`kernel.dl`), which
mini-analyze loads when it analyzes a program with units there: the
rules say nothing of any other program.** The first two, K1 and K2,
come from the bugs of 170fb02f and 70eac651 (the same day) and are
done first.

**Status: done (2026-12-07).** K0 and K1 done: `bugs/kernel.dl`,
the two kernels' tables, the history test of 170fb02f; on today's
kernels 5 reports, read below (one a hole, reproduced: KFS's file
offset). K2 done (2026-12-06): no report on today's kernels, a
removed check found. K3 done: one report, exec's missing x check (the
known gap). K4 done: one true report, the clock's interrupt answering
ARP over USB, which may sleep (bugs/ix.md). K5 done: a possible
deadlock, a 9P channel closed under the card's lock (bugs/ix.md). K6
done: channels left by a failed open, exec or pipe (bugs/ix.md). K7
done (2026-12-07), its first try not kept (31 reports, none true), then
with contexts under -exn: 10 sites, 8 true, a process ended while a
device's close fails stopping the machine (bugs/ix.md). tiny-kernel's
tables for K4, K5 and K7 (2026-12-07): no report; K5 has nothing to
name. Left: nothing of the plan's.

## Why a kernel is different

A program's bug hurts its user; a kernel's bug lets a user hurt every
other one. The kernel is the one program whose input is hostile by
definition: the registers of a system call are whatever a program put
there, and a program may be written to find the one value that a check
lets through. The classic papers are about exactly this:

- Engler, Chelf, Chou and Hallem, "Checking system rules using
  system-specific, programmer-written compiler extensions" (OSDI 2000):
  Linux's rules (a user pointer not dereferenced, an interrupt not
  sleeping, a lock released) as small checkers given the kernel's
  names. This plan is that idea in Datalog: the rules generic, the
  names the kernel's.
- Ashcraft and Engler, "Using programmer-written compiler extensions to
  catch security holes" (S&P 2002): a user's integer used as a length or
  an index without a check of its bounds, the taint followed across
  functions. K1 and K2.
- Johnson and Wagner, "Finding user/kernel pointer bugs with type
  inference" (USENIX Security 2004, CQual): a pointer's qualifier,
  user or kernel, inferred, a user one dereferenced an error.
- Linux's own `sparse` (`__user`, `__iomem`) and `smatch`, run on every
  patch; FreeBSD's and Linux's lock-order checkers at run time
  (WITNESS, lockdep), which K5 does statically.

ix's two kernels are written in ML, so the memory errors of C are
gone: what is left are their rules.

## The kernels' entry points

|                     | tiny-kernel (tiny/TinyKernel)              | mini-9pi (kernels/9pi)                      |
|---------------------|--------------------------------------------|---------------------------------------------|
| a user's values     | `KProcs.reg p k`, a register               | `Systab.call`'s array, the stack's words    |
| the checks          | `KMemory.mem_address`, `mem_pieces`, `mem_writable`; `KCalls.user`, `user_out` | `Fault.validaddr`; `Usermem.user_read`, `user_write`, `user_string` |
| the raw memory      | `KMachine.peek`, `poke`, `KRaw.row_copy`   | `Machine.Phys.read`, `write`; `Mmu.read`, `copyout` |
| the permission      | none (one user, no modes: TinyKernel.mli)  | `Kchan.permitted` (70eac651)                |
| the errors          | `Bad`, `No_room` (KCalls's handler)        | `Error` (Syscall's handler)                 |
| sleep, locks        | `block p` (a call tried again)             | `Proc.sleep`; `Lock.lock`, `ilock` (SMP)    |

## The steps

### K0. The kernel's table, and integers' flow

- **`kernel.dl`, in the kernel's directory** (tiny/TinyKernel,
  kernels/9pi): facts only, naming the kernel's functions, e.g.

      user_result('KProcs.reg').        % its result is the user's
      checks_range('KMemory.inside').   % ... checks a user's range
      user_array('Systab.call\'\'').      % mini-9pi: a stage's array

  mini-analyze -bugs loads every `kernel.dl` found in a directory of
  one of the program's own units, or above it up to the tree's top. A
  history test brings its own, beside its Before.ml.
- **`int_op(I, F, R, Op, A, B)`**, a fact of Closure_facts: at the site
  I, in F, R is A Op B, for an int's `+`, `-`, `<`, `<=`, `>`, `>=`.
  The points-to facts said only that `n + 1` is a `scalar`: a number's
  flow was not followed, nothing needed it. Said of OCaml's primitives
  (`%addint`), of tiny-ml's (`%add`), and of a call of `Stdlib.+`:
  TinyLibCore declares `( + )` a `val` in its .mli, an `external` in
  its .ml, so outside it a sum is a function's call (without that, the
  kernel read by its manifest had 18 int_op, all in Stdlib, and K1
  found nothing).
- **`user(V)`** in `bugs/kernel.dl`: V may hold a user's value, by
  `assign`, an argument to a parameter, a return to a call's result, and
  an int's `+` and `-`. Flow-insensitive, as points-to is: no order, no
  branch. A value stored in a record's field is not followed (a step
  later, by `assign_store_field` and points-to, if a report needs it).

### K1. A bounds check that an overflow fools (170fb02f)

    if va < 0 || va + n > sp.vsize then -1          (170fb02f^, KMemory)

`va` and `n` are both the user's: `va + n` past 2^30 is negative in
the Pi 1's 31-bit ints, and passes. The rule: a comparison one side of
which is a sum of two user values. `n <= limit - va` (the fix) is
quiet: its sum is not the user's. A sum of a user value and a constant
(`va + 4`) is not reported at first: only a user value near max_int
wraps there, which its own check (`va >= 0`, `va <= limit`) usually
excludes; to be decided on what the kernels show.

A sum of two values both given to a range's check of the table
(`checks_range('KMemory.inside')`) is quiet: after `inside va n l`, a
`va + n` cannot wrap. Without it, today's KMemory gave three such
reports (mem_address's and mem_pieces's text and data, pg_writable's
loop), all after `inside`.

- **History test** `analyzers/tests/bugs/170fb02f/`: Before.ml (the
  check as it was) reported, After.ml (`inside`, then a sum of its
  range) quiet, and reported again when its kernel.dl loses
  `checks_range`. On the kernel itself, KMemory.ml of 170fb02f^ given
  in place of today's: the 8 sums the fix changed, in its 5 functions,
  all reported.
- **On today's kernels** (bugs_tiny.txt, bugs_ix.txt), read by hand,
  none fixed:
  - **tiny-kernel, KFS.fs_write_in, `off + len`: a hole, larger than
    the overflow.** `sys_seek` takes any offset >= 0, and nothing bounds
    a file's size: `fs_slot i` has no case past the double indirect
    block (266 + 65,536 blocks), and an offset near 2^30 makes
    `off + d` negative, a negative block, `4 + i < 0`: `fs_set` writes a
    block number before the inode's buffer, in the kernel's memory.
    Reproduced (docs/plans/bugs/ix.md, tiny_kernel_far.sh): seek(fd,
    0x3ffffff0, 0) and a write of 32 bytes stop the machine (a disk
    block 16843009 read); at 68 MB, past the double indirect block,
    the write is taken, a file of 68 MB on a disk of 64.
  - tiny-kernel, KGraphics's `i + size`: false. `size` is
    `11 + arg 4`, and `arg` reads 16 bits of the message: at most
    about 131 KB, i below the write's length. Only intervals see it
    (plan_bug_analyses.md's A4, step 2).
  - tiny-kernel, KIO.write's `at + n`: false. `at` is at most the
    data's size, `n` was checked within the process's memory.
  - mini-9pi, `Fault.validaddr`'s `pg < addr + len`: true. A wrapped
    sum checks no page; `Usermem.user_read p addr n` then asks
    `Mmu.read` for n bytes, n near 2^30: refused, or an allocation that
    fails and panics the kernel (K7's question). Not run.
  - mini-9pi, `Fault.sync`'s (segflush) `a < va + len`: true but
    harmless: a wrapped sum flushes nothing.
  - Not reported: `Sysseg.overlap`'s `b + len`, its operands not
    followed to a system call's words (through a record, or a call the
    graph does not resolve: not looked at).

### K2. A user's address used without its check (done)

A user's address given to the machine's memory (tiny-kernel's `peek`,
`poke`, `row_copy`...; mini-9pi's `phys_read`, `phys_copy`...: C
externals, the table's `raw_address(P, K)`) that did not go through a
check whose result is the kernel's (`checked_result`:
`KMemory.mem_address`, `mem_pieces`). Done by data, not by order: the
check gives another value, the kernel's address, so the question is
which value reaches the memory, not whether a check came first. The
order (a check after the use, the dominators') was not needed for
anything the kernels show.

- **Facts**: `external_arg(I, F, P, K, V)`, a C external's arguments
  by position (Closure_facts).
- **An address's flow, `uaddr`**, not a number's (K1's `user`): through
  an assignment, a call, a return of the kernel's own functions (not a
  checker's), and a `+` (`sp.base + va` is still where the user said);
  not a `-`, not a library's function. Each restriction came from a
  false report on tiny-kernel: followed through `-`, a length checked
  made each offset in its range the user's (KFS's `a + d`); through
  `Stdlib.min`'s return, which every caller shares in a
  context-insensitive analysis, every `min` was the user's. 15 reports,
  none true, to 0.
- `trusts_caller`: KMemory's `mem_fetch`, `mem_store`..., which take an
  address their callers checked (KMemory.mli says so).
- **Test** `analyzers/tests/bugs/kernel_unchecked/` (no fix of ix's: a
  rule on its own): a register peeked, and the process's base plus it,
  both reported; the same through `mem_address`, quiet. On the kernel:
  KCalls.ml with one check removed (`peek (reg p 2 + (4 * i))` for
  `peek (user p ...)`, exec's arguments) is reported at that line.
- **On today's kernels**: nothing. mini-9pi reaches the memory only
  through its page tables (`page.pa + (a - pg)`), tiny-kernel through
  mem_address's results.
- Missed: an address made by `-` (`va - 4`), and one through a
  record's field or an array (as K1's).
- Not found: the second half of 170fb02f, the bounce buffer checked
  only when bytes came back: the device wrote into the kernel's bounce,
  not the user's memory; the missing check was a wrong answer (0 for
  any address), not a raw access. A rule for it would compare the
  error paths, not addresses.

### K3. An action after its check (70eac651, done)

The table's `guards('Kchan.open_', 'Kchan.permitted')`: a call of the
action in a function a system call reaches (`syscall_entry`:
`Systab.call`, by the call graph, a lambda reached where it is called),
on a path of the function's SSA from its entry that no call of the
check is on (pairs.dl's step, point_of, in_block). `kernel_own`: a
function whose opens are the kernel's own (`Sysfile.syspipe`'s two
ends).

- **History test** `analyzers/tests/bugs/70eac651/`: 70eac651^'s
  sysopen (`named name (fun () -> open_ c m)`) reported, the fix's
  (`permitted c m; open_ c m`) quiet; the check moved after the open
  (`let r = open_ c m in permitted c m; r`), tried in a copy, reported:
  the order is the SSA's.
- **A trap found on the way**: a unit mini-ml's lowering refuses has
  no SSA, and a rule over paths says nothing there ("no SSA" in -v's
  log). The test's After.ml first called Before's function with its own
  type, quiet for that reason; kernel_unchecked's (f6edc5fd) did the
  same. Both fixed, and mini-9pi's run has no "no SSA".
- **On today's mini-9pi**: one report, true. `Exec.ml:44` opens the
  program's file with no check: Plan 9's exec asks for the x bit,
  deferred in 70eac651 (ix's tools make programs 0666). Recorded in
  bugs_ix.txt as a known one.
- Not found: the check of the wrong object (70eac651's /env: checked
  the mount point's directory); a test's question. tiny-kernel has no
  permissions, so no table for K3.

### K4. No sleep in an interrupt (done)

The table's `interrupt_entry('Main.devices')` and `sleeps('Proc.sleep')`,
`sleeps('Proc.tsleep')`: a call of a sleeper from a function the
interrupt reaches by the call graph. Main.irq's tail is not the
interrupt's: `Proc.preempt` and `Syscall.notify` run on the way back to
the process, which may sleep there (procctl's stop), as in Plan 9.

- **The call graph's imprecision**: -bugs's points-to has no context,
  so `Array.iter`'s `f` is every closure any caller gave it: the
  clock's Array.iter of the alarms reached a USB hub's forgetting, then
  Kchan.close, then every device's read (33 reports, then 25 with the
  narrower entry). K4 gives its own small context: a call through a
  parameter (`param_call`, the parameter's variable one `assign` from
  `G:arg`) goes only to the closures the interrupt's own calls passed
  there, and `f i x`'s second call (through what the first returned)
  to their inner functions (`curried`). To 2.
- **Test** `analyzers/tests/bugs/kernel_asleep/` (no fix of ix's): the
  clock's answer sent at once, waiting for the device, reported; the
  same queued for a process, quiet; a process's closure given to
  List.iter, which the interrupt also calls, not taken for the
  interrupt's.
- **On today's mini-9pi: a true one**, `Usbdwc.ml:156`: an ARP request
  is answered from the clock (`Devether.input`, Ip's `arpinput`,
  `Etherusb.send`, `chanio`), whose NAK is a `tsleep`; Tcp.tick's
  retransmissions the same. bugs/ix.md, not run: only with the Pis' USB
  Ethernet. `Usbdwc.ml:242`, pollwait, is the same path's, false:
  epwrite calls it only for an interrupt endpoint, Etherusb's is bulk
  (the rule does not follow a match's case).
- tiny-kernel (2026-12-07): no process sleeps there, a call that waits
  is tried again by the scheduler (`KCalls.block p`, p Waiting); the
  interrupt's would make the process it came in on wait for what it is
  not doing, so the table says `interrupt_entry('KScheduler.interrupts')`,
  `sleeps('KCalls.block')`. 16 reports at first, every system call's
  block, none true: the interrupt also takes the other cores' traps and
  hands each to `KScheduler.back`, which runs the process's own call,
  its wait its own (and the call graph without contexts reached back
  from KFS and KFiles too). The table's `own_context(G)`: neither G
  nor its curried stages are in the region; then no report.
  kernel_asleep's After.ml has a hand-over, quiet by it.

### K5. A lock held across a sleep, and locks in one order (done)

mini-9pi has one qlock, `Emmc.storage` (Devsd.serialized: Devsd's,
Kfs's and Kdos's calls), taken by `Proc.with_qlock q f` alone: the
table's `holds_lock('Proc.with_qlock')`. A qlock may be held across a
sleep (Plan 9's QLock), so a sleep under it is a list to read, the
deadlocks among it the waits for a user's doing. The lock is known by
the global given: every qlock is made at qlock_new's one site.

- **Regions**: K4's reach, a region column added (`interrupt`, or a
  lock's name), its roots the functions given to with_qlock.
  `locked_sleep`, a sleeper called in the lock's region; `lock_cycle`,
  a lock taken in another's region and the other way elsewhere
  (lockdep, statically: mini-9pi has one lock, nothing to find).
- **Two imprecisions on the way**, 25 false reports each:
  - `{ d with ... }` was d itself, the named fields stored into it
    (Closure_facts): every device made from `Dev.default` one object,
    its `read` field every device's read. Now a new block, the fields
    not named loaded from d (`Resolve.type_fields`; the old way when the
    type is not known). -bugs gains nothing else; -dead on m-ix finds
    11 closures dead that were not (Dev.default's attach, walk, stat,
    dirs, open_: every device replaces them; St_boot.quiet_host's;
    functions only tests name), recorded, and Charset.decode: Lynx, its
    caller, is not built in this checkout's _mk/7, not recorded.
  - Kdos and Kfs read their disk through `Dev.find c.dev` (and namec's
    `Dev.find_rune`): any device of the table to the call graph, Devsd's
    in fact. The table's `dispatch(G)`: a call through a device it
    returned is said once, `locked_dispatch` ("which, and may it
    sleep?"), not followed.
- **Test** `analyzers/tests/bugs/kernel_locked/` (no fix of ix's): the
  disk's and the cache's locks in both orders, a pipe read with the
  disk's held: reported; one order and the read before: quiet.
- **On today's mini-9pi**: 11 lines, dispatches, read by hand. Ten are
  Kdos's and Kfs's walk, open, read and write of `#S/sdM0/...`: Devsd,
  whose qlock counts its holder's re-entries. One is possibly true, in
  bugs/ix.md: under the lock, Kfs's cache asks for a page, a full
  memory makes Fault let go of kept texts and close their channels, a
  9P program's close an RPC waiting for its server, the card's lock
  held. Plan 9's putimage defers the close (`imagealloc.freechan`).
- tiny-kernel: nothing to name. The kernel is core 0's alone (another
  core's trap is handled as core 0's, `KScheduler.back`), one thread:
  nothing is held while another runs. Its table says so.

### K6. What a system call takes, given back when it fails (done)

pairs.dl (A9), given mini-9pi's pairs in its kernel.dl: a channel
taken by `Kchan.namec`, `namec_nomount`, `create`, `clone`, `incref`;
given back by `Kchan.close`, `Kchan.clunk` (not opened: sysstat's), or
to the process's descriptors (`fdalloc`'s second argument); a qlock by
`Proc.qlock`, `qunlock`. pairs.dl generalized for it: a take of the
argument by the table (it named Mutex.lock), a give-back by another
argument (`releases_arg`), and `leak_in` not said of a function that
takes its argument itself (`with_qlock q f`: its own qlock raising, 8
false reports).

- **Test** `analyzers/tests/bugs/kernel_leak/` (no fix of ix's): today's
  sysopen, the channel given back only when fdalloc fails, reported;
  the whole under a handler that clunks, quiet.
- **On today's mini-9pi: 5 reports, true**, in bugs/ix.md: sysopen's
  channel when the permission's check (70eac651's) or the open raises,
  a 9P fid left at the server; Exec.resolve's on a failed open, read or
  ebadexec, an open file left; syspipe's first end when the second's
  open raises, its pipe never freed. Plan 9 has each under a
  waserror's cclose.
- Missed: a resource with no give-back on any path, which pairs.dl
  does not ask of (syspipe's `d`, harmless, never opened; syschdir's
  channel when the walk is not to a directory).

### K7. Only the kernel's error leaves a system call

First tried 2026-12-06: exceptions.dl's `escapes` from `Syscall.syscall`
(its try turns `Errors.Error` into -1; anything else reaches
`Main.guard`, a panic), walked back to the raises (`from`, the
dispatcher a leaf of its kind). Not kept: nothing true found, 31 false
reports.

- 206 at first, 150 of them Invalid_argument, which nearly every
  String call may raise (pairs.dl's another_bug; the bounds are K1's
  and K2's); 68 left, of which 37 a handler's `raise e` passing on what
  came; 31 first raises, Failure and Not_found.
- Each read by hand, each false: a library's partial function whose
  guard the rule does not see, a test before it (Devdraw's `List.hd`
  under `<> []`), a count (Devusb's `arg i` after `need n`, Latin1's
  `List.nth rest` under `n`), an invariant (Fault's `Hashtbl.find
  s.pages pg` after its add, a qid the kernel made, `name_of`).
- The same question asked of Main.guard, what may arrive there: 219
  raise sites, and some 215 for each entry C calls (Main.trap, irq,
  scheduler): the call graph without contexts, guard's `f ()` and the
  higher-order calls reaching every closure (K4's imprecision,
  exceptions.dl's own).
- What it would need: the exceptions over a call graph with contexts
  (call1_rec.dl, -exn's), K4's parameter trick in exceptions.dl, and a
  guard's test before a partial call (a branch's condition: none of
  the rules here follows one). The history case it would have to find
  is bugs/ix.md's page fault with no page left (2026-10-10:
  `Error enovmem` out of `Main.fault`, the panic), through the fault's
  entry, not a system call's.

Done 2026-12-07, as that said: `bugs/kernel_exn.dl`, run by -exn (its
call graph with contexts, call1_rec.dl) after exceptions.dl, the
kernel's table saying `panics_on('Main.timed')` (what is given to it
runs under guard), `answers_error('Syscall.syscall')`,
`kernel_error('Errors.Error')`. What it reports is a site, not a
raise: each call or raise of a function given to `timed` (the trap's,
the interrupt's, the fault's) or of `Syscall.syscall` that may let
the kernel's error out. The raises are too many to say (every
device's, a close through `Dev.find` is any device's); the site is
the kernel's call left without a handler. Only the kernel's error:
Failure and Not_found are the first try's 31, partial functions
behind a test.

- exceptions.dl's way back from an escape to its raises (`from`,
  `out`, `inside`) keeps the contexts (call1_rec's), as `at` and
  `escapes` did: the sweeps' "raised in" lists shorter, none longer
  (exn_ix.txt's note). The sites per entry: 20 without contexts, 13
  with them, Main.devices's seven to two.
- The history case: analyzers/tests/exn/4436f60d (the page refused,
  `Error` out of the fault's function to guard), found at its call,
  its fix not; analyzers/tests/exn/kernel_escape, the exits case below.
- On mini-9pi, 10 sites. Syscall.ml:225 and 226, after the call's try
  (`noted`, `notify`), and Main.ml:100, 129, 146, 147, 149 (the
  interrupt's and the fault's `notify` and `trap`) are one bug: a note
  ends the process, `Sysproc.exits` closes its files, `Kchan.close`
  calls the device's close with no handler, and Devip's TCP close sends
  its FIN over USB, which may raise `eio` (or `eintr`). Plan 9's
  `cclose` drops a device's close's error (`if(!waserror())`).
  Main.ml:98, `devices` in the interrupt: ARP's answers and TCP's
  retransmissions, sent from the clock, the same USB error. Main.ml:124
  and 125 are false: `Mmu.lookup` walks the tables without allocating
  (`walk ... false`), and kalloc's `on_empty` (K5's chain) is reached
  only because the rules follow no boolean. bugs/ix.md has the bug.
- tiny-kernel (2026-12-07): its errors `Bad`, `No_room`, `Disk_full`,
  answered by `KCalls.call`; no guard: what leaves the scheduler's loop
  (`KScheduler.schedule`, the toplevel's last call) stops the machine,
  the table's new `stops_machine(F)`. A call that waits is retried by
  the scheduler, out of the call's try: its attempt's error would be
  one. No report (read: with_room's, dial's and
  listen's attempts catch Bad themselves; the others not read). analyzers/tests/exn/kernel_stops, an attempt that does
  not, reported at the scheduler's retry; a root's call of itself (the
  loop's recursion) not said again.
- check.sh's -exn comparison had compared none of a program whose line
  had changed (the gone line's program taken for a file of a program
  not built): fixed, and the recording renewed with that.

## How each is checked

As plan_bug_analyses.md's: a history test reports the bug on the code
before its fix and not after (`analyzers/tests/bugs/`), then the
analysis runs over the kernels in make test's sweeps (bugs_tiny.txt,
bugs_ix.txt), its new lines read one by one and said here. A report on
the kernels is not fixed by this plan: the author decides.

## Not done, on purpose

- C kernels (mini-xv6's C, principia's): the facts are ML's first; C's
  Facts have the same relations, a second step.
- A sum's bounds by intervals (plan_bug_analyses.md's A4, step 2): not
  needed while the shape `a + b` compared is the bug.
- The kernel's table in attributes of its source (`[@@user]`): a new
  attribute in mini-ml's parser and tiny-ml's, for what a table says.
