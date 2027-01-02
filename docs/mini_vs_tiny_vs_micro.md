# Mini, tiny, micro: the same system three times

ix is one system written at three sizes: m-IX (the mini programs), t-IX
(the tiny ones) and u-IX (the micro system). This page puts them side
by side, program by program, to show what each size adds to the one
below it.

The columns go from the smallest to the largest, so that a row reads as
a story: **micro** is the least that works, the **tiny** column says
what t-IX adds to it, and the **mini** column what m-IX adds to t-IX. A
row in bold is a program. The rows under it that start with ↳ are
parts of it, or features worth comparing on their own, such as the
fonts or a compiler's inlining.

| | micro (u-IX) | tiny (t-IX) | mini (m-IX) |
|---|---|---|---|
| lines, without the header comments | 12,300 | 41,500 | 197,300 |
| what it is | the whole system in one program and one language | each program's idea, its formats and interfaces redesigned | faithful twins of Plan 9's programs, and more |
| what limits it | whole layers are removed, as in Oberon | compatibility is dropped | the original's behaviour is kept, often byte for byte |
| the machine it runs on | micro-machine, a stack machine | tiny-machine, a RISC machine of our own | a Raspberry Pi, real or emulated |
| the languages it is written in | u-ML | ML, and some C and assembly | OCaml, and some C and assembly |

The line counts on this page are those of `make loc` and
`make loc-readme` on 2026-12-29, and u-IX's on 2026-12-31. For one
file of u-IX, they are the file's lines without its header comment. A
count is given where a program has files of its own; "none" means that
the system has no such program.

The sizes are not strictly nested. In some places a smaller system has
something that a larger one lacks, and
[the last section](#where-the-smaller-system-has-more) lists them.

## The machine and the kernel

| program | micro | tiny adds | mini adds |
|---|---|---|---|
| **the machine's emulator** | [micro-machine](../micro/machine/), 450 lines | [tiny-machine](../tiny/TinyMachine/), 3,000 lines, and tiny-cpu, the CPU alone | [mini-qemu](../machine/raspberry/), 4,900 lines, a whole Raspberry Pi, and [mini-5i](../machine/), 4,900 lines, for one ARM program |
| ↳ the processor | A stack machine: loads, stores, jumps and arithmetic on the top of a stack. It has no general registers. | 16 registers of 32 bits, one instruction format, and no flags. | Real ARM, 32 and 64 bits, so the same binary runs on real hardware and under QEMU. |
| ↳ translated as it runs (a JIT, not counted above) | To ARM when m-IX hosts it, and to JavaScript in [its web page](u-ix.html). | The same two. | mini-qemu's to JavaScript only, in [its web page](m-ix.html). mini-5i only interprets. |
| ↳ protection | None. The language's types protect the memory. | Two modes, traps, and a window (base and bound) around each program's memory. Pages are there too. | The Pi's own MMU and processor modes. |
| ↳ interrupts | None. The machine waits for an event when the program asks it to. Only traps: a timer that counts instructions, which stops a command too long and samples for the profiler, and breakpoints, addresses the kernel gives, for the trace. | A timer and an interrupt per device, so a kernel can preempt a program. | The Pi's interrupt controllers and timers. |
| ↳ cores | One. | Several, each on a core of the host if wanted. | The four cores of the Pi 2 and the Pi 4. |
| ↳ devices | A console, a disk, a screen, the keys and the mouse, a wire that carries IP packets, a clock that gives the date, and a speaker. | A second disk. Each device is still a few words of memory, designed with the kernel. | The real ones: the UART, the SD card, USB (keyboard, mouse, network), the framebuffer, and sound by PWM. |
| **the kernel** | [micro/kernel](../micro/kernel/), 1,500 lines, linked with everything else | [tiny-kernel](../tiny/TinyKernel/), 6,500 lines | [mini-9pi](../kernels/9pi/), 22,200 lines, which runs Plan 9's own programs |
| ↳ processes | None. Everything is in one address space, and threads take turns by yielding. A loop that never yields stops the system. | Processes with fork, exec, spawn, pipes and kill, preempted by the timer. | Plan 9's `rfork`, which chooses what a child shares; notes; semaphores; and `/proc`. |
| ↳ system calls | None. A call to the kernel is a function call. | A small set of its own. | Plan 9's, with its binary interface. |
| ↳ memory | One heap with a collector. | One block per process, of a size fixed when the program is linked. Shared text, or pages, can be chosen at boot. | Pages given at their first touch, and segments shared between processes. |
| ↳ several cores | No. | Core 0 runs the kernel, and the other cores run programs only. | Any core can enter the kernel, one at a time, under one lock. |
| ↳ protection between programs | A capability is a value of an abstract type (`Cap.disk`), and only the boot makes one. | The machine's window around each process. | One page table per process, and a name space per process. |
| ↳ capabilities | Seven types in [Cap](../micro/kernel/Cap.ml), one per device: `Cap.disk`, `Cap.read` (the disk read only), `Cap.screen`, `Cap.input`, `Cap.net`, `Cap.clock` and `Cap.audio`. A function takes each one it uses as an argument, so `ls /bin` shows `cat : Cap.read -> ...`. micro-ml lets no module make one, and [analyze.dl](../micro/kernel/analyze.dl)'s nine rules keep `Mem` and the IO instruction in the kernel, check that every way to a device asks for a capability, that no function holds one it does not use, and that the library checks its indexes ([README](../micro/README.md#capabilities)). | The program's rights on the system, not devices: `Cap.open_in`, `Cap.stdout`, `Cap.fork`... A function asks for several in one object type, `< Cap.open_in; Cap.stdout; .. >`, which OCaml checks in dune's build and tiny-ml erases. `make check`'s `-caps` reports what a function holds but may not need ([caps.txt](../tiny/tests/checks/caps.txt)). Inside tiny-kernel, `Kcap`'s capabilities type the memory's areas and the devices' words ([KMachine](../tiny/TinyKernel/machine/KMachine.mli), [analyze.dl](../tiny/TinyKernel/analyze.dl)). | The same library for every program of ix, from the assembler to the shell, each starting with `Cap.main` ([Cap.mli](../lib_core/system/Cap.mli)). mini-ml passes them but does not check them: OCaml has. `-caps` has its own [caps.txt](../tests/checks/caps.txt). Stdlib's `print_string` asks for nothing, so code can still go around the capabilities: xix checks that convention with a Semgrep rule. |
| ↳ booting | The image is the kernel and micro-ml. Its [boot](../micro/kernel/image/Boot.ml) makes a file system on an empty disk, then compiles and runs the modules that the disk's file `init` lists. The last one loaded is the system's loop. | The image is the kernel followed by the programs' files. The [kernel](../tiny/TinyKernel/TinyKernel.ml) mounts the disk as the root, in a union with the image's files, and starts `/bin/sh`. | The Pi's firmware reads `config.txt` and loads the kernel, its first programs inside it. The kernel runs [boot.rc](../kernels/9pi/conf/boot.rc), which binds the devices, mounts the card and starts `rc` at the console. |
| **the file system** | [Files](../micro/kernel/Files.ml), 180 lines | [KFS](../tiny/TinyKernel/files/KFS.ml), in the kernel | mini-9pi's [filesystems](../kernels/9pi/filesystems/) |
| ↳ on the disk | A flat directory of 256 names at most. A file is one run of sectors, read and written whole. | Inodes, indirect blocks, real directories and hard links. | xv6's format, FAT for the SD card's boot partition, and any file server through 9P. |
| ↳ after a crash | The directory and the bytes can disagree. | Nothing is written over, and a commit is one block, so the disk is always consistent. Each boot's files stay in `/dump`. | No log, as a deliberate simplification: here the tiny one does more. |
| ↳ name space | One list of names. | One tree, the union of the disk and the boot image. | Plan 9's `bind` and `mount`: each process builds its own tree, and devices are files in it. |
| **the network** | [micro/kernel/net](../micro/kernel/net/), about 600 lines for the stack | [KNetwork](../tiny/TinyKernel/devices/KNetwork.ml), in the kernel | mini-9pi's [ip](../kernels/9pi/network/ip/), and [lib_networking](../lib_networking/), 6,200 lines with its programs |
| ↳ protocols | IP, ICMP's echo, UDP, DNS and TCP. | It takes another road: IP, the echo, UDP and DNS, but Plan 9's IL in place of TCP. | Ethernet, ARP, TCP and UDP behind `/net`; then 9P, TLS 1.3, HTTP with cookies and connections kept open, SMTP and IMAP. |
| ↳ clients and servers | `ping`, `get` and the web pages. It only dials out. | `put`, and `httpd`, which serves files. | mini-curl, mini-httpd (on the host), and file servers over 9P. |
| **sound** | [Speaker](../micro/kernel/devices/Speaker.ml), 20 lines: a program gives samples, or asks for a square wave of a pitch and a length. 8,000 samples a second, 8 bits. | [KAudio](../tiny/TinyKernel/devices/KAudio.ml): a program sends a recipe of five numbers (wave, pitch, slide, length, volume), and the kernel makes and mixes the samples, at the same rate. | [lib_audio](../lib_audio/), 8,500 lines: a synthesizer with filters, envelopes and effects. The kernel takes samples only: 44,100 a second, 16 bits, two channels. |
| ↳ files played | Its own scores: [Music](../micro/apps/Music.ml), 170 lines, plays a tune whose notes are words in a text. | WAV, decoded as it plays. | MOD, MIDI, MP3, ABC and WAV, and films. |

## Doing several things at once

Each size answers this question differently, and each answer follows
from what the size keeps.

| | micro | tiny | mini |
|---|---|---|---|
| between programs | Nothing: there is one program. | Processes, preempted by the timer, and pipes. | The same, with Plan 9's `rfork`, notes and `/proc`. |
| inside a program | Threads that take turns by yielding ([Thread](../micro/kernel/Thread.ml), 130 lines). A device's wait yields to the others. | Nothing: one loop, which waits for all its sources at once with the kernel's call `ready`. | Threads that take turns, and channels ([lib_core/concurrency](../lib_core/concurrency/)), as Plan 9's libthread inside one process. |
| waiting for several sources | Each thread polls its own device and yields. | `ready`: the mouse, the keys and any pipes, in one call. | One process per source, each blocked in its read and writing to a pipe; the threads receive on channels. Plan 9 has no `select`. |
| the window system | Panes inside the one program, drawn by its loop. | [tiny-windows](../tiny/TinyWindows.mli): one loop over `ready`. | [mini-rio](../windows/rio/): a thread for each window, as rio has. |

**u-IX needs threads because it has no processes.** Everything runs in
one address space, so a thread is the only way to fetch a web page
while the panes stay live. Its threads are what its processes would
have been, and they cost 130 lines.

**t-IX has no threads, by choice.** It keeps Plan 9's idea that
programs are what run at the same time, and connects them with pipes.
Inside a program it drops rio's threads and channels for one loop over
`ready`, a small `select` that its kernel provides. Threads in t-IX
would be a second way to do what processes already do, and no t-IX
program needs them: the window system, the browser and the network
tools are each one such loop. So t-IX would add them only if a program
showed the need (`tiny/docs/plans/plan_tiny_udp_dns.md`, "Later:
threads in t-IX").

**m-IX has both, because Plan 9 has both.** Its programs keep their
originals' structure, so mini-rio is written as rio is: a thread per
window, talking on channels, with processes waiting in the system for
it.

## The languages and the toolchain

| program | micro | tiny adds | mini adds |
|---|---|---|---|
| **the ML compiler** | [micro-ml](../micro/compiler/), 3,000 lines | [tiny-ml](../tiny/TinyML/), 5,200 lines | [mini-ml](../languages/ml/), 13,900 lines, its runtime in C included |
| ↳ the language | Functions, variants, records, exceptions, references, patterns with guards. A toplevel definition must have its type written. | Types inferred everywhere, polymorphic local `let`, interfaces (`.mli`), `open` and module aliases, `let*`, and `Printf` with a literal format. | Floats, labeled arguments, nested modules, character ranges, derived printers (`[@@deriving show]`) and a form of type classes. None of the three has functors, objects or GADTs. |
| ↳ syntax extensions | None. | `type t = [%mli]` (the declaration taken from the `.mli`), `[%s "r" ^ (n : int)]` (a string cut in a pattern) and `[%view f p]`, rewritten inside tiny-ml. Attributes are dropped: `[@@deriving show]` gives nothing, so a program writes its own `show_x`. | The same, and `[%bits "..."]` patterns of an instruction's bits, derived printers, and type classes (`[@@class]`, `[%using: t]`). `mini-ml -pp` also writes the result as OCaml: dune builds ix with OCaml through it, tiny/ included. |
| ↳ checks of a `match` | None. A missing case raises `Match_failure` when it runs. | A missing case, or one never used, is an error when compiling. | The same. |
| ↳ integers | 30 bits | 31 bits | 31 bits on arm, 63 on arm64 |
| ↳ what it writes | An image of the whole program, or a module placed straight in memory by the loader. | One object file per unit, and a compiled interface (`.tmi`), for tiny-machine. | Objects for arm and arm64, and .NET assemblies. |
| ↳ where values live | On the machine's stack. | The top of the stack is kept in registers. | Registers are allocated from an SSA form (`-ssa`, part of `-O3`). A float can stay unboxed in one. |
| ↳ inlining | Functions of at most 8 nodes, from any module, since the whole program is compiled together. The limit is small because the boot compiles everything: tiny-ml's limit made the boot 18% slower. | At most 35 nodes, within one unit. The function must have no free variable and not be recursive. | At most 24 nodes at `-O3`, also across the units of a directory through summary files (`X.inline`), or any size when marked `[@inline]`. Recursive functions are still refused. |
| ↳ what a unit knows of another | Everything: the whole program is compiled together. | Its compiled interface (`.tmi`): the types, and each function's code by its symbol (`Unit.f12_name`) with its arity. | A summary (`X.inline`) beside its object: the small functions' bodies, the constants, and the toplevel functions' code symbols and arities. A summary is read only when it is of the source as it is now. |
| ↳ calls | A known function given all its arguments is called directly, and a tail call is a jump. | Another unit's function too, by its interface. An unknown function given *n* arguments is also called at once. | A function calling itself in tail position jumps back into its body, with no prologue. |
| ↳ capabilities | A capability is a value of an abstract type, passed as any other value. | A parameter whose type is a capability is erased: it costs nothing when the program runs. | Not erased: a capability, an object such as `< Cap.open_in; .. >`, is passed in a register. |
| ↳ other optimizations | Small constants inside the instructions, and integer comparisons without a call. | Inline allocation, inline array and string accesses, jump tables for a `match`, conditions with `&&`, `\|\|` and `not` compiled as jumps, and a tuple bound by `let (a, b) =` never built. | Conditions with `&&`, `\|\|` and `not` as jumps, constant folding across units, common subexpressions, loop invariants, untagged integers inside a function, and float arithmetic in place. But not tiny-ml's last one: the tuple is built. |
| **the garbage collector** | [Heap](../micro/kernel/image/Heap.ml), 200 lines of u-ML: a copying collector of two halves | The same algorithm in C, in [ml.c](../tiny/runtime/ml/ml.c) | A young generation with a write barrier, and large blocks that are never copied ([gc.c](../languages/ml/runtime/gc.c)) |
| **the standard library** | [micro/lib](../micro/lib/), 600 lines, 8 modules | [TinyLibCore](../tiny/TinyLibCore/), 1,700 lines: `Option`, `Seq`, `Int32`, `Int64`, `Marshal`, channels, `Fpath`, `Logs` and others | [lib_core](../lib_core/), 18,600 lines with a C library: floats, `Format`, `Unix`, threads, the parsers' runtime |
| **the C compiler** | None: u-ML is the only language. | [tiny-cc](../tiny/TinyC/), 2,300 lines | [mini-cc](../languages/c/), 5,100 lines |
| ↳ the language | — | Integers, pointers, arrays, structs, function pointers, every operator, `#include`, and `#define` of a name. | Floats, `long long`, unions, bitfields, structs by value, `goto`, macros with arguments, `#if`. |
| ↳ optimizations | — | At `-O3`: variables in registers, constants inside instructions, divisions by a power of two as shifts. No inlining. | By default, the same instructions as Plan 9's `5c`. At `-O3`, values in registers from an SSA form. No inlining either. |
| **the assembler and the linker** | None: the compiler writes the machine's words, and the [loader](../micro/kernel/image/Load.ml) links a module by name as it loads it. | [tiny-as](../tiny/TinyAssembler.ml) and [tiny-lk](../tiny/TinyLinker.ml), 970 lines, and tiny-ar. The executable has a header of four words. | [mini-asm](../assembler/) and [mini-ld](../linker/), 4,300 lines: arm and arm64, to ELF, Mach-O and Plan 9's a.out, the same bytes as Plan 9's linker. |
| ↳ code that nothing calls | Loaded: a module comes whole. | Left out: tiny-lk drops each function and static block that nothing reaches. | Kept: mini-ld takes a library's member whole, as Plan 9's linker does, and each unit's table of globals names all its functions. |
| **the build system** | None: the disk's file `init` lists the modules in their order, and the boot compiles them. | [tiny-build](../tiny/TinyBuildSystem.ml), 960 lines: rules, `%` patterns, parallel jobs, and targets out of date by content. | [mini-mk](../builder/), 2,100 lines: all of mk's language, with attributes, regular-expression rules, backquotes, and recipes with several targets. By time, as mk, or by content with `-H`. |
| **building itself** | Only the compiler: micro-ml on u-IX compiles itself from the disk, and its image must be the host's byte for byte ([self.sh](../micro/tests/self.sh)). The rest of the system is compiled from its sources at every boot. micro-machine is the host's. | Everything but the machine: tiny-kernel builds its boot image from `/src` with its own tools, and it must be the host's byte for byte. It then rebuilds after small edits, to check what is compiled again (`make self`, about 6 minutes on four cores). | ix by its top mkfile, run by mini-mk on mini-9pi, on a Pi 2 under QEMU, its sources on the card. Each file must be the one Linux builds from the same sources (`make self`, 27 minutes of mk on four cores). |
| **lexer and parser generators** | None: the parsers are written by hand. | None, for the same reason. | [mini-lex and mini-yacc](../generators/), 1,100 lines |
| **the debugger** | [micro/debugger](../micro/debugger/), 520 lines, which reads the machine as the kernel does. [Trace](../micro/debugger/Trace.ml) says each call of a function, with its arguments and its result printed by their types, by breakpoints at its code and at the return address. [Watch](../micro/debugger/Watch.ml) shows a phrase's value live, an integer with its curve; [Memory](../micro/debugger/Memory.ml) the heap and each collection. The toplevel shows any module's values. Nothing stops the program. | [tiny-debug](../tiny/TinyDebugger.ml), 670 lines: breakpoints, single steps, registers, a backtrace, by machine instructions only. [tiny-trace](../tiny/TinyTracer.ml) prints system calls. | [mini-acid](../debuggers/acid/): a debugger that is a language, which one extends with functions. It knows source lines and C's types, and also works on Linux. |
| **the profiler** | [Profile](../micro/debugger/Profile.ml), 120 lines: the timer's samples, by function, while the system runs; the editor colours the hot functions in red. `micro-machine -profile` counts from outside. | [tiny-prof](../tiny/TinyProfiler.ml), 210 lines: every instruction counted, by function, the kernel's apart from the programs'. | [mini-prof](../profilers/), 480 lines: the counts inside one function, and who calls it. |

## The shell, the tools and the editors

| program | micro | tiny adds | mini adds |
|---|---|---|---|
| **the shell** | The u-ML [toplevel](../micro/kernel/image/Toplevel.ml): a command is an expression clicked in any text, and its value is printed with its type. [Shell](../micro/tools/Shell.ml), 170 lines, translates a Unix-like line to such an expression. | [tiny-shell](../tiny/TinyShell.ml), 1,000 lines: a shell language | [mini-rc](../shell/), 1,900 lines: all of rc |
| ↳ the language | Words separated by spaces, and `\|`. Anything else is a u-ML expression. | Variables that are lists, globs, quotes, `if`, `for`, `while`, functions, and a command's output as words. | `switch`, here documents, subscripts, `eval`, `.`, functions passed in the environment, and signal handlers. |
| ↳ pipes | A function applied to the previous one's result, which is computed whole first. | Processes that run at the same time, redirections, and `&`. | Any file descriptor in a pipe or a redirection. |
| **the utilities** | [Utils](../micro/tools/Utils.ml), 80 lines: `ls`, `cat`, `cp`, `rm`, `wc`, `grep`, `head`, `sort`, `get` and `ping`, as functions without options | [tiny-utils](../tiny/TinyUtilities.ml), 1,000 lines, one executable: `mv`, `du`, `tail`, `tee`, `cmp`, `xd`, `ps`, `kill`, `ln` and others, with an option or two each | [utilities](../utilities/), 8,100 lines, one program each with Plan 9's options: also `sed`, `awk`, `tr`, `uniq`, `tar`, `gzip`, `xargs` |
| ↳ `grep`'s patterns | A substring | Regular expressions, on bytes | Regular expressions, on UTF-8 characters |
| **the line editor** | None | [tiny-editor](../tiny/TinyEditorLine.ml), 800 lines, with sam's language: loops over matches, parallel changes, undo | [mini-ed](../editors/ed/), 1,100 lines. It is faithful to `ed`, so it has an older language than the tiny one. |
| **the screen editor** | [Edit](../micro/editor/Edit.ml), [Texts](../micro/ui/Texts.ml) and [TextView](../micro/ui/TextView.ml), 930 lines: every text on the screen can be edited, with the mouse and the arrows; and an IDE, [Syntax](../micro/editor/Syntax.ml) and [Ide](../micro/editor/Ide.ml), 500 lines, over the compiler in the same memory | [tiny-emacs](../tiny/TinyEditorScreen.ml), 850 lines: Emacs's keys on one file | [mini-emacs](../editors/emacs/), 2,800 lines, in a terminal or a window |
| ↳ commands | `Edit.view`, `Edit.save`, `Edit.style`, clicked in a text. The right button on a name: its type, its value now, its definition (in a new pane for another module's), the lines that use it, or a trace of its calls. The first error is underlined, and said in the pane's toolbar. | Kill and yank, undo, incremental search, `M-x`, keyboard macros. | Several buffers and windows, the region, query-replace, a directory browser, and keys that can be changed. |
| ↳ syntax colours | OCaml, and the names by what the compiler says they are: parameters, locals, types, another module's globals. | C | Assembly, Scheme, Smalltalk, Pascal and Prolog |
| **version control** | [Vcs](../micro/tools/Vcs.ml), 110 lines: numbered snapshots of the disk. An unchanged file is stored once. | [tiny-vcs](../tiny/TinyVCS.ml), 1,000 lines: objects named by their hash, branches, merges, diffs by line, remote directories, and undo of any command. | [mini-git](../version_control/), 4,400 lines: git's own repositories, packs, and the network protocol (clone, pull and push). |
| **the database** | None | [tiny-db](../tiny/TinyDatabase.ml), 840 lines: tables, indexes and joins, queried by a pipeline of the relational algebra. | [mini-chidb](../database/), 2,600 lines: SQL, compiled to a register machine, an optimizer, and SQLite's file format. |

## The graphics, the windows and the applications

| program | micro | tiny adds | mini adds |
|---|---|---|---|
| **the graphics** | [micro/graphics](../micro/graphics/), 290 lines | [KGraphics](../tiny/TinyKernel/devices/KGraphics.ml), in the kernel, and [TinyLibDraw](../tiny/TinyLibDraw.ml) | [lib_graphics](../lib_graphics/), 10,200 lines, and the kernel's side |
| ↳ fonts | One font: Plan 9's, 8 by 16 pixels, 1 bit a pixel, the 128 characters of ASCII. | Four faces of the same 128 characters: regular and bold, at 8 by 16 and at 16 by 32. A font with smooth edges (2 bits a pixel) can be chosen when the image is built. | Latin-1's 256 characters in the windows; a font of pen strokes (Hershey's) at any size, with letters beyond Latin-1; and TrueType, CFF and Type 1 outlines, for the fonts inside PDF files. |
| ↳ text styles | Made with colours: a heading is blue, bold is drawn twice a pixel apart, emphasis is red. | Real bold and large letters, and an italic made by slanting them. | Any size and angle. |
| ↳ colours | One byte a pixel: red, green and blue in 3, 3 and 2 bits. | Still one byte, an index in Plan 9's table of 256 colours. | Any depth up to 32 bits, with transparency. |
| ↳ drawing | Rectangles, text, lines a pixel wide and filled polygons, as spans clipped then painted on a bitmap. | One operation, `draw`, from an image through a mask, with many images; and ellipses. Programs send messages to the kernel. | Thick lines and arcs, smooth edges, curves, rotations and scaling, and an SVG and a PDF renderer. |
| ↳ picture files | None | Pictures in web pages only. | PNG, JPEG, GIF, XPM and SVG; films in MPEG-1, AVI and FLI. |
| **the window system** | [Panes](../micro/ui/Panes.ml) and [Desktop](../micro/system/Desktop.ml), 1,000 lines: two columns cut into panes that never overlap, as Oberon's viewers | [tiny-windows](../tiny/TinyWindows.ml), 790 lines: a separate program, with windows that overlap, move and resize; and [tiny-desktop](../tiny/TinyDesktop.ml), 350 lines, over it | [mini-rio](../windows/rio/), and a desktop, 2,800 lines |
| ↳ what a window is | Data inside the one program. | A copy of the machine: a program cannot tell a window from the whole screen, so tiny-windows runs inside its own window. | The same, through files: each window has its own `/dev/cons` and `/dev/mouse`, served over 9P, so a program opens the files it would open on the bare machine. |
| ↳ text in a window | A text that can be edited anywhere, and any part of it run as a command. | Lines that scroll. What leaves the top is lost. | 1,000 lines kept, a scroll bar, selection, cut and paste. |
| ↳ around the windows | A toolbar in each pane, and the Launcher, a text of phrases to click. A dark look for the whole desktop. | A menu and borders to drag. The desktop adds a panel with a button for each window, a Start menu, and Exposé, all the windows at once, shrunk and live. | Hiding a window, icons on the desk, a wallpaper and settings. |
| **the GUI toolkit** | None, only what an application must be ([UI](../micro/ui/UI.ml), 50 lines): an element, drawn in its rectangle and told of the clicks, the keys and a clock's ticks. | [tiny-gui](../tiny/TinyLibGUI.ml), 820 lines: labels, fields, buttons, rows, columns and menus, computed from a model | [lib_gui](../lib_gui/), 2,800 lines: checkboxes, sliders, lists, text areas, context menus, themes, and four ways to structure a program |
| **documents** | [Markdown](../micro/ui/Markdown.ml), 150 lines: any text can have styles and hold live elements (a calculator, a game), stored as Markdown; and [micro/office](../micro/office/), 850 lines, whose [Word](../micro/office/Word.ml) puts a pane of style commands beside a document | [tiny-office](../tiny/TinyOffice/), 2,500 lines: pages of boxes | [mini-office](../office/), 5,000 lines |
| ↳ what a page holds | Text, and elements inside a line. A page's lines of code can be a notebook's cells, each answer written under its cell ([Notebook](../micro/demos/Notebook.ml), a demo, not counted). | Text boxes, sheets, drawings, paints and bar charts, placed anywhere; undo. | Text that flows around objects, pictures from files, and export to PDF. |
| ↳ the spreadsheet | [Sheet](../micro/office/Sheet.ml), 310 lines: integers, the four operations and `sum`, on 6 columns and 12 rows; and [Chart](../micro/office/Chart.ml), its cells as bars. | 26 columns and 99 rows, and ranges of cells to copy, empty and paste. | Floats, and `AVERAGE`, `COUNT`, `MIN` and `MAX` too. |
| ↳ slides | [Slides](../micro/office/Slides.ml), 60 lines: any document, shown a heading at a time. | None | Parts placed on each slide, and a show that fills the screen. |
| ↳ painting | [Paint](../micro/office/Paint.ml), 330 lines: a brush, lines, boxes, arrows, polygons, text and undo. The picture is not saved. | A pencil and a thick brush on fat pixels, in a page of the office, kept as letters in its file. | MacPaint's way: a picture of black and white dots, with a pencil, a brush, an eraser, patterns, and an area filled. |
| **the typesetter** | None: a page is read on the screen. | [tiny-troff](../tiny/TinyTroff.ml), 640 lines: the office's documents and Markdown, to text, HTML or PDF | [mini-troff](../typesetting/), 6,000 lines: troff's manual pages and papers, tables, figures, and simple LaTeX, to text, PDF or Markdown, but not HTML |
| **the web browser** | [Web](../micro/browser/Web.ml), [Html](../micro/browser/Html.ml) and [Http](../micro/browser/Http.ml), 480 lines | [tiny-browser](../tiny/TinyBrowser/), 2,300 lines | [mini-netscape](../browsers/), 20,000 lines, with mini-lynx and mini-node |
| ↳ how a page is read | Turned into Markdown, then shown as any document. | Read once as it arrives, straight into lines, with no tree. | A document tree, style sheets, and a layout engine (floats, flex, grid, tables). |
| ↳ what is shown | Headings, bold, emphasis, code. A table's row is one line. | Tables in columns, and pictures. | Colours, fonts, forms, and SVG. |
| ↳ scripts | None | None | JavaScript, with timers, events and `fetch` |
| ↳ navigation | Links by a click on their number, and back. | An address field, menus, a search, and the pages seen before. | Cookies, a profile, and zoom for each site. |
| ↳ https | Done by the host. | Done by the host. | Its own TLS 1.3. |
| **the calculator** | [Calc](../micro/apps/Calc.ml), 100 lines, on integers | [tiny-calculator](../tiny/TinyAppCalculator.ml), 120 lines: an overflow is an error | `hoc`, `dc` and `bc`, on the command line, with floats and numbers of any size |
| **the games** | [Snake](../micro/games/Snake.ml), [Breakout](../micro/games/Breakout.ml), [Platformer](../micro/games/Platformer.ml), a world that scrolls, [Wolfenstein](../micro/games/Wolfenstein.ml), a maze seen from inside, and [Cave](../micro/games/Cave.ml), a text adventure: 1,800 lines, with sounds | [Tetris](../tiny/TinyGames/TinyGameTetris.ml), 330 lines, with sounds and music, and a Solar System | [games](../games/), 22,500 lines: Tetris and arcade games, Doom, Quake and Virtua Racing |
| ↳ what they are written on | Nothing: the pane's rectangle and a clock. | [tiny-playground](../tiny/TinyLibPlayground.ml), 530 lines: a model, a view as shapes, an update. | [lib_playground](../lib_playground/), 12,500 lines: transforms, sprites, physics, path finding, and play over the network. |

## Only in m-IX

Some programs have no smaller version. They are mostly beyond what a
system needs to run and to build itself:

- other languages: [Scheme, Smalltalk, Prolog, Datalog, Forth, Pascal,
  Tiger, and .NET's](../languages/);
- other kernels: [mini-xv6, Oberon, Singularity and
  Squeak](../kernels/);
- [mini-analyze](../analyzers/), which checks ix's own code in Datalog.
  t-IX and u-IX use it too, each with its own rules;
- applications: [mail and calendar, files, maps, a music studio, and a
  viewer of PDF files](../apps/).

## Where the smaller system has more

Each size was redesigned, not only cut down, so a smaller system is
sometimes ahead of a larger one:

- **u-IX speaks TCP and t-IX does not.** t-IX only talks to its own
  server, so Plan 9's simpler IL is enough for it. u-IX connects to
  today's web servers itself.
- **u-IX has threads inside a program, and t-IX does not.** t-IX does
  without them: it has processes, and one loop over `ready` in each
  program. u-IX has neither, so it needs threads
  ([above](#doing-several-things-at-once)).
- **u-IX shows slides and t-IX does not.** Its slides are only a way to
  show a document it already has, a heading at a time.
- **u-IX's editor is an IDE.** The compiler and the toplevel are in the
  editor's memory, so a name's type, its value now and its definition
  are a right click away, and its colour says what it is. tiny-emacs and
  mini-emacs colour words by their spelling only.
- **u-IX traces a function's calls by their types.** Its trace prints
  each call's arguments and result as the toplevel prints values.
  tiny-debug knows only the machine's instructions, and t-IX's
  tiny-trace the system calls.
- **In u-IX, every text is live.** A phrase in a file, in the help or in
  the log can be run where it is, and its result keeps its type. In the
  two others, a command's output is only characters.
- **t-IX's disk survives a crash.** Nothing is written over, and each
  boot's files are kept. mini-9pi's disk follows xv6's layout without
  its log.
- **t-IX undoes any version control command.** Its repository is a log
  of operations, where mini-git keeps git's design.
- **t-IX's line editor has the better language.** It follows `sam`, which
  came after `ed`, while mini-ed has to stay `ed`.
- **t-IX builds by content.** An edited recipe remakes its target, and a
  recipe that makes the same file again stops the rebuild there. mini-mk
  compares times by default, as mk does.
- **tiny-ml compiles some code better than mini-ml.** A capability
  parameter costs nothing in t-IX and a register in m-IX, and
  `let (q, r) = if ... then (x, y) else (y, x)` builds no tuple in
  t-IX.
- **tiny-lk leaves out the code that nothing calls.** mini-ld keeps
  Plan 9's linker's rule, a library's member whole.
- **tiny-troff writes HTML**, which mini-troff does not.

The reason is mostly the same: a mini program keeps its original's
decisions, and a tiny or a micro one is free to make them again.
mini-ml's gaps are different: mini-ml has no original to follow there,
and they are only work not done yet.

## To read more

- [tiny/README.md](../tiny/README.md#what-each-keeps-changes-and-drops)
  says what each tiny program keeps of its mini twin, changes and drops.
- [micro/docs/layers.md](../micro/docs/layers.md) gives the price of each
  layer that u-IX removes from t-IX.
- In the code, the header comment of a tiny program's `.mli`, or of a
  micro module, has a `dropped:` paragraph that compares it with the
  next size up.
- [projects.md](projects.md) shows which toolchain builds what, and what
  each program stands on.
