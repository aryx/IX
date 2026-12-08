# Plan: capabilities inside a kernel (mini-9pi, tiny-kernel)

The author (2026-12-07): "I wonder if we could design a capability system
like the Cap.xxx that we use for the user programs, which are great to
delimit what part of those programs can do, to the kernel itself, to
also "sandbox" part of the kernel so they can do only certain things.
Harder maybe for a kernel which by essence is at the bottom of
everything." Then, on a first version of this plan, which made each
power an abstract type because mini-ml erases objects: "we already have
a Cap.xxx system that works for user programs, and it works by a
combination of being compiled by ocaml, and analyzed also by
mini-analyzer, and dropped by mini-ml and tiny-ml but checked by ocaml
(and dune), so for Kcap.xxx we could still use the same design than
Cap.xxx", "those Cap.xxx object types are nice because they can be
combined easily with < Cap.xx1; Cap.xx2; .. > and has this powerful
'..' (row polymorphism)", and the question of a structure like Dev.t,
"for one driver allow one set of caps and for another driver another
set".

The short answer: **in a kernel written in OCaml, a module can touch only
the values it can name: memory safety already separates the drivers,
except through the few functions that reach the machine itself (a
physical address, a device's register, a page table, the process
table). Give each of those a capability, `Kcap.xxx`, the same design as
the user programs' `Cap.xxx`: an object type, checked by OCaml through a
dune build that typechecks the kernel (tried: it does, today, after one
fix), erased by mini-ml, read by mini-analyze -caps. The boot makes
them, once; each driver's `init` says in its type which it takes
(`< Kcap.io; Kcap.pages; .. >`), and keeps them in the closures it
registers, so Dev.t says nothing of them: no superset. Finer rights (a
page, a device's register window) are values made from a power, which
check themselves at run time and which every compiler keeps. What stays
trusted is a core that can be named and counted: today 21 of mini-9pi's
67 modules hold some raw power, and 10 may write any byte of the
machine.**

**Status: done (2026-12-09, the author: "let's move the plan to done/").
C0 to C8 done for mini-9pi and tiny-kernel. Left, if wanted: a
process's own pages as Kpage handles in mini-9pi (Fault's segments
hold addresses; C3's scope chosen), -caps on the kernels' caps (C7's
last part, analyzer work), and tiny-kernel's addresses checked within
their area on tiny-machine (13% to 17% more instructions; on the host
only). C0 and C1
(2026-12-07): the survey (`scripts/stats/kernel_powers.sh`), and OCaml
typechecks mini-9pi in make test (`kernels/9pi/checked/`); tiny-kernel
had it already. C8, tiny-kernel's caps, the author's choice before
mini-9pi (2026-12-08): a cap per power, tokens that tiny-ml erases
(switch, a device each, user, trapframes, fs, screen, sound); a device's
and a memory area's type say their cap; analyze.dl refuses an external
of raw memory outside KRaw and KMachine; every access checks its area's
bounds, a few loops once per range (analyze.dl lists them), the kernel
still 2.7% to 16.6% faster than before (KFS by blocks). Left of C8:
nothing planned. C2 (2026-12-08, the author: "let's use Kcap in mini-9pi
while it's fresh", by region as C8): seven caps by what is reached
(user, fs, screen, sound, disk, usb, image), Kphys the one module that
calls Machine.Phys, kernels/9pi/analyze.dl refusing another; see C2.
C5 and C7 (2026-12-08): Fault.uaddr, Kchan.opening (K3's check a
type), rules for Mmu's user accessors and Kcap.main; -caps on Kcap not
done. C4 (2026-12-08): each device's registers in Kio, typed by its
driver's cap (a new one, random), bounds checked. C6's table
(2026-12-08): Proc.procs hidden, its walks and slots by Kcap.procs;
its switch Proc's, Fault's and Exec's, by a rule. C3 (2026-12-08):
the drivers' own pages Kpage's, checked values; the fixed buffers
ranges in Kphys.**


## Why a kernel, and why it is easier than it looks

The author's doubt is right for a kernel in C: there any line may write
any address, so a driver is separated from the rest only by the
hardware (an address space of its own, a microkernel's IPC), and a
capability is a number the kernel checks at each use (seL4, KeyKOS). In
OCaml the language does it: a driver that is given no address cannot
make one into a pointer. This is Singularity's argument (Hunt and Larus,
2007: processes in one address space, separated by a safe language),
and ix has `kernels/singularity`. The bottom of everything is still
there, but it is small and has a name: the modules given the powers.

    Main: Kcap.main (fun caps -> ...)        every power, once
       |
       |-- Devaudio.init caps   : < Kcap.io; Kcap.pages; .. >
       |-- Kfs.init caps        : < Kcap.pages; .. >     (no raw power)
       |-- Devip.init caps      : < .. >    (Devether.transmit, a function)
       |-- Fault, Mmu, Proc     : < Kcap.phys; Kcap.tables; Kcap.switch; .. >
       `-- Devproc.init caps    : < Kcap.procs; .. >

## What there is

`scripts/stats/kernel_powers.sh` (2026-12-07), mini-9pi's own modules,
its user programs and the libraries they share left out:

| power | modules | calls | which |
|---|---|---|---|
| physical memory (`Machine.Phys`) | 10 | 28 | Usbdwc, Devaudio, Emmc, Devroot, Kfs, Main, Memimage, Kdraw, Fault, Usermem |
| a device's registers (`Machine.io_*`) | 4 | 33 | Usbdwc, Devaudio, Emmc, Rng |
| pages (`Mmu.kalloc`) | 4 | 11 | Devaudio, Kfs, Kdraw, Fault |
| page tables | 3 | 14 | Main, Fault, Usermem |
| graphics memory (`Machine.Imag`) | 5 | 27 | Devcons, Memdraw, Memimage, Memlayer, Kdraw |
| trap frames (`Machine.tf_*`) | 6 | 13 | Devproc, Main, Kproc, Sysproc, Ureg (two) |
| address spaces, the switch | 6 | 17 | Main, Fault, Exec, Kproc, Proc, Sysproc |
| the process table (`Proc.procs`) | 6 | 9 | Devcons, Emmc, Devproc, Main, Kproc, Sysproc |

tiny-kernel (18 modules): `KMachine.peek` and `poke` in 6 modules (34
calls), KRaw's memory and screen in 11 (82).

What the design rests on, each tried (2026-12-07):

- **OCaml typechecks mini-9pi.** Nothing compiles the kernel but mini-ml
  today (no dune file builds it), so a `Kcap` type would be checked by
  no one. Its 77 files (the manifest's, arm64's; lib_machine's and the
  kernel's own) put in a dune library, byte mode, not linked (the C
  runtime's externals need no stub to typecheck): OCaml 5.5.1 accepts
  them after one change, Syscall.ml's `String.lowercase` (lib_core
  keeps it, OCaml 5 has only `lowercase_ascii`). The Stdlib modules
  it uses (List, Hashtbl, Printf, Queue...) are OCaml's own.
- **mini-ml erases what Cap needs**: an object type is one type, its
  methods not looked at (lib_core's Cap.mli), and `(e :> t)` is parsed
  and dropped (Parser.mly's COLONGREATER). tiny-ml the same, and
  tiny-kernel is already built by dune too.
- **A driver is already a closure built at init.** `Devaudio.init ()`,
  called by Main, registers `{ d with Dev.attach = (fun ...); ... }`:
  the place a driver's caps go in.
- **No `Obj` in either kernel**: nothing goes around the types. The C
  runtime under the externals and the compilers are trusted, as for
  every program.

## Decisions (proposed)

1. **`Kcap.xxx` as `Cap.xxx`**: a class type per power, the rows above
   (`Kcap.phys`, `io`, `pages`, `tables`, `imag`, `frames`, `switch`,
   `procs`), and `Kcap.main`, which only Main calls, giving them all.
   Two versions, as Cap's: dune's, where each method's type is abstract
   and only `Kcap.main` makes the object; mini-ml's and tiny-ml's,
   erased (lib_core/system/Cap.ml's way).
2. **The powers' functions take the caps first**, as FS.read caps does:
   `Machine.Phys.get32 : < Kcap.phys; .. > -> int -> int`, Machine.ml's
   wrapper of the external, which `Machine.mli` no longer shows. The C
   runtime is not changed. mini-ml inlines the wrapper (`.inline`) or
   passes one argument more: measured in C1.
3. **Row polymorphism is what makes it light.** Main passes its one
   object everywhere; each `init`'s type lists what that driver may
   use, and the `..` lets the whole object in. No record of powers to
   build per driver, no new type when a driver needs one more.
4. **Dev.t gets no caps (the author's question).** A driver's functions
   capture the caps its `init` was given: `Devaudio.init (caps : <
   Kcap.io; Kcap.pages; .. >)` builds closures over `caps`, and the
   record it registers has the types it has today. The closure is the
   existential: each driver hides its own set, the table holds them
   all, and no superset type exists. The same for a protocol given to
   IP, a filesystem given to the mount table.
5. **What a module keeps outside a closure** (a function at the module's
   toplevel that an interrupt calls, Devaudio.clock): a ref of a closed
   type, `(caps :> < Kcap.io; Kcap.pages >)` at init, as TinyBrowser's
   `sc_window = (caps :> < Cap.draw >)`; or better, the operation kept
   instead of the power (Devip keeps `transmit : string -> unit`, never
   `io`): Dennis and Van Horn's "pass the least".
6. **Finer rights are values, not object types**: a page (`Page.t`, C2),
   a register window (`Mmio.t`, C3), made from a power
   (`Mmio.make caps ~base ~size`). They carry their bounds and check
   them at each use, so mini-ml and tiny-ml keep that check, which they
   cannot keep for the erased objects. Cap.ml's way too: a caller hands
   down a narrower right it made itself (ed's restricted open_in).
7. **A dynamic check where types cannot say it**: a power given by an
   index the type does not see (one DMA channel of the controller's
   eight) is a window's bounds, refused at run time with the kernel's
   Error, never a panic.
8. **lib_machine is shared** by oberon, squeak and Singularity's kernels
   (7 of their files name `Machine.Phys`): their Main calls `Kcap.main`
   and hands the object down whole; splitting their powers is not this
   plan's. Their typecheck under dune is a later step, not C1's.
9. **One step a commit, mini-9pi first**, each step's survey numbers
   before and after in its section; tiny-kernel last (C7).

## The steps

### C0. The survey (done)

`scripts/stats/kernel_powers.sh`: the table above. Each step reruns it.

### C1. OCaml typechecks the kernel, in make test (done)

The prerequisite of the rest. Done 2026-12-07:

- `kernels/9pi/checked/dune`: a library of the units both arches share,
  byte, not linked, their files copied from the kernel's directories
  (`copy_files#`, so an error names the source); `Arch` and `Ureg`
  virtual modules (lib_machine's Arch.mli, syscalls' Ureg.mli), and
  `arm/` and `arm64/` the two implementations (pi1's Arch and arm's
  Ureg, pi4's and arm64's), the mkfile's choice. lib_usb, lib_fat,
  lib_xv6fs and lib_executable are their dune libraries already.
- In make test as tiny-kernel's `tiny_kernel_checked` is: its first
  step, dune's build of everything, warnings errors.
- What OCaml found, 25 warnings and an error, fixed in the kernel's
  sources but warning 9's five (below): 11 unused `open`s, `mutable` on two fields never assigned, a field never
  read (Etherusb's `ep0`), `String.lowercase` (OCaml 5 has only
  `lowercase_ascii`); names kept as documentation marked
  `[@@warning "-32"]` (Emmc's registers, Kbd's `del`). One is a gap:
  Sysproc's `rfnomnt` is declared and never tested, rfork(RFNOMNT)
  ignored (bugs/ix.md).
- Warning 9 (a record pattern without all its fields) is off for this
  library: the fix, `; _`, is refused by ocaml-light, the Pi 4's
  kernel's compiler. ocaml-light also refuses `[@@warning]` inside an
  `and` group, so an unused name ends its group. Checked by building
  the Pi 4's kernel with ocaml-light: it was already broken by two
  lines of other commits (bugs/ix.md), which rewritten in the build's
  copy let every unit compile.
- Checked too: mini-ml builds both kernels (mini-mk, O=7 and O=5).

### C2. Kcap, and physical memory behind it (done)

Planned as one `Kcap.phys` (decisions 1, 2); done by region, as C8
learned (the author's choice, 2026-12-08: "By region, as C8"). One cap
of all the memory would be held by most of the kernel: a system call
that checks a user's address may page memory in (Fault.validaddr()).

- **Kcap**: `core/kcap/Kcap.ml` is mini-ml's, a cap () made once by
  `"%identity"` (the kernel has no Obj); `checked/Kcap.ml` is OCaml's,
  seven object types, `all` their sum. `Kcap.main` is called by Main
  alone, its `boot`.
- **Kphys** (`memory/Kphys.mli`): Machine.Phys's read, write,
  write_sub, copy, set16, set32 and sync, each taking a cap and an area
  whose type says it: `Kphys.read caps Kphys.fs_area pa n`. An area is
  a kind of memory, not a range (the pages are Mmu.kalloc()'s,
  anywhere), so no bounds are checked, unlike KRaw's. lib_machine and
  the other kernels keep Machine.Phys as it was.
- **Who holds what**, after (`kernel_powers.sh`):

| cap | reached | modules that take it |
|---|---|---|
| `user` | a process's pages | Fault, Usermem, Main; the system calls that read or write a user's memory: Syscall, Systab, Sysfile, Sysproc, Syssema, Sysseg, Auth, Exec |
| `fs` | Kfs's cache | Kfs |
| `screen` | the framebuffer (Memimage.to_screen) | Kdraw, Swconsole |
| `sound` | the PWM's DMA blocks | Devaudio |
| `disk` | the SD card's DMA page | Emmc, Devsd |
| `usb` | the controller's buffers | Usbdwc, Devusb, Kusb, Etherusb, Devether |
| `image` | the boot image's files | Devroot |

  Before: 10 modules, 28 calls of Machine.Phys; after: Kphys alone.
- **Where a cap is kept**: a driver's `init` gets its caps from Main
  and keeps them in the closures it registers (Dev.t's, Devether's
  sender and poller: Ip, which transmits, holds none). The clock's
  calls (Devaudio.clock, Kusb.clock) take theirs from Main.devices();
  Devusb.kernel, Kusb's start, is set by Main now, with the cap
  (it was set by Kusb itself, which has no cap to give). The trap
  handlers, Callback.register's, are Main's closures over the caps.
- **The rule** (`kernels/9pi/analyze.dl`, read by -bugs beside
  kernel.dl): a call of a Machine.Phys external (kernel.dl's
  raw_address) in a unit other than Kphys and lib_machine's is reported;
  a function's unit is its `closure` fact's. Checked by a direct
  Machine.Phys.read put in Devroot for the run: "rule: Devroot.line',
  Machine.Phys outside Kphys and lib_machine".
- **Not done**: lib_machine's own memory accesses below the caps (Mmu's
  read and copyout for Usermem, Mmu.kalloc's zeroing, Screen's boot
  console); the devices' registers (`Machine.io_`, C4). Speed: under
  mini-ml a cap and an area are () each, two arguments more a call; the
  boot's and make self-quick-mix's times not measured.

### C3. A page as a right (done, but a process's pages)

Done (2026-12-08, the author: "let's commit and move forward", then of
three scopes the drivers' pages typed, Fault's addresses kept):

- `Kpage` (`memory/Kpage.mli`): a page a driver allocates for itself
  is a value, `Kpage.t`, not an address. Only `Kpage.alloc caps owner`
  needs the cap (`Kpage.fs`, `Kpage.sound`); the page is then the right
  to its own 4 KB: read, write, write_sub and set32 are checked within
  it, Error out of it, and a freed page is no right any more.
  `Kpage.pa` gives the address where one must be had: the speaker's
  DMA control blocks. Kfs's cache pieces and Devaudio's ring and
  blocks are Kpage's.
- Kphys loses fs_area and sound_area. Its fixed buffers are ranges,
  each access checked: disk_area the two DMA pages
  (Machine.dma_pages()), usb_area usb.c's two pages of transfers,
  screen_area the framebuffer (Kphys.screen(), from Kdraw.init()).
  user_area and image_area stay kinds of memory at any address: a
  process's pages are in Fault's tables as addresses (the scope chosen:
  the plan's handles everywhere changed Types.segment, Fault, Sysseg
  and Exec).
- Kfs's flush, failing and dir_of need no cap any more: what they
  reached was the cache's pages, now its own values.
- `kernels/9pi/analyze.dl`: Mmu.kalloc() and kfree() outside Kpage,
  Fault and Mmu reported (checked by a call put in Devroot for a run);
  Kpage may reach Machine.Phys, as Kphys.

The plan as it was written:

(lib_machine has a `Page` module already: this one needs another name,
`Kpage`, or Page extended.)

`Mmu.kalloc` returns a `Page.t`, not an address: `Page.read`, `write`,
`write_sub`, `zero` within its 4 KB, `Page.free`. The address itself
(`Page.pa`) only with `Kcap.phys`, for what must have it: the page
tables (Fault, Mmu), a DMA's buffer (Emmc, Usbdwc). Kfs's cache
(`add`, `flush`: `Machine.Phys.write pa bytes` today) and Devaudio's
and Kdraw's buffers then need no raw power: 10 modules to about 6.

### C4. A device's registers, its own (done)

Done (2026-12-08, the author: "let's do 1 and 2", a speed check and
C4), as C2 was: no `Kcap.io` made by `Mmio.make`, which any holder of
the power could point anywhere, but each device's registers named in
`Kio` (`devices/Kio.mli`) and typed by its driver's cap:

| registers | cap | driver |
|---|---|---|
| `Kio.sd`: the SD controller, DMA channel 4, the DMA's enable | disk | Emmc |
| `Kio.usb`: the DWC controller | usb | Usbdwc |
| `Kio.sound`: GPIO's pins 40 to 49, the PWM's clock, the PWM, DMA channel 5, the DMA's enable | sound | Devaudio |
| `Kio.random`: the generator | random (new) | Rng, Devcons (/dev/random) |

- An access out of its device's ranges raises Error (decision 7), at
  each call (a list of one to five ranges: a register's own time is
  far more). The offsets stay the drivers' absolute ones.
- Machine.io_'s 33 calls in 4 modules are Kio's 6 now;
  `kernels/9pi/analyze.dl` reports one elsewhere (checked by a call put
  in Devroot for a run).
- Not done: the USB transfers' registers, which the C runtime writes
  (usb_transfer), and Machine's other device functions (the timer, the
  UART, the mailbox), each a typed function of one purpose already.
- The registers' cap threaded as C2's: Emmc's command functions, the
  root hub's port functions of Usbdwc (Devusb's rhubwrite), Devaudio's
  position. Devsd's `unit` and `entries` take the cap (the card brought
  online).
- Speed (part 1 of the author's request): make self-quick-mix's build
  on the Pi 2 under QEMU, the kernel before C2 against C2 to C7's, one
  run each: 49 s and 45 s of mk on the card, the 102 files Linux's in
  both; the boot to rc on the Pi 1 under mini-qemu, three runs each:
  92,003 to 92,225 against 91,743 to 92,266 profile samples. No
  slowdown seen.

The plan as it was written: `Kcap.io` and a window, `Mmio.make caps ~base ~size` at the device's
init: `Mmio.get`, `set`, `run`, `read_fifo`, `write_fifo` at an offset
within it. Usbdwc, Emmc, Devaudio and Rng each hold their own window,
and cannot reach the others' registers (the USB driver cannot write the
SD card's). `io_probe`, `board_*` stay the boot's.

### C5. A user's address, a type (done for mini-9pi)

mini-9pi's, done (2026-12-08, the author: "Let's do C5 and C7 mostly
types things"). Less than tiny-kernel's to win: every read and write
of a process's memory was Usermem's already, which faults the pages in
itself. What the types say now:

- **`Fault.uaddr`**, abstract, made by `Fault.validaddr` alone (it
  returns the address it faulted in); Usermem's `read_at` and
  `write_at`, the only calls of Mmu.read and Mmu.copyout, take one.
  `Fault.address` gives the int back, for Mmu (lib_machine's, of ints).
  Syssema's semaphore address is the one validaddr returned.
- **K3, a type**: `Kchan.permitted` returns a `Kchan.opening`, the one
  argument of `Kchan.open_`: a user's open without the check does not
  compile. The kernel's own opens are `Kchan.kernel_open`, by name: a
  pipe's two ends (Sysfile), the boot's console (Main), a program's
  text (Exec, which Plan 9 checks for execute permission: -bugs's
  `unguarded` report, recorded, says it of kernel_open now).
- **What a type cannot stop**, a rule (`kernels/9pi/analyze.dl`): a
  call of Mmu's accessors of a process's memory (read, read_prefix,
  read_string, write, copyout) outside Usermem, Exec and Sysproc (the
  last two write the stack's top, at an address the kernel computes).
- Behaviour unchanged: no new check at run time.

Below, the plan as it was written, and tiny-kernel's.


`Uaddr.t`, made only by `Fault.validaddr` and Usermem's checks, taken
by Usermem's reads and writes: an abstract type, which mini-ml checks
too (tried: `Page.get 3` for a `Page.t` refused). A system call that
gives the machine a user's number unchecked is then a type error: K2's
analysis (`unchecked`, plan_kernel_analyses.md) becomes the compiler's,
as Linux's sparse does with `__user`. K3 (an action after its
permission's check) the same where the check can return a value of its
own (`Kchan.permitted` returning a `Kchan.allowed`).

tiny-kernel's, done (2026-12-07), after C8's `user`: `KMemory.uaddr`,
abstract, the kernel's address of a process's bytes, made by
`mem_address` and `mem_pieces` alone (KProcs's `user`, `user_out`,
`user_iter` on them), read and written by KMemory's `upeek`, `upeekb`,
`upoke`, `copy_from_user`, `copy_to_user` and `string_to_user`, each
taking `< Kcap.user; .. >`. `mem_address`'s -1 stays (no allocation at
each read and write), tested by `found`. `device_address` is the one
way back to an int, for a device given the user's bytes as they are:
sys_rw's buffer in one piece and the disk's file loaded at exec. The
raw `peek`, `poke`, `peekb`, `row_copy` and `k_blit` on a user's
address that KCalls, KIO and KProcs had (10 sites, besides the 2 now
`device_address`) are now type errors. Checked:
make test; 60 of the 61 sessions as HEAD's kernel, debug's screen one
tick later (ping's `t = ticks()` in r7 and r13, 0x1abd to 0x1abe: the
accessors are calls), re-recorded; its recording differed already with
HEAD's kernel, for a reason not known.

### C6. The process table and the switch (done)

The table done (2026-12-08, the author: "let's do it", after "what's
the less intrusive?"): `Proc.procs` is out of Proc.mli. Proc.all(),
Proc.find() and Proc.install() take `Kcap.procs`, a new cap; its
holders:

- Sysproc: rfork's slot, exits's parent (and so the system call entries,
  Systab.call() and Syscall's three, whose cap type grew `Kcap.procs`).
- Kproc.start(), so Kfs's writer and Kusb's poller.
- Devproc (its init), Main (the first process, the alarms).
- Devcons's interrupt (^C), by a closure made at its init: the keyboard
  and the UART that reach it hold no cap, as Devether's sender.

Emmc charges a DMA's time by Proc.current(), no cap. Proc's own walks
(the sleepers' wakeups, the exits' slot freed) stay below the cap.

The switch (2026-12-08, a second commit): a rule, not a cap, as the
plan said "to Proc, Kproc, Fault and Exec only".

- Proc.install() makes the slot's context too, its frame `Fresh`
  (Main's first process, Kproc's) or `Copied` (rfork's child): the
  four tf_init/tf_copy/proc_context calls of Main, Kproc and Sysproc
  are Proc's. Kproc needs none of the switch.
- Sysproc's two mmu_switch are Fault.flush() (rfork, after dup) and
  Fault.release_exiting() (exits).
- `kernels/9pi/analyze.dl`: the switch's externals (k_swtch,
  mmu_switch, proc_context, proc_free, tf_init, tf_copy) outside Proc,
  Fault and Exec, and the trap frames' (tf_get, tf_set, tf_bytes,
  tf_slot_bytes...) outside Ureg and Devproc, reported (checked by
  calls put in Devroot for a run). The facts name an external by its
  C name (k_swtch, not swtch).

The plan as it was written: `Proc.procs` hidden: walking, killing and posting a note through
`Kcap.procs` (Devcons's ^C, Devproc, Kproc, Sysproc). Emmc's use is
the current process's, a DMA's time charged to it
(`Proc.procs.(Machine.current ())`): `Proc.myproc ()` gives it without
the table, and the disk driver needs no such power. The switch
(`swtch`, `mmu_switch`, `proc_*`, trap frames) to Proc, Kproc, Fault
and Exec only.

### C7. The checks (done for mini-9pi, but -caps)

Done (2026-12-08), in `kernels/9pi/analyze.dl`, each checked by a call
put in Devroot for a run:
- `Kcap.main` called outside Main: "rule: Devroot.init, Kcap.main
  outside Main" (a second call fails at run time already).
- A raw external declared outside Machine: no rule of its own, C2's
  is of the C primitive's calls, whoever declares the external.
- Not done: -caps on the kernel's caps. capabilities.dl's "may not
  need" asks what a function reaches, by a table of what each system
  call requires; a Kcap would need its own (an area's use requires its
  cap): analyzer work, not types.

The plan as it was written:


- **Who calls `Kcap.main`**: Main alone; and a raw external named by
  Machine.ml alone. A make test line, as xix checks its Semgrep rule
  for user programs' Stdlib calls.
- **-caps on the kernel**: capabilities.dl's "holds a capability it may
  not need", with `Kcap`'s names beside `Cap`'s: a driver given `phys`
  that no longer uses it. Recorded in caps_ix.txt: the sweep already
  reads kernel8.img's manifest, which has no line today, holding no Cap.
- **The survey's numbers** in this plan, at each step: the trusted core
  as a list of modules.

### C8. tiny-kernel (done)

(Its C1 is done: `tiny/TinyKernel/dune`'s `tiny_kernel_checked` has
OCaml type its units, warnings errors, in make test's dune build.)

The author (2026-12-07): "let's focus actually on tiny-kernel first",
then, on the design below: "let's possibly update the plan tiny kernel
caps document and then move forward". Before mini-9pi's C2, then.

What tiny-kernel is differs from mini-9pi: its own tables are in the
machine's memory (the processes' frames, the pages' lists, the file
system's blocks), so the raw memory is no power a few modules have:
KMemory peeks and pokes 35 times, KFS calls KRaw 35, KGraphics 24, and
KCalls, KIO, KProcs, KFiles, KAudio, KDevices, KScheduler and
TinyKernel a few each. One `phys` cap would be every module's and say
nothing. And `peek` and `poke` reach both: a device is a word at a
negative address (`cons_in` -8, `disk_dev` -32, `net_dev` -48...).

So the caps are by what is reached, KMachine's, a dozen lines:

| cap | what | who holds it |
|---|---|---|
| `switch` | `k_init`, `k_run`, `k_step`, `k_tval`, `k_timer`, `k_ie`: running a process, the timer, the interrupts | KScheduler, TinyKernel's boot |
| `device` | a device's words, `dev_get caps d off` and `dev_set`, a device an abstract `KMachine.dev` (`peek cons_in` a type error); `k_console`, `k_font` | KDevices, KCalls, KIO, KScheduler, TinyKernel |
| `user` | a process's memory, above 32 MB: copied in and out | KCalls, KIO, KScheduler, TinyKernel |
| `frames`, `fs`, `screen`, `sound` | the kernel's own memory, a region each (the author's choice over one `kernel` cap, which most modules would hold; first named `mem_` something, see below): a process's registers, the file system's cache and the boot image's files, the screen, the sound; `KRaw` and `peek`/`poke` stay its module's | KCalls, KIO, KScheduler (frames); the others below |

- `Kcap.main f` gives f, TinyKernel's boot, all the caps, once; the
  boot hands each module what it needs, as a parameter (see below:
  first `KMachine.caps ()`, which anyone could call).
- On tiny-machine a cap is a value like another: tiny-ml reads an
  object type and forgets it, as a program's caps are `()` today. dune's
  `tiny_kernel_checked` checks them, already in make test.
- KFS is given no `device`: TinyKernel's `disk_io`, a closure over the
  disk's words, is what it holds (decision 4's operation, not power).
- KRaw, KGraphics, KAudio and KFS are also built for the host (their
  tests, the window's programs, tiny-mkfs): `kernel`, their raw
  memory, takes the host's callers' caps too, about 30 sites.

Steps: `switch` and `device` first (KRaw and the host untouched), then
`user`, then `kernel`, the survey's numbers in each.

**`switch` and `device`: done (2026-12-07).**

- Kcap, twins as KRaw is: host/Kcap.ml, OCaml's, has the abstract
  powers, `type switch = < switch : switch_power >` and `device`, and
  `main`; TinyKernel/Kcap.ml, tiny-ml's and mini-ml's, the same `main`
  with a cap of type `< >` (as lib_core's Cap.ml for xix's caps). The
  kernel writes `< Kcap.switch; .. >`, which tiny-ml and mini-ml read
  without its names (mini-ml's Resolve leaves Kcap's out of -caps:
  OCaml checks them). No grammar change: mini-ml does not parse
  host/Kcap.ml, compile_ix.sh skips it.
- No one makes a cap: `Kcap.main f` calls f with them all, once (a
  second call fails), as xix's Cap.main(); the boot is that f. It is
  the one place a value of them is made (Obj.magic in OCaml's, an
  `"%identity"` external in the kernel's, which has no Obj).
- KMachine: the switch's functions take `< Kcap.switch; .. >`; `dev`
  is abstract, with `dev_get` and `dev_set`; `k_console`, `puts` and
  `halt` take `< Kcap.device; .. >`.
- Who holds them, OCaml's answer now: `switch` KScheduler and the boot
  (2 modules, 13 uses of its 6 functions); `device` KDevices (its
  `init` sets the cursor's hook, at boot now, no longer at the module's
  start), KIO, KCalls, KScheduler and the boot (5 modules, 32 uses);
  KFS a `disk_io` closure. KScheduler's `back_hook`, a ref, holds the
  closed `< Kcap.switch; Kcap.device >`: a ref has one type.
- Checked: make test; the kernel's 61 sessions (tests/TinyKernel_tests)
  give the same outputs, byte for byte, with HEAD's kernel and this one
  (a scratch copy). Five of them (officekeys, tracedebug, debug, paint,
  orrery) differ from their recordings with both, before this change.

**`user`: done (2026-12-07).** What reaches a process's bytes takes
`< Kcap.user; .. >`: KMemory's `mem_fetch`, `mem_store`,
`mem_store_byte`, `mem_write`, `mem_blit`, `mem_address`,
`mem_pieces` (what turns a user's address into the kernel's),
`mem_load`, `mem_copy` and `mem_fault`; KProcs's `user`, `user_out`,
`user_iter`, `user_write`, `ustr`, and `detach` and `drop` (a trace's
breakpoints put back). A space's bookkeeping (`mem_empty`,
`mem_release`, `mem_forget`, `mem_writable`) and its windows take
none. Held by KCalls (most system calls, 38 uses), KIO (a tracer's
command, 7), KScheduler (a page fault, a breakpoint cleared, 2) and the
boot (the first program loaded); `schedule` and `back_hook` hold the
three. What it does not stop: an address once made is an int, which
`peek` reads like any other (the `kernel` cap's, next, or C5's typed
address). Checked as before: make test; the 61 sessions the same as
HEAD's kernel.

**`frames` (first `mem_frames`): done (2026-12-08).** The kernel's own memory by
regions, each cap `mem_` something (the author: "maybe those new cap
that are related to kernel memory should share a prefix, so we know
they are all related?"). `mem_frames` is a process's saved registers:
KProcs's `reg` and `set_reg` take it, 51 uses, held by KCalls (nearly
every call: `result` sets r1), KIO (a tracer's stop and command) and
KScheduler. The raw `peek` under them stays KProcs's. Next: `mem_sound`
(KAudio), `mem_fs` (KFS, and the boot image's files in KFiles and
KIO), `mem_screen` (KGraphics), and KMemory's own tables (`user`), its
windows (`switch`); the host's callers of KFS, KGraphics and KAudio
(tiny-mkfs, TinyLibSystem's sdl and teststub, the tests) get theirs
from Kcap.main().

**`sound` (first `mem_sound`): done (2026-12-08).** The sound's ring: KAudio's `mix`
and `mix_sound` take it (`sounds` and `sound_length` only read a
message), held by KDevices's `speak`, and so KIO's `write`. On the
host, the SDL TinyLibSystem is the kernel's stand-in: it takes the
caps from Kcap.main() once and keeps `< Kcap.sound >` alone (a
coercion); KAudio's test takes them in its main. `Kcap.all` names the
whole set (`< >` in the erased Kcap), the scheduler's and the boot's,
so a new region no longer edits their types. The analyses read dune's
programs, which now link host/Kcap: Dune_manifest reads its erased
twin, TinyKernel/Kcap.ml, in its place (`twins`), as lib_core's Cap
stands for xix's.

**The `mem_` prefix dropped (2026-12-08).** The author: "in the end
all capabilities are a form of memory restriction since even user is
about access to user process, so maybe it's stupid to have this mem_
prefix?" On tiny-machine every cap guards memory: `device` the words
at negative addresses, `user` those above 32 MB, `switch` the frame
and the timer's. The prefix set nothing apart, and xix's caps are
named by what they reach (`Cap.stdout`, not by its descriptor). So
`mem_frames` and `mem_sound` became `frames` and `sound`, and the next
ones are `fs` and `screen`: one flat list, switch, device, user,
frames, fs, screen, sound. What the regions share, a part of the
kernel's memory that its module alone peeks and pokes, host/Kcap.mli
says once.

**`fs`: done (2026-12-08).** The file system's buffers, superblocks
and maps, from 10 MB up, and the boot image's files after the kernel.
KFS's exported functions take `< Kcap.fs; .. >`, all but `fs_disk`
and `fs_clock` (a field and a ref); KFS's own peeks under them stay
its own, as KProcs's under `frames`. KFiles carries it in `is_dir`,
`walk`, `dir_of`, `entry`, `contents` and `load`, and gains
`rom_string` and `rom_copy`, an image file's bytes, which KCalls and
KIO's `read` used to take by KMachine.k_string() and KRaw.row_copy()
at the Rom's address. Held by KCalls, KIO (`read` now takes it),
KMachine's `halt` (its sync) and the boot. On the host, tiny-mkfs
takes Kcap.main() around TinyLibSystem.main(), a second caps object
`kcaps` beside xix's; KFS's test keeps `< Kcap.fs >` from Kcap.main()
for its helpers, Cat takes it in its main. OCaml's Kcap moved to
host/kcap/: mini-ml finds a unit in a file's own directory first, and
tiny-mkfs, which mini-ml compiles, found host/Kcap.mli, which it
cannot parse, before the erased one. Checked: make test; the
sessions as the previous kernel's (debug as recorded). Next:
`screen` (KGraphics, and its host callers), then KMemory's tables
(`user`) and windows (`switch`).

**`screen`: done (2026-12-08).** The screen's pixels and the images'
memory: KGraphics's `draw`, `font_mask` and `messages` take it (its
lines, ellipses and texts are `messages`' own; `rect`, `connect`,
`arena`, `alloc` and `free` only keep lists). The 'd' message goes
through `draw` with the cap, the others by `draw_mixed`. KDevices made
the font when the module was loaded, before any cap: `init`, the
boot's, now makes it, and `font ()` gives it (-exn's escape of
Division_by_zero from KDevices's toplevel went with it). Held by KIO's
`write` (/dev/draw), so KCalls's `call`, and the boot. On the host the
SDL TinyLibSystem keeps `< Kcap.screen; Kcap.sound >` as `kcaps`; the
four tests that draw a screen and KGraphics's picture take theirs in
their main (on tiny-machine too: KGraphics_test.sh links Kcap.ml).
Checked: make test; the sessions as the previous kernel's.

**Tokens, not resources (2026-12-08).** Should a KFS.fs, made by
fs_mount() alone, be the cap itself, with no Kcap.fs besides? Tried,
and not kept: the author likes caps for "the chain of callers that
need to have the resource/capability", and a resource shows it only
where it is in a signature; the disk's fs is inside a KFiles.node,
which walk(), dir_of() and the calls that open or remove a name take,
so those lost it. Every kernel cap stays a token, one consistent set;
host/kcap/Kcap.mli's design: says so, with abstract types (data, not
effects) beside them.

**`frames` renamed `trapframes` (2026-12-08).** The author: "dunno
also if frames is an intuitive name for the reader", and `registers`
was "vague". A process's user registers saved at a trap are xv6's
struct trapframe; KMemory's frames are pages, another thing.

**`device` split (2026-12-08).** "let's split device": a cap per
device, named by what is reached as xix's are: `console`, `mouse`,
`network`, `disk`, `speaker`, `clock`, `random`; the interrupt between
cores and the halt go to `switch` (running the machine). A device's
type says its cap, a phantom: `type 'c dev` in KMachine.mli, `net_dev
: < Kcap.network; .. > dev`, `dev_get : 'c -> 'c dev -> int -> int`,
so `dev_get caps net_dev 4` types only if caps has `network`, and a
dev is still an int at run time (tiny-ml and mini-ml read the
parameter and forget the object). The .mli's types came from OCaml's
inference, each one's first object rewritten from dune's "Values do
not match" until it built. What it shows: `disk` is the boot's alone
(KFS holds a closure), `random` KCalls's alone, `mouse` KScheduler's
and KDevices's init; KCalls's `call` holds all but `mouse`.

**A program's own rules: no external of raw memory (2026-12-08).**
Caps cannot stop a module from declaring its own `external peek`
(KMemory did: `peek`, `poke`, `k_copy`, `k_zero`). The author: "we
should forbid external decl for peek; I wonder if we could make it
possible for mini-analyze to also take adhoc set of rules written in
datalog that some program can write". mini-analyze -bugs already
loaded a kernel.dl table from a program's directories; it now loads an
analyze.dl there too, a program's own rules over the same facts, and
reports what its `rule_broken(Where, Why)` holds as `rule:`.
tiny/TinyKernel/analyze.dl says: an `external_prim` of a raw primitive
(peek, poke, peekb, pokeb, k_string, k_blit, k_copy, k_zero, the rows
and glyphs) only in KRaw and KMachine. Its four reports on KMemory are
recorded (bugs_tiny.txt) until the next step, the regions' areas,
removes KMemory's externals. A toy test, analyzers/tests/bugs/own_rule/.

**Regions as areas, no `raw` cap** (done, 2026-12-08). The author
would rather no module keep a cap in a ref. So, as a device's type
says its cap, a region's does: KRaw makes them, `type 'c area`,
`fs_area : < Kcap.fs; .. > area`, and image, font, trapframes, mailbox,
net, pages, bounce, ring, screen, user; every access takes `'c -> 'c
area -> ...`, a copy between two areas both caps. The right to poke a
region is its cap, which its owner's functions already take: no mega
cap, and KFS cannot poke the screen. KMemory's own externals are gone,
and with them analyze.dl's four reports. A cap and an area on every
byte cost the kernel 7% to 9% more instructions (KernelSpeed_test.sh,
now in make test); tiny-ml erases both since
(tiny/docs/plans/done/plan_tiny_ml_erasure.md), back to HEAD's count.
Left: the address checked within its area (done, the three steps below).

**The address within its area: on the host only, for now
(2026-12-08).** An area became a value, its bounds, and each access
checked them. On the host (host/KRaw.ml) it is free, and found two
writes outside: KFS's test and tiny-mkfs put their files' bytes at
1 MB in fs_area's name, the image's region (image_area now, the same
cap). On tiny-machine, KernelSpeed_test.sh's three sessions ran:

| the check | grep | pipes | tetris |
|-----------|------|-------|--------|
| in ML, a function (inside) and a wrapper per access | +90.0% | +66.2% | (broke) |
| in C, kruntime.c's peekb... calling a function | +31.7% | +23.9% | +29.1% |
| in C, written in each of the four | +16.4% | +13.1% | +17.1% |

(tetris "broke": the sessions' events come at fixed instructions, and
the window was not there yet when its clicks came.) Most of it is
KFS's, which reads its blocks a byte at a time, each byte now passing
its area and comparing twice. Not kept on tiny-machine; the prototype's
choices, if taken again: the four byte and word accesses check in C
(their names area_peekb..., KMachine's devices keeping peek...), the
copies and rows in ML once per call.

**KFS by words and blocks (2026-12-08).** "let's do A and B": the
per-byte paths that made the checks cost, made bulk first. fs_get reads
a word by KRaw.peek (four peekb before; host/KRaw.ml now refuses a word
not at a multiple of 4, which tiny-machine would read wrong), a
directory's block is read once as a string to compare names, and
fs_gc empties the map by one row_fill and marks fs.fresh's blocks
again (a loop over the 65536 bytes before). With no check:

| | grep | pipes | tetris |
|-|------|-------|--------|
| KFS by blocks | -23.3% | -16.7% | -7.5% |
| and the checks in C and ML (the prototype above) | -16.6% | -10.2% | +6.5% |

The checks still cost 8% to 15% over the faster KFS: tetris's most,
KAudio adding each sample to the speaker's ring by peekb and pokeb,
and the rows of its drawing checked in ML. speed.counts recorded with
KFS by blocks alone.

**The checks on tiny-machine, a few loops unchecked (2026-12-08).** The
author: "variants of the peek like unsafe_peek that does not do the
check, so for the few places where it really matters performance wise,
we use the unsafe unchecked version". KRaw's unsafe_peekb,
unsafe_pokeb, unsafe_row_copy and unsafe_row_fill have the checked
ones' types (a cap and an area) and no check; a function checks its
range once by KRaw.inside() and loops unchecked. Where is said in
analyze.dl, not in the code (an attribute would need both MLs and the
analyzer to read it): may_be_unchecked lists KAudio's mix and
add_samples (each sample at ring + (at + i) land (size - 1)) and
KGraphics's draw_mixed (each row the first's and k widths), and a use
elsewhere is a `rule:` report (its curried bodies, mix'''', led back to
mix by `inner`). Against the kernel before KFS by blocks:

| | grep | pipes | tetris |
|-|------|-------|--------|
| every access checked | -16.6% | -10.2% | +6.5% |
| KAudio's samples checked once a sound | -16.6% | -10.2% | +2.5% |
| and draw_mixed's rows once a rectangle | -16.6% | -10.2% | -2.7% |

The checks cost 5% to 9% over KFS by blocks alone; kept, the kernel
still faster than before this step. speed.counts recorded with them.

## What it does not do

- **How a part fails**: a driver may still raise, loop, take all the
  memory, or hold a lock forever. Those are plan_kernel_analyses.md's
  K4 to K7 (an interrupt that sleeps, a lock held, a leak, an escape
  that panics): the two plans complement each other.
- **The core itself**: Machine, Mmu, Fault, Proc and Main hold every
  power; their bugs are anyone's. The plan makes that list short and
  known, it does not empty it.
- **The C runtime and the compilers**: trusted, as for every program.
  mini-ml's own build of the kernel checks no Kcap: a kernel that only
  mini-ml has compiled (on the card, make self) is as checked as the
  last dune typecheck of its sources.
- **Shared data that is not a power**: a module's mutable global that
  another module can name is authority too (C6's process table is one).
  The rest are found by reading the survey's modules' `.mli`s, not by
  this plan's types.
- **Revocation**: a capability given cannot be taken back. Not needed
  while the kernel gives each only at boot.

## Prior art

- Singularity (Hunt, Larus et al., 2007): software-isolated processes,
  one address space, separated by a safe language and its verifier.
- Tock OS (Levy et al., SOSP 2017): an embedded kernel in Rust, its
  drivers ("capsules") in safe Rust only, and its capabilities
  zero-sized types that only the board's main may make. The closest to
  this plan: types, made at boot, no run-time cost.
- Theseus OS (Boos et al., OSDI 2020): a Rust kernel whose isolation is
  the language's ("intralingual").
- Linux's sparse (`__user`, `__iomem`): address spaces as annotations a
  checker reads, C5's idea without a type system to hold it.
- seL4 and KeyKOS: capabilities checked by the kernel at run time, for
  processes outside it; CHERI: in the hardware, for C. The road not
  taken here: the kernel's own code is OCaml, the language suffices.
- The object-capability discipline (Mark Miller's E, 2006): authority
  only by reference, and a closure holding a power as the way to hand
  over less of it (decision 4's closures, decision 5's operation kept).
