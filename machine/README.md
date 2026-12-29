# machine/

This directory holds m-IX's two emulators of an ARM machine. They
share their processors and differ in what they put around them:

| program | what it runs | what is around the processor | lines |
|---|---|---|---:|
| **mini-5i** (`machine/`) | one ARM program: a Linux ELF, or a Plan 9 a.out | nothing: a system call is answered with the host's own files and processes | about 4,900 |
| **mini-qemu** (`machine/raspberry/`) | a whole system: mini-9pi, xv6, Oberon, Squeak... | a Raspberry Pi 1, 2 or 4: its interrupts, timer, serial line, SD card, USB, screen and sound | about 4,900 |

In mini-5i the program's kernel is the emulator itself, and the
program sees no device. In mini-qemu the kernel is a guest like any
other code, and it finds the devices at their addresses, as on the
real board. Plan 9 has the first kind in `5i`, and QEMU has both,
`qemu-arm` and `qemu-system-arm`.

## The folders

What the two emulators share is the library `ix_machine`:

- `core/`: `Bits`, a word of 32 or 64 bits in an int, and `Memory`,
  the address space with its RAM and its devices;
- `arm32/` and `arm64/`: the two instruction sets, each with its
  state, its instructions and its MMU. mini-5i does not use the MMUs,
  since a process sees only its own addresses;
- `compat/`: the printer of an instruction, for `-t` and for the tests.
  It prints as objdump does, so that the two can be compared.

mini-5i adds `process/` (the ELF loader, and Linux's and Plan 9's
system calls), and `Cpu`, `CLI` and `Main` at the top.

mini-qemu is the library `ix_raspberry`, over the first one, with a
folder for each kind of device (`boards/`, `interrupts/`, `timer/`,
`serial/`, `storage/`, `usb/`, `video/`, `sound/`), the other end of
its network cable (`peer/`), and what looks at the guest from outside
(`observe/`). `hosts/` has the program for each host: `unix/`, `sdl/`
for its window, and `web/` for the page. The headers of `dune` and
`raspberry/dune` say what each module is.

## Running them

    bin/mini-5i hello             a program; -t prints each instruction
    ./mini-pi mini-9pi            a kernel, built and then booted by mini-qemu
    ./mini-pi -q mini-9pi         the same kernel under QEMU, to compare

`mini-5i -h` and `./mini-pi -h` list the rest.

## The tests

`make test` runs the quick ones. `tests/` checks the processors
(their decoder against objdump, random blocks of instructions, Plan 9's
programs), and `raspberry/tests/` checks the boards by booting kernels
on them. The recorded screens of mini-9pi's sessions are in
`kernels/9pi/tests/`, and are compared under both QEMU and mini-qemu.

## What to read

- [notes_arm.md](../docs/tutorials/notes_arm.md) and
  [notes_pi.md](../docs/tutorials/notes_pi.md) explain the processor
  and the board;
- [mini-qemu.md](../docs/manuals/mini-qemu.md) is the user's manual;
- [plan_arm.md](../docs/plans/done/plan_arm.md) and
  [plan_pi.md](../docs/plans/done/plan_pi.md) say why they are made
  this way.

The other two systems have a machine of their own design, smaller than
an ARM: t-IX's is [`tiny/TinyMachine/`](../tiny/TinyMachine/), a RISC
machine, and u-IX's is [`micro/machine/`](../micro/machine/), a stack
machine.
