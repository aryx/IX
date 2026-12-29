# u-IX under t-IX under m-IX: how the levels run, and where they are sped up

ix's three systems can run one inside the other. This note explains how
each level runs the one above it, what each level costs, and which
optimizations exist at which level, in which build. The plans hold the
history and the measurements; this note is the map:
[plan_nested_emulators_speed.md](../plans/done/plan_nested_emulators_speed.md)
(the speed work),
[plan_tiny_under_mini.md](../../tiny/docs/plans/done/plan_tiny_under_mini.md)
(t-IX on mini-9pi) and
[plan_micro_under_tiny.md](../../micro/docs/plans/done/plan_micro_under_tiny.md)
(u-IX on tiny-kernel).

The numbers come from those plans, as of 2026-12-21, on the Linux
machine (an Ampere Altra, arm64, which also runs arm32 programs).

## The stack

    Linux or macOS
      mini-qemu (machine/raspberry/), a Raspberry Pi in OCaml      or QEMU, or a real Pi
        mini-9pi (kernels/9pi/), m-IX's Plan 9 kernel
          tiny-machine, built by mini-ml for Plan 9        (tiny/TinyMachine/hosts/mix/)
            tiny-kernel, t-IX
              micro-machine, a t-IX program built by tiny-ml (micro/machine/hosts/tix/)
                u-IX

A level can also be dropped, to run an upper level on a faster lower
one. The two most used shortcuts are these:

- **t-IX on the host.** tiny-machine is built for Linux or macOS, by
  dune (`bin/tiny-machine`) or by mini-ml (`tiny-machine-jit`). Then
  the stack is host, tiny-machine, tiny-kernel, micro-machine, u-IX.
- **u-IX on the host.** micro-machine is built for Unix by dune
  (`micro/machine/hosts/unix/`). Then the stack is host, micro-machine, u-IX.

## What each level is

Each machine is an interpreter written in OCaml: a loop that decodes
and runs one instruction of the level above at a time.

| level | the machine | its CPU | the code that runs the CPU | built by |
|---|---|---|---|---|
| m-IX | mini-qemu | ARM (a Pi 1's ARMv6, a Pi 2's ARMv7) | `machine/raspberry/` (Board.turn, Arm32_fast) | dune, for the host |
| t-IX | tiny-machine | tiny-cpu, a RISC of ix's own | TinyMachineCPU, TinyMachineDevices | dune for the host; mini-ml for Linux arm32 or Plan 9 |
| u-IX | micro-machine | micro-cpu, a stack machine | micro/machine/Machine.ml | dune for the host; tiny-ml for t-IX |

Below u-IX, a program runs on micro-cpu, interpreted by micro-machine.
Under t-IX, micro-machine is itself a tiny-cpu program, interpreted by
tiny-machine. Under m-IX, tiny-machine is itself an ARM program,
interpreted by mini-qemu (or run by a real ARM processor on a Pi). So
the costs multiply:

| one instruction of | costs, below | measured where |
|---|---|---|
| micro-cpu, interpreted by micro-machine on t-IX | 240 to 290 tiny-cpu instructions | micro-machine.texe on tiny-machine |
| tiny-cpu, interpreted by tiny-machine on Plan 9 | about 450 ARM instructions | tiny-machine (mini-ml's build) on mini-9pi |
| ARM, interpreted by mini-qemu | about 150 host cycles (14.7 million a second) | mini-qemu, release build |

With the interpreters alone, a u-IX instruction under the whole stack
on mini-qemu costs about 100,000 ARM instructions: about 85 u-IX
instructions a second, so a one-line phrase at u-IX's console takes
more than an hour.

There are two ways out, and ix uses both:

- **A JIT at a level.** That level translates the upper level's code to
  its own processor's instructions, so the upper code no longer goes
  through the interpreter's loop.
- **A lower level runs an upper level's CPU** ("cross-layer"). The
  upper machine hands its registers and memory down, through a system
  call and a device, to a lower machine. The lower machine runs the
  same instructions with its own, faster code, then hands the
  registers back. This is how KVM works: `KVM_RUN` runs the guest on
  the real processor until it touches a device, and QEMU, in user
  space, does that device's work.

## The optimizations, level by level

### mini-qemu (m-IX's machine)

mini-qemu is still an interpreter of ARM32, 5 to 6.5 times slower
than QEMU, but it can run tiny-cpu itself for tiny-machine:

- `/dev/tinycpu` (`mini-qemu -tinycpu`, `machine/raspberry/accel/Tinycpu`): a
  device of mini-qemu's, a control page then tiny-machine's 256 MB. A
  store to its run word runs TinyMachineCPU natively, in OCaml on the
  host, for k instructions in a stretch's window, through the same
  hook as tiny-machine's JIT (TinyMachineDevices.jit). mini-9pi maps it
  into tiny-machine's process as a segment of the class "tinycpu"
  (Physical: its pages the device's), and tiny-machine on Plan 9
  (TinyMachineMixCpu) uses it when the segment attaches: its memory
  is the segment (a Bigarray over its address, Array1.at) and the
  JIT's hook the device's run. Under QEMU or on a Pi the class is
  refused and nothing changes. This is t-IX's `microcpu` idea one
  level down (in t-IX a system call and a device of tiny-machine's).
  With `-tinycpu` the Pi 2's RAM in mini-qemu is 257 MB smaller (m-IX
  687 MB).
- tiny-machine on Plan 9 reads its disks as tiny-kernel uses them, 64
  KB at a time, straight into the images (Unix.read_bigarray), not
  their 58 MB before the boot: that read was most of t-IX's start
  under mini-qemu.

t-ix typed to ls's answer under mini-qemu (the Pi 2, m-IX's boot
apart): about 105 s with `-tinycpu`. Not done: an arm64 back end, a
JIT translating ARM32 to the host's code.

### tiny-machine (t-IX's machine)

| optimization | what it does | where | in which builds |
|---|---|---|---|
| the JIT | tiny-cpu's code translated to ARM32 code, run natively; blocks chained through a table; the interpreter for what the JIT leaves (system calls, devices, pages) | `tiny/TinyMachine/jit/arm32/` (TinyMachineJitArm), `-jit` | `tiny-machine-jit`, mini-ml's arm32 build, for Linux (`make jit` in tiny/) and for Plan 9 (`mini-mk O=5 OS=plan9`) |
| the window's rate | with `-jit`, the host's speed is measured by the JIT, so a window's clock runs at the JIT's pace | TinyMachineMain | `tiny-machine-jit` |
| batched ticks | the main loop runs a stretch of instructions between looks at the devices; on arm32, 0x40000000 had made it run one at a time | TinyMachineDevices.ticks | all |
| registers in a Bigarray of Int32 | no Int32 allocated per register access; the JIT's code reads them directly | TinyMachineCPU | all |
| the `micro_dev` device | runs micro-cpu for micro-machine (below) | `tiny/TinyMachine/accel/` (MicroCPU) | all but the web page's |

The JIT runs only where the host processor speaks ARM32: Linux on an
arm64 that has the 32-bit mode (the Linux machine, not Apple's
processors), the Pi 1 and Pi 2 under mini-9pi, and mini-9pi under QEMU
or mini-qemu. On the Mac, `bin/tiny-machine` is the interpreter.

### tiny-kernel (t-IX)

One system call, `microcpu` (30), added for the level above. It
passes micro-machine's registers and memory to tiny-machine's
`micro_dev` device (eight words at -112(r0)) and copies the result
back. It returns -1 when the machine has no such device, or when the
memory is not in one piece (with tiny-kernel's pages), and
micro-machine then interprets alone. Its glue is the usual one for a
system call: `runtime/c/sys.s`, `user.h`, `runtime/ml/mlsys.c`, and
TinyLibSystem.microcpu.

### micro-machine (u-IX's machine)

micro-machine's step function is unchanged. What changed is who runs
the steps:

    micro-machine (on t-IX)      tiny-kernel            tiny-machine (on the host)
    Machine.run_by m native
      native m: the registers --> microcpu (30): -----> micro_dev: MicroCPU.run,
      and u-IX's memory           the memory's          the same Machine.ml, its
                                  address, the          memory tiny-machine's,
                                  device's words        until an IO, a HALT, a
                                                        fault, or a million
      Machine.step m: <---------- the registers, <----- instructions
      the IO, on t-IX             the count

- `Machine.ml` reaches its memory only through a `MachineWord` module, one
  per host: `bytes` for micro/'s own hosts (unix/, tix/, web/), and
  tiny-machine's memory with an offset for tiny-machine
  (`tiny/TinyMachine/accel/MachineWord.ml`). The same code therefore runs at
  both levels, and a run gives the same result either way.
- MicroCPU sets TinyMachineDevices.microcpu when it is linked, as the
  JIT's unit sets its own hook. Nothing names it, so a tiny-machine
  built without that folder has no micro-cpu (the web page's). dune
  links the folder's library; mini-mk's builds include its
  `mkmicro`.

micro-machine has a JIT too, on the host: `micro-machine-jit` (mini-ml,
arm32, `make jit` in micro/; `micro/machine/jit/arm32/`), beside its web
page's in JavaScript. It keeps the stack machine's words in registers
within a block. u-IX boots in 2.3 s by it on the Linux machine, against
17 s by the interpreter (597,856,900 instructions). The micro-cpu device
above does not use it yet: tiny-machine-jit still interprets u-IX's
instructions.

## Which build has what

| tiny-machine build | where it runs | JIT | micro-cpu device |
|---|---|---|---|
| `bin/tiny-machine` (dune, OCaml) | Linux, macOS | no | yes |
| `tiny-machine-jit` (mini-ml, arm32, `make jit` in tiny/) | the Linux machine | yes (`-jit`) | yes |
| tiny/mkfile's tiny-machine (mini-ml, Linux) | Linux | no | yes |
| mini-9pi's card, `/bin/tiny-machine` (TinyMachineMix) | mini-9pi | no | yes |
| mini-9pi's card with NESTED=1, `/bin/tiny-machine-jit` (the top mkfile's Plan 9 build) | mini-9pi | yes (`-jit`) | yes |
| t-ix.html (js_of_ocaml) | a browser | no | no |

The card's `t-ix` runs tiny-machine-jit with `-jit` (`t-ix -nojit`
runs the interpreter). It boots t-IX from `/usr/pad/tiny/u-ix.img`,
t-IX's root disk with u-IX ready on it (`make tix-disk` in micro/,
`micro/tix_disk.sh`): u-IX booted natively and saved at its console
and at its screen, since its boot takes hours on t-IX, and `u-ix` in
t-IX's home, an rc script that resumes one. These three are on the
card only with NESTED=1 (`make run-nested` or `make run-window-nested`
at the top, `make card NESTED=1` in kernels/9pi, which writes
card-nested.img), since u-ix.img takes a few minutes to make. Without
it, `make run-window`'s card has no t-IX image at all (they are
tiny-ml's work), and the everyday card (`make card`) has t-IX's images
and the plain tiny-machine.

## What it gives

Measured on the Linux machine (`micro/tests/tiny_long.sh`, whose three
checks pass in each case):

| u-IX under t-IX, on | a phrase at u-IX's console | micro-ml, then the phrase | u-IX's window |
|---|---:|---:|---:|
| `bin/tiny-machine`, before | 37.7 s | 88.0 s | 13.8 s |
| `bin/tiny-machine`, micro-cpu | 11.7 s | not run | 13.7 s |
| `tiny-machine-jit -jit`, before | 2.9 s | 6.4 s | 1.8 s |
| `tiny-machine-jit -jit`, micro-cpu | 1.9 s | 5.4 s | 1.8 s |

With the micro-cpu device, u-IX's own instructions cost almost nothing.
What remains is micro-machine resuming u-IX's 6 MB saved state (the
runtime's copies), and the window's drawing.

t-IX alone:

| | before | now |
|---|---:|---:|
| `make self` (t-IX builds itself) | about 30 min natively, on 4 cores | 278 s with `make self-jit`, 1 core |
| tiny-kernel on mini-9pi, a session (`session-card-tiny`), QEMU's raspi1ap | 37 s | 28 s with tiny-machine-jit |
| the same, mini-qemu | 620 s | 272 s with tiny-machine-jit |

Three levels deep, the phrase `Utils.wc (Utils.cat ...)` resumed from
a saved u-IX (a session's time, less the same session without the
phrase; mini-9pi on QEMU's or mini-qemu's Pi 1, tiny-machine-jit
`-jit`):

| | QEMU | mini-qemu |
|---|---:|---:|
| before micro-cpu | 84 s | 1,590 s |
| micro-cpu | 29 s | 621 s |

The card's commands, from mini-9pi's prompt on the Pi 1 (2026-12-21,
the read_file below included):

| | QEMU | mini-qemu |
|---|---:|---:|
| `t-ix`: t-IX booted | 43 s | 280 s |
| `u-ix`: u-IX's disk copied, its message | 22 s | 285 s |
| `1 + 2` typed: u-IX resumed, its answer | 16 s | 366 s |

Most of what is left is t-IX's own work while micro-machine reads its
6 MB state. TinyLibSystem.read_file now reads a file into one string
of its size (natively the phrase's session 11.7 s to 6.3 s, by the JIT
1.9 s to 1.2 s).

## How to run each

| what | command |
|---|---|
| t-IX on the host | `make run` in tiny/ (`make run-window` for its window) |
| t-IX on the host, by the JIT (Linux arm64) | `make run-jit` or `make run-window-jit` in tiny/ |
| u-IX under t-IX on the host | `make run-window-nested` in tiny/ (`make run-nested` for the console), by the JIT on Linux arm64; at t-IX's prompt, `u-ix -window` (or `u-ix`, then a phrase) |
| u-IX on the host, by the JIT (Linux arm64) | `make run-jit` or `make run-window-jit` in micro/ |
| t-IX building itself, by the JIT | `make self-jit` in tiny/ |
| u-IX under t-IX, checked | `make test-long` in micro/ (micro/tests/tiny_long.sh); `TM=` gives tiny-machine, for example `TM="_mk/5/tiny/tiny-machine-jit -jit"` |
| t-IX under m-IX, under QEMU | `make -C kernels/9pi check-card-tiny`, or at the card's rc: `t-ix` (`tiny/TinyMachine/hosts/mix/t-ix.rc`) |
| u-IX under t-IX under m-IX | `make run-window-nested` at the top (QEMU's Pi 2, the card to build ix on, with `t-ix` and t-IX's disk with u-IX ready on it; `make run-window` leaves them out), rio, a window: `t-ix -window`; at t-IX's prompt, `u-ix -window` (or, at the console, `t-ix`, then `u-ix`, then a phrase); `t-ix -window`'s window shows t-IX's console until a program draws on t-IX's screen, and F1 switches between the two |

## What is next

- `/dev/tinycpu` in mini-9pi and mini-qemu, after measuring tiny-kernel's
  boot under mini-qemu and how often it leaves tiny-cpu for a device or
  a trap.
- tiny-machine on Plan 9 sleeping while its core sleeps (`wfi`), so an
  idle t-IX does not keep m-IX busy.
- What is left of the resume's cost in micro-machine on t-IX, and the
  phrase's time under mini-qemu since read_file was sped up.
