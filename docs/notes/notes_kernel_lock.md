# Why mini-9pi has one kernel lock

Written on 2026-11-30, after the author asked, while measuring
`make self` on four cores: "why do we have a single kernel lock?",
and then to keep the answer. It explains the design and its history,
and weighs it. The decisions themselves stay in their plans:
[plan_multicore.md](../plans/plan_multicore.md) chose the lock,
[plan_9pi_self_speed.md](../plans/plan_9pi_self_speed.md) measures
what it costs the build.

## 1. What it is

mini-9pi runs on the Pi 2's four cores (`SMP=1`) with one lock around
the whole kernel. A core takes it in C (runtime.c's `klock_take`) at
every trap, interrupt and fault, before any OCaml runs. It gives it
back on its way to user mode (`user_return`) and around its idle
wait. Inside, the kernel is the one-core kernel it was: one core in
it at a time, no preemption, the old sleep and wakeup still correct.

So four programs compute at once, but two system calls never run at
once. A core that wants the lock while another holds it spins
(`klock_try` in a loop, the clock read once in 4,096 tries for a
watchdog that names the holder after 10 s).

## 2. Why: the runtime, not the kernel

Plan 9's kernel has fine-grained locks: a `Lock` (a spin lock) or a
`QLock` (one that sleeps) in each structure, and `Rendez` for sleep
and wakeup. mini-9pi could take the same locks module by module, but
the OCaml underneath would still not be safe on two cores. Every
runtime that builds the kernel (mini-ml's, the card's; ocaml-light's;
OCaml 4.14's) has one of each of these, written for one thread:

    what the runtime has one of            what two cores in OCaml need
    -------------------------------------  ------------------------------
    the allocation pointer, the young      an area a core, or a lock
    heap                                   around each allocation
    the table of old-to-young pointers     one a core, or a lock around
    (caml_modify's)                        each store
    the major heap's free list             a lock
    the collector: it believes the         every core in OCaml stopped
    running stack is the only one          where its stack can be scanned

Since an allocation itself is unsafe on two cores, a lock in each
structure would need a lock around every allocation as well, which is
the big lock again by another name. OCaml 5's runtime, made for
several cores, is no way out: it has no native code for 32-bit ARM
(from memory: dropped in 5.0), and the Pi 2's kernel is 32 bits.

The author's choice (2026-10-11): "we can start with one kernel big
lock, but ultimately we would like to imitate principia's more fine
grained multi-core locks. This is complicated though probably with
ocaml runtime and heap not being concurrent ready".

## 3. History

The same road was taken twice before, from memory:

- **Unix and Linux.** The first multiprocessor Unix kernels ran the
  kernel on one processor at a time. Linux 2.0 (1996) had a big
  kernel lock; it was split structure by structure over fifteen
  years, its last use removed in 2.6.39 (2011).
- **OCaml.** One runtime lock for threads from 1995 (still OCaml 4's:
  `caml_enter_blocking_section` gives it back around a blocking
  call); OC4MC's stop-the-world parallel collector tried in 2008 to
  2010; domains, several cores in OCaml, in 5.0 (2022).
- **Plan 9** was written for multiprocessors from the start, in C,
  with no collector: its locks are the end state, and its kernel is
  the model for what comes after mini-9pi's lock.

## 4. What it gives

- **Correctness for almost nothing.** The kernel's modules did not
  change for SMP: one lock, in C and assembly (`ldrex`/`strex`,
  added to ix's assembler for it). A race inside the
  kernel is impossible by construction.
- **The runtime unchanged.** The three compilers keep building the
  same kernel source; the collector keeps its one-thread assumptions.
- **Four programs at once.** Whatever runs in user mode (a compile's
  own work, a game's update) uses the four cores.
- **Easy to measure.** Every second of the kernel is a second of the
  lock: /dev/lockstat says who held it and for how long, and
  /dev/waits how long each core waited. The self-build's work
  (plan_9pi_self_speed.md) is guided entirely by these two files.

## 5. What it costs

- **The kernel is one core.** In the whole `make self` of 2026-11-30
  (kernel 67e425c6, the build 47 minutes under QEMU), the lock was
  held 1,641 s of mk's 2,835 (57%), and each core waited 957 s for
  it. A build is many short programs that read, write, fork and
  fault: half of a compile is the kernel's, and that half runs one
  core at a time.
- **Waiting is spinning.** A waiting core burns its time (and, under
  QEMU, a host thread) rather than sleeping; it is not available to
  another process meanwhile, though nothing else would run there:
  the process wants the kernel.
- **The collector stops the kernel.** A collection of the kernel's
  heap runs under the lock: every core that enters the kernel waits
  for it ("in gc": 99 s in the same build).
- **Slow devices hold everyone.** Anything long under the lock delays
  every core. The card's transfers give it back for that reason
  (since 78ea83b5, 2026-11-23): Kfs and Kdos then hold a sleeping
  lock of their own, the storage qlock, for each whole call, so a
  name looked up in a cached directory still waits behind another
  process's transfer.
- **No gain for a single process's system calls.** A program that
  mostly reads, writes and draws gains nothing from a second core.

## 6. The ways forward

From plan_multicore.md's "After the big lock", in order of cost:

1. **Make what runs under the lock cheaper.** No new design: each
   second saved is a second the three other cores no longer wait.
   This is what plan_9pi_self_speed.md does (directory reads,
   /env, fork and faults so far; the card's reads before writes,
   copies on reads and page counts next). Its limit is the kernel's
   own work.
2. **A. Plan 9's names, still under the lock.** `Lock`, `QLock` and
   `Rendez` as modules where principia uses them, no-ops while one
   core is in the kernel. The kernel then reads as Plan 9's twin, and
   the places for real locks are marked. No speed by itself.
3. **B. The lock given back around work that does not touch the
   heap**, as OCaml 4's threads do around a blocking call: a page
   zeroed or copied, a device's wait, pixels outside the heap. Done
   for the card's transfers (a first form was slower on self-quick,
   21 s against 20; the one kept, 78ea83b5, paid on the whole build)
   and for copies of pixels of 16 KB and more (runtime.c's
   IMAG_WORTH: below that the lock's two exchanges cost more than
   they free). Each case needs its numbers.
4. **C. Two cores in OCaml, in mini-ml's runtime only.** An
   allocation area a core, a store barrier safe on several cores, a
   lock on the major heap's free list, and a stop-the-world
   collection that stops every core in the kernel at a safe point.
   The kernels of the other two compilers would stay on the big lock.
   The largest gain (the 57% above is its ceiling), and a rewrite of
   the runtime: a plan of its own, after A and B.

Not taken: a runtime a core, the cores speaking by messages
(Barrelfish's way). Plan 9's kernel shares everything (channels, the
name space, the mount table), so it would be another kernel.
