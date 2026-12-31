# The boot of u-IX: the image, the kernel and the system

u-IX has no kernel binary and no executable files. One image runs on
micro-machine, and everything else is compiled from source by that
image, from the disk, at each boot. This page says what is in the
image, what it loads, and how the two meet, since the same module
names (`List`, `Cap`, `Files`...) are in both. Each module's header
says the rest: `kernel/image/Boot.ml`, `Load.ml`, `Toplevel.ml`,
`Heap.ml`, and `kernel/Command.ml`.

## The words

- **The image** (`boot.img`): micro-ml's compiler, the library, the
  kernel's modules, the loader, the toplevel and Boot, compiled by the
  host's micro-ml into one file of words. It is what micro-machine
  runs.
- **The kernel**: no program of its own. It is the modules of
  `kernel/`, the drivers of `kernel/devices/` and the services over
  them (Mem, Cap, Thread, Files, Command), and the image's own modules
  of `kernel/image/` (Heap, Load, Toplevel, Boot), which only the
  image has.
- **The system**: what the image loads from the disk, the modules that
  the disk's file `init` lists. The library and the kernel again, then
  the network, the graphics, the interface, the applications, and
  Desktop (or Console) last.

## What is in the image, what is loaded

```
host: micro-ml -L micro/lib -L micro/kernel  machine/Opcode.ml compiler/*
        kernel/image/Load.ml Toplevel.ml Boot.ml  ->  boot.img
      (-L: each module of the directory's order file, in that order)

boot.img, compiled by the host           loaded by Load, from the disk
+---------------------------------+      +------------------------------+
| lib/       Stdlib, List, ...    |      | lib/      Stdlib, List, ...  |
| kernel/    Mem, Cap, Thread,    |      | kernel/   Mem, Cap, Thread,  |
|            Files, Command,      |      |           Files, Command,    |
|            devices/*            |      |           devices/*          |
|            image/Heap           |      |           (not Heap)         |
| compiler/  Lexer ... Compile    |      | graphics/, ui/, apps/, ...   |
| image/     Load, Toplevel, Boot |      | system/    Desktop           |
+---------------------------------+      +------------------------------+
   the main: Boot                           each run as it is loaded
```

The two sides do not see each other's modules: a loaded `List` is not
the image's `List`, and a loaded `Cap.disk` is not the image's type of
the same name. The image's compiler checks and links the loaded
modules against each other only (`Load`), so the loaded system is a
program of its own, made at the boot from its sources.

Heap is the one kernel module that is not loaded again: there is one
collector, the image's, and it collects for both sides. The loaded
modules' globals are made its roots when they are loaded
(`Heap.add_roots`), unless all are functions, as a phrase's is
(`Compile.has_values`).

## The memory

```
0            the image: its words 0 to 9 (machine.md), then its code
             and data
image's end  the heap: two halves, the blocks of both sides
code_lo      the code area: the collector's variables, then each
             loaded module's code, globals and strings
limit        the stack, down from the memory's end
```

The code area is a fifth of the memory between the image's end and
the stack (`Heap.code_lo`): the whole system's code, some 650 KB,
must fit in it, with 7 MiB (t-IX's most), as must a module loaded again from a pane
(`Edit.load`), which takes new room and never gives the old back.

## The steps of a boot

```
make run, or a test
  host.sh's boot_image: the host's micro-ml writes boot.img
  host.sh's system_input: the console's input, made of
    each source file: its name, its number of lines, its lines
    init: the list of the modules to load, one per line
    an empty line
  run.sh: micro-machine -d disk boot.img < that input
    |
    Boot, the image's main
    1. Cap.boot (): the image's capabilities
    2. the disk formatted if it is new (Files.format)
    3. each file on the console written to the disk (Sources), over
       the one of the same name
    4. init read from the disk
    5. the toplevel made and served at the kernel's entry (below)
    6. each module of init loaded (Load.load): compiled against the
       ones before it, written in the code area, its globals made
       roots, then run
         ... lib/, kernel/, graphics/, ui/, apps/, games/, ...
         Desktop: its initialization is the loop, and never returns
         (or Console's, which reads the terminal's next lines)
```

A boot without files on the console loads what the disk already has
(`tests/boot.sh` boots twice, the second time from the disk alone),
and `make run` keeps its disk from one run to the next, writing the
system's files again over their old copies.

## The kernel's entry: how the loaded system reaches the toplevel

A phrase clicked in a pane must be compiled against every module
loaded, which only the image's compiler knows: its tables are the
loaded modules' (`Load.t`). But the loaded Desktop cannot name the
image's Toplevel, which is on the other side. So the machine keeps one
word for them, the kernel's entry (`Mem.entry`, device 1):

```
Boot (image)                                 Desktop (loaded)
  Toplevel.serve t                             Command.run phrase
    the five functions of the toplevel           Mem.entry ()
    (eval, value, answer, names, load)  ---->    the word's tuple,
    as a tuple, its address in a word            its eval called
    of the code area, that word's                on the phrase
    address given to the machine
```

The word is in the code area, which the collector keeps up to date, so
the tuple's address holds when the tuple moves. A call through it is
an ordinary call, not a trap: u-IX's system call is a function call in
the one address space (`kernel/Command.ml`).

## The same image, other ways

- **micro-ml compiling itself** (`tests/self.sh`): init loads the
  library, Mem, Cap, Disk, Files and the compiler's modules as a
  program, MicroMLUix, which reads its sources from the disk and writes an
  image there: the same bytes as the host's micro-ml writes.
- **On t-IX** (`tix_disk.sh`, `tests/tiny_long.sh`): micro-machine
  boots u-IX on the host and saves the machine's state (`-save`),
  twice: at the console's first read and at the screen's first wait.
  t-IX's micro-machine resumes one (`-resume`, the `u-ix` script)
  instead of booting, which would take hours there.
- **The tests**: `tests/screen.sh` and the others boot the same image
  with their own init (the modules a scenario needs) and events.

## What the boot drops

t-IX boots a kernel that execs programs from files: an object format,
a linker, executables, processes (`tiny/TinyKernel/`). u-IX keeps one
address space and one compiler: a module is compiled when it is
loaded, and runs in place. What that costs and buys is in
`layers.md`, "Separate compilation and linking" and "Processes,
system calls, memory protection".
