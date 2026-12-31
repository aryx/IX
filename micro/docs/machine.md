# The machine of u-IX

`micro-machine` emulates the machine u-IX runs on: a stack machine
with loads, stores and jumps, as Lilith's or a Forth chip's, and its
devices. It knows words and a stack, not u-ML (`language.md`): ints,
blocks, closures, exceptions and allocation are micro-ml's code, of
these instructions (`plans/done/plan_classic_machine.md`, which took
ML out of it). Its back end needs no register allocation, and its code reads
like the expression it came from.

## State

- **memory**: bytes, 4 MiB by default (`-m n`: n MiB), read and written
  as bytes or as words of 32 bits (little-endian);
- **pc**: the address of the instruction to run;
- **sp**: the stack's top; the stack grows down from the memory's end;
- **fp**: the current function's frame (below);
- **limit**, fixed: the stack's bottom, three fourths of the memory up; the
  heap is below it;
- **floor**: the lowest address a push may write, limit at first, and
  a thread's own under u-IX;
- **timer**, **vector** and **refuge**: the traps' (below), 0 at first.

## An image

A program is an image: words loaded at address 0.

| word | holds |
|---|---|
| 0 | the image's size in bytes |
| 1 | the address where pc starts |
| 2 | the collector (below), a closure set by the image's code |
| 3, 4 | where the globals' slots start and end: the collector's roots |
| 5, 6 | micro-ml's exception handlers (below): sp at the innermost, 0 if none; the exception raised (and `Mem.switch`'s scratch, a thread's stack changed, when no exception is on its way) |
| 7, 8 | hp and hl (below): the image's end, and 0 until the image's code sets it |
| 9 | the address of allocate (below) |
| 10... | code and data, in the order the compiler wrote them |

Only micro-ml's code reads the words 2 to 9: the machine reads the
words 0 and 1.

An instruction is a word: its opcode in the low 8 bits, its operand,
signed, in the 23 above (0 when it has none), as a real processor's
instruction carries its immediate. An operand that does not fit, and a
label (an address of the code, high in memory once u-IX loads a
module), comes as two words: an EXT whose operand is the top 8 bits of
the operand's 31, then the instruction with the low 23, as the
Transputer's PFIX or MIPS's LUI prefix a constant; the two run as one
instruction. A jump needs no EXT: its operand is the distance from the
instruction to its label, in words, as in arm's and RISC5's branches,
which reaches 16 MB both ways. The opcodes are `micro/machine/Opcode.ml`'s, a module of
u-ML that micro-ml and micro-machine share.

`micro-machine x.s` reads an image written as text instead: a line is
a label (`name:`), an instruction (`CONST 7`, `JUMP loop`) or a word
(`.word 12`, `.word name`); the labels `main`, `globals`,
`globals_end` and `allocate` give the header's words, hp is the
image's end, and the others are 0. micro-ml prints that text with
`-S`. This is for the machine's tests (`micro/tests/machine/`), not a
tool of u-IX, which has no assembler and no linker.

## Allocation and the collector

The machine knows no allocation. micro-ml's code makes a block by
calling allocate, code of the image's own (`Prims.allocate`), with
the block's bytes, its header's included: allocate moves hp past them,
and the code stores the header and the fields, the values pushed
before, under the new hp. When this passes hl, allocate
first calls the collector, a closure of u-ML of the bytes:
`Heap.refill` (`micro/kernel/image/`) once the kernel set it, which
collects, moves hp and hl to the free range, and stops the machine if
the block still does not fit; until then `Stdlib.out_of_memory_`. The
values the block will hold are on the stack, so the collector sees
them. The image's code sets hl to limit at its start (device 1). The
collector must not raise, nor allocate: `Heap.refill` stops the
machine when called again before it returns.

## Values

As u-ML's (`language.md`): an int n is the word 2n+1; any other word
is a block's address, its header the word before:

    size (20 bits) | color (2 bits) | tag (8 bits)

A word is 31 bits, sign-extended to 32 in memory (bit 31 a copy of
bit 30), so that it is an int of every host, tiny-ml's included. The
machine's arithmetic and comparisons take and give words, not ints,
its results kept to 31 bits, and a comparison gives the word 1 or 0:
micro-ml tags and untags around them (an int's a + b is A + (B - 1),
`Prims.untag`), as a compiler for a real machine does. An index
is a word too, and a byte: micro-ml adds a string's length word (s.[i]
is LOADB 4). The machine knows no header either: a block's tag is
its LOAD -4 and 255, its size that word's LSR 10, and an int is a
word whose AND 1 is 1. Mem's functions are the same loads and stores
on addresses (Mem.peek a is LOAD 0 of a, Mem.poke_byte a b STOREB 0
of 0, a and b), Mem.obj and Mem.addr only an untag and a tag.

## A frame

A call is x86's. micro-ml's code pushes the arguments, the last
first, and the closure, then calls the function's code: CALL pushes
the return address and jumps. The callee's first instruction, ENTER,
pushes the caller's fp and makes fp the new top. The machine knows
nothing of the words under the return address: to micro-ml's code, the
argument i is LOCAL -4-i, the closure LOCAL -3, a free variable a LOAD
from its closure. The result, on top at the end, is stored in the
deepest argument's slot; LEAVE drops the frame and pops the caller's
fp, and RET n pops the return address and the n words above it
(`Emit.return`). x86 returns its result in a register; this machine
has none.

    fp + 16   argument 1 (LOCAL -5) ...
    fp + 12   argument 0 (LOCAL -4)
    fp + 8    the closure (LOCAL -3): its field 0 a code's address,
              then the free variables
    fp + 4    the return address
    fp + 0    the caller's fp
    fp - 4    local 0
    fp - 8    local 1 ...  (pushed and popped as the code goes)

A function of n parameters, `fun a b -> e` or `let f a b = e`, has
code that takes its n arguments at once. When the compiler knows the
function called, a toplevel one or a local one it named, and the call
gives it all its arguments, the call is that code's address: `CALL f`.
Otherwise `f a b` is `(f a) b`, a call an argument, each to the
closure's field 0 (`DUP; LOAD 0; CALL`), and each but the last returns
a closure; a function of n > 1 parameters has there a code that takes
one argument and collects the others (`Expr.one_by_one`). A tail
call takes the caller's place: the callee's words are stored over the
caller's, LEAVE, then a jump to its code, with the return address on
top (`Expr.replace_frame`); the callee's ENTER makes its frame
there.

## The instructions

The stack's top is s0, the word under it s1. "Pops a, b" means b was
on top. Where the table gives an instruction of two words the operand
b, b is popped only when the operand is 0; else it is the operand, as
RISC5's immediate: `ADD 2` is `CONST 2; ADD`.

| opcode | operand | does |
|---|---|---|
| CONST | w | pushes the word w |
| LOCAL | k | pushes the word at fp - 4(k + 1): local k, or for k < 0 the frame's words above fp |
| SETLOCAL | k | pops into that word |
| GLOBAL | a | pushes the word at the address a |
| SETGLOBAL | a | pops into the word at a |
| POP | n | drops n words |
| DUP | | pushes s0 again |
| LOAD | k | pops an address a, pushes the word at a + k (k in bytes: a block's field i is LOAD 4i) |
| STORE | k | pops a and a word, stores the word at a + k |
| LOADX | k | pops an address b and a word i, pushes the word at b + 4i + k (unchecked), as x86's scaled index |
| STOREX | k | pops b, i and a word, stores the word there |
| LOADB | k | pops an address b and a word i, pushes the byte at b + i + k, as a word (unchecked) |
| STOREB | k | pops b, i and a word, stores its low byte at b + i + k |
| ADD SUB MUL DIV MOD | b | pops words a, b, pushes a op b (DIV and MOD truncate, as OCaml's) |
| NEG | | pops a, pushes -a |
| AND OR XOR | b | bitwise, on words |
| LSL LSR ASR | b | pops a and b, shifts a by b (LSR's a its 31 bits) |
| EQ NE | b | pops two words, pushes 1 if they are the same word (NE: not), else 0 |
| LT LE GT GE | b | pops two words, pushes 1 if the comparison holds, else 0 |
| JUMP | d | pc := the instruction's address + 4d |
| JUMPZ | d | pops a word; if it is 0, the same jump |
| JUMPNZ | d | pops a word; if it is not 0, the same jump |
| JUMPI | | pops an address a; pc := a |
| CALL | a | pushes pc, pc := a |
| ENTER | | pushes fp, fp := sp |
| LEAVE | | sp := fp, pops fp |
| RET | n | pops pc, drops n words |
| SP FP | | pushes sp, fp |
| SETSP SETFP | | pops a word into sp, fp |
| EXT | h | the next instruction's operand is h's 8 bits above its own 23 |

The machine knows no exceptions: micro-ml's code makes them of these
instructions (`Emit.push_trap`, `Emit.raise_code`). A handler is
three words on the stack, its code's address, fp, and the handler
under it; the header's word 5 holds sp at the innermost. A raise
stores the exception in word 6, sets sp from word 5, pops the handler
under it into word 5 and fp, then JUMPI to its code, which pushes the
exception. An image's code runs under a handler of last resort,
`Stdlib.uncaught_`: it prints `uncaught exception X`, X the name in
the exception's identity, and exits with status 2.

## The traps

In three cases the machine leaves its instructions by itself and calls
the kernel, as a real processor does. The kernel gives the address of
its handler's code, the vector (device 1), and a trap is then a call
that no instruction made: the machine pushes the trap's cause, a 0
where a closure would be, and pc, then jumps to the handler. The
causes are 1 the timer, 2 a bad address, 3 the stack past its floor, 4
a division by zero, 5 any other (a bad opcode, a device that does
not exist), and 6 a breakpoint.

The **timer** (device 6) is a number of instructions, one less after
each. At 0 the trap comes between two instructions, and the handler may
return: LEAVE and RET 2 drop its frame and the trap's three words
(`Mem.resume`), and the code goes on as if nothing had happened. The
timer is then off until it is set again. With no vector, no trap comes. It counts instructions and
not milliseconds so that a program runs the same way each time, and a
JIT must stop where the interpreter does: it runs its blocks while the
timer is far, and leaves the last instructions to the interpreter.

A **breakpoint** is an address that the kernel gives (device 1, below):
when the next instruction is at one, the trap comes before it, as the
timer's does, and the handler may return. It returns to the
instruction at the breakpoint, so it first says to pass it once, or the
trap would come again. While there is a breakpoint, a JIT runs nothing
(`Machine.most`), so that the interpreter sees each instruction. The
debugger's trace uses them (`Trace`): at a function's entry, and at the
return address of a call.

A **fault** is an instruction that cannot be done. The handler does not
return to it. The stack may be full, or sp wrong, so the machine first
takes sp from the word at the address refuge, as x86 takes one from its
TSS: u-IX gives the header's word 5, sp at the innermost exception
handler. With no vector, or a 0 in that word, the machine says the
fault and stops with status 3.

`Trap` (`micro/kernel/`) is u-IX's handler. It raises an exception in
the code interrupted: `Trap.Interrupted`, `Trap.Too_long`,
`Trap.Bad_address`, `Stack_overflow`, `Division_by_zero`. The timer is on only while a
phrase, an application's function or a thread runs, 200 million
instructions for each (`Trap.slice`), and the exception ends it as any
other would: the Launcher's `Utils.forever ()` is answered by
`exception Trap.Too_long` in the Log, where it held the whole of u-IX
before.

**^C** stops a command sooner. The timer is set for a tick, a million
instructions, and not for the whole limit: at each tick the handler asks
the input whether ^C was typed (device 4), and raises `Interrupted`, or
sets the timer for the next tick and returns. So `Trap.slice := 0`, no
limit, is safe where a person can type. ^C has no trap of its own, as a
keyboard has on a real machine: the interpreter, the JITs and the tests
have the timer alone to get right, and a real one is answered at a tick
too when its kernel asks the keyboard (polling). A command that waits,
for the network, asks at each wait (`Thread.wait`). With no command
running, ^C is a key that the Desktop drops.

Around the collector, a file's write and the compiler, a critical
section puts the timer's trap off, and ^C waits with it. What this does not do:

- one thread is not interrupted to run another: they still give the
  machine to each other (`Thread.yield`);
- code that catches every exception in an endless loop catches this one
  too, and goes on;
- the Desktop's own code is not limited, nor the modules' first run at
  the boot.

## The devices

A device takes a message: four words in memory, from its address up b,
a, an operation and a device's number, a and b being the operation's
arguments. A program stores the message's address at the address -4,
the mailbox, by a STORE or a SETGLOBAL; when the store is done, the
device has done the operation, and its answer is in the message, in
the place of the device's number. -4 is the last word of the address
space, past the end of any memory, where RISC5 has its devices too;
and a Raspberry Pi's processor speaks to its GPU by such a mailbox.
micro-ml's code makes the message on the stack (`Emit.device`): it
pushes the four words, the device first, then runs `SP; SETGLOBAL -4;
POP 3`, which leaves the answer on top.

Device 0 is the console: operation 0 exits with the status a,
1 writes the byte a to the output, 2 reads a byte from the input (-1
at its end).

Device 1 is the memory (`Mem`): operation 2 gives limit, 3 the
memory's size; 6 gives the kernel's entry, a word the machine keeps
for the kernel, and 7 sets it to a (`Command`); 8 gives the loader's
table of names, another such word, and 9 sets it (`Load`: the
functions of the modules loaded, by address, which micro-machine
`-profile` reads); 10 gives the pc that the last trap left, where the
profiler's sample was (`Profile`), and 14 its sp; 11 adds a
breakpoint at a, 12 removes the one at a, and 13 says to pass the one
at a once, and 15 gives the address of the instruction run before the
last breakpoint's trap (`Trace`). 4 sets the floor to a, or to limit if a is lower,
and gives the one before; 5 sets the vector to a and refuge to b.
0 and 1 are none. Both words are in a state
that `-save` writes.

Device 2 is the disk (micro-machine's `-d`), of sectors of 1024
bytes: operation 0 reads the sector a to the memory at b, 1 writes
the memory at b to the sector a, 2 gives the number of sectors. b is
an address the kernel takes from a string (`Disk`, `Mem.addr`): it
holds since a device's call does not allocate.

Device 3 is the screen, of a size the host chooses (1024 by 768, 640
by 480 with `-size`), pixels of a byte (red, green and
blue in 3, 3 and 2 bits): operation 0 gives its width, 1 its height,
2 shows the pixels at a (`Screen.show`, a bytes' address, as the
disk's). Device 4 is the keys and the mouse: operation 0 waits for
the next event, a milliseconds at most (0: as long as it takes), and
gives its kind: 1 a key typed, 3 a key let go, 2 the mouse, 0 none in
the time, -1 the input's end; then 1 gives the key's byte, 2, 3 and 4 the mouse's x,
y and buttons. Operation 5 does not wait: it gives 1 if ^C was typed,
and takes it from the input, else 0 (`Trap`). On the host (`Display`), the screen is a window, t-IX's
`tiny-machine-window` run on two pipes (`-window`), or the events come
from a file and the last screen is written to a PPM (`-events`,
`-screen`), for the tests. A key held is typed again and again. Under
t-IX no key is said to be let go, since tiny-kernel's keyboard gives
only the bytes typed.

Device 5 is the network: IP's packets themselves, with no Ethernet
under them. Operation 0 sends the b bytes at a, and 1 waits b
milliseconds at most for the next packet, copies it to a (2048 bytes
at most) and gives its length, or 0 when none came in the time
(`Net`). The other end of the wire is the host's (`peer/Peer.ml`): it
answers u-IX's TCP and relays each connection to one of the host's
(`-net-out`), or answers it from a directory of pages kept
(`-net dir`). Without either, it answers ping and the name service
alone.

Device 6 is the clock: the host's date and time, in UTC. Operation 0
reads the clock and gives the days since 2000-01-01, and 1 gives the
seconds into that day, of the same read (`Clock`). Operation 2 gives
the milliseconds of the clock that counts the speaker's samples
(device 7, below), in 29 bits, for what must come at a regular pace
(`Clock.millis`, `Desktop`'s ticks). Operation 3 sets the timer to a
instructions, 0 for off, and gives how many were left. A count of seconds
would not fit in a word of 31 bits (an int of 30) past 2017. Under
`-events` the clock stays at 2000-01-01 00:00:00, so that a test's
screens do not change from one run to the next.

Device 7 is the speaker: samples of a signed byte, 8,000 a second.
Operation 0 gives it the b samples at a, to play after those it has (b
may be 0), and gives how many it has not played yet, these included
(`Speaker`). The host counts them on a clock of its own: the wall's
with `-window`, whose program plays them (tiny-machine-window's
message `A n`); tiny-kernel's under t-IX, the samples written to a
voice of its `/dev/audio`; and under `-events` the time the machine
waited, so that a test hears the same samples at each run, kept in a
WAV file by `-audio`. The web page plays them with Web Audio, each
block after the one before, once a key or a click let the page make a
sound (a browser plays none before).

Devices 8, 9 and 10 are the copier, which a real machine calls a DMA
controller: device 8 copies bytes from a to b, as if through a third
place when the two overlap, and device 9 fills bytes at b with a's low
byte. The operation is the number of bytes. Device 10 fills a box, as
the Amiga's blitter did in 1985, and before it BitBlt, the primitive of
Smalltalk's virtual machine: n bytes in each of some rows, the first at
b, each `stride` bytes after the one before, at least n. Its operation
is `rows * 4096 + n`, and its a is `stride * 256` and the byte
(`Bytes.fill_rows`). One message for a box and not one for each row: to
ask is what costs, above all for a JIT, which leaves its code for each
message. The machine has no instruction for these, nor to compare bytes:
as on a RISC machine, they are loops of loads and stores, in `Stdlib`.
The copier is for many bytes at once (`Stdlib.many_`), a row of pixels
or a module's code, where a loop would take some twenty instructions for
each. A loop of LOAD and STORE cannot copy any four bytes at a time,
since a LOAD gives 31 bits of its word.

## How far from a real processor

The machine has 44 instructions, and each does the work of one
instruction of a real processor, or of two or three in a few rows.
Theirs work mostly on registers, where these work on the stack:

| here | x86 | RISC-V, or arm |
|---|---|---|
| CONST w | `push imm` | `addi rd, x0, imm` (`li`) |
| LOCAL k | `push [ebp+k]` | `lw rd, k(fp)` |
| SETLOCAL k | `pop [ebp+k]` | `sw rs, k(fp)` |
| GLOBAL a | `push [a]` | `lui`, then `lw` |
| SETGLOBAL a | `pop [a]` | `lui`, then `sw` |
| POP n | `add esp, 4n` | `addi sp, sp, 4n` |
| DUP | `push [esp]` | `addi rd, rs, 0` (`mv`) |
| SP, FP | `push esp`, `push ebp` | `mv rd, sp`, `mv rd, fp` |
| SETSP, SETFP | `pop esp`, `pop ebp` | `mv sp, rs`, `mv fp, rs` |
| LOAD k | `mov eax, [ebx+k]` | `lw rd, k(rs)` |
| STORE k | `mov [ebx+k], eax` | `sw rs, k(rd)` |
| LOADX k, STOREX k | `mov eax, [ebx+4*ecx+k]`, and to it | arm: `ldr`, `str r, [b, i, lsl #2]`, without the k |
| LOADB k, STOREB k | `movzx eax, byte [ebx+ecx+k]`, `mov [ebx+ecx+k], al` | arm: `ldrb`, `strb r, [b, i]`, without the k |
| ADD, SUB, MUL | `add`, `sub`, `imul` | the same names, and `addi` |
| DIV, MOD | `idiv`, which gives both | `div`, `rem` |
| NEG | `neg` | `sub rd, x0, rs` (`neg`) |
| AND, OR, XOR | the same names | the same names, and `andi`... |
| LSL, LSR, ASR | `shl`, `shr`, `sar` | `sll`, `srl`, `sra`, and `slli`... |
| LT, LE, GT, GE | `cmp`, then `setl`... | `slt`, its operands swapped or an `xori` after it |
| EQ, NE | `cmp`, then `sete`, `setne` | `sub`, then `seqz`, `snez` |
| JUMP d | `jmp rel` | `jal x0, d` (`j`) |
| JUMPZ d, JUMPNZ d | `test`, then `jz`, `jnz` | `beq`, `bne` with x0 (`beqz`, `bnez`) |
| JUMPI | `jmp eax` | `jalr x0, rs` (`jr`) |
| CALL a | `call`, and `call eax` when a is popped | `jal ra`, `jalr ra`: the return address in a register |
| ENTER | `enter 0, 0` | a store and moves |
| LEAVE | `leave` | a move and a load |
| RET n | `ret n`, its n in bytes | `jalr x0, ra` (`ret`), and an `addi` of sp |
| EXT h | none, its operands are of 32 bits | `lui` |

CALL, ENTER, LEAVE and RET are x86's; the loads, the stores, the
branches and the immediates are nearer to a RISC processor's. Two
things have no opcode here. A device is reached by a store, as on
RISC. The return from a trap is LEAVE and RET 2, where x86 has `iret`
and RISC-V `mret`: those also give back the privilege the trap took,
and this machine has no privilege. And CALL's operand is an address
where a jump's is a distance; x86, arm and RISC-V take a distance for
both.

What still sets the machine apart from a RISC one, with the share of the
instructions that u-IX's boot and a session run (748 million,
2026-12-26):

| here | share | in real processors |
|---|---|---|
| the operands on the stack, so LOCAL, SETLOCAL, DUP and POP to bring them there | 36% | RISC: registers. The Transputer and Burroughs' machines computed on a stack |
| ENTER, LEAVE and RET n, a frame made and dropped | 6.8% | x86 has the three; RISC does it by moves and loads |
| CALL pushes the return address | 2.1% | x86 does; RISC puts it in a register |
| LOADX and STOREX, an index scaled by 4 | 1.0% | x86 and arm have them, base RISC-V has not |
| the operand 0 means "pop it" | | no processor: two forms of an instruction have two encodings |
| words of 31 bits in 32 | all | 32 or 64 bits; the ints of tiny-ml and of the web page need these 31 |

What it has as they do: an instruction in a word, with an immediate and
a prefix for a long one; branches relative to pc; loads and stores as
the only instructions on memory's data; devices behind an address; a
copier beside the processor for many bytes; a timer's interrupt, and
faults given to the kernel. It has no user mode and no page table: u-IX
protects by its language's types (`layers.md`).

The operands on the stack are the one large difference left. Registers
would need a register allocator in micro-ml, which is why they were not
taken (`plans/done/plan_classic_machine.md`, step 8).

## Notes: the older design, an ML machine

Until 2026-12-12 micro-machine was an abstract machine for ML, a cousin
of Leroy's ZINC machine, whose instructions OCaml's bytecode still
has. It had 60 instructions, which knew ints and their tag bit, blocks
and their headers, closures and exception handlers. ZINC's `ENVACC`,
`MAKEBLOCK`, `PUSHTRAP` and `APPLY` were here `ENV`, `ALLOC`,
`PUSHTRAP` and `CALL`. What became of each group:

| then | now |
|---|---|
| ARG, CLO, ENV | LOCAL with a negative operand, then LOAD |
| FIELD, SETFIELD, GETIDX, SETIDX, GETBYTE, SETBYTE | LOAD, STORE, LOADX, STOREX, LOADB, STOREB, on addresses |
| ALLOC, MAKE, MAKESTR | a call of allocate, code in the image, then stores |
| TAG, SIZE, ISINT | a load of the header, a shift or an AND |
| ADD, LT... on tagged ints | on words; micro-ml tags and untags |
| TAILCALL | stores over the caller's words, then a jump |
| PUSHTRAP, POPTRAP, RAISE | the header's word 5, SETSP, SETFP and JUMPI |
| PEEK, POKE, PEEKB, POKEB, OBJ, ADDR | the same loads and stores, a tag or an untag |
| BLIT, FILL | loops, and the copier |
| IO, HALT | a store at the mailbox's address |

An ML machine makes a simpler compiler and a shorter program, since an
allocation or a raise is one instruction. The price is a machine that
hides what these cost, and which no other language could use. The
comparison with ZINC, Lilith and RISC5 is in `notes/notes_machine.md`.
The instructions as they were (jumps absolute, each with its operand in
a word of its own):

| opcode | operand | does |
|---|---|---|
| HALT | | stops; s0 (an int) is the exit status |
| CONST | w | pushes the word w |
| LOCAL | k | pushes local k |
| SETLOCAL | k | pops into local k |
| ARG | | pushes the argument |
| CLO | | pushes the closure |
| ENV | k | pushes the closure's field k (1 is the first free variable) |
| GLOBAL | a | pushes the word at the address a |
| SETGLOBAL | a | pops into the word at a |
| POP | n | drops n words |
| DUP | | pushes s0 again |
| FIELD | k | pops a block, pushes its field k |
| SETFIELD | k | pops a block and a value, stores the value in field k |
| GETIDX | | pops a block and an int i, pushes field i (unchecked) |
| SETIDX | | pops a block, i, a value, stores it in field i |
| GETBYTE | | pops a string and i, pushes its byte i as an int (unchecked) |
| SETBYTE | | pops a string, i and an int, stores its low byte |
| FILL | | pops a string, i, n and an int: its n bytes from i become the int's low byte (unchecked; `Bytes.fill`) |
| ALLOC | n * 256 + tag | pops n values (the first deepest), pushes a new block of them |
| MAKE | tag | pops a size n and a value, pushes a block of n fields, each the value |
| MAKESTR | | pops a length n, pushes a string of n bytes 0 |
| TAG | | pops a block, pushes its tag |
| SIZE | | pops a block, pushes its size in words |
| ISINT | | pops a value, pushes whether it is an int |
| ADD SUB MUL DIV MOD | | pops a, b, pushes a op b (DIV and MOD truncate, as OCaml's) |
| NEG | | pops a, pushes -a |
| AND OR XOR | | bitwise, on ints |
| LSL LSR ASR | | shifts, on ints |
| EQ NE | | pops two words, pushes whether they are the same word |
| LT LE GT GE | | pops two ints, compares them |
| JUMP | a | pc := a |
| JUMPF | a | pops a value; pc := a if it is false (the int 0) |
| JUMPT | a | pops a value; pc := a if it is not false |
| CALL | | pops a closure (above its argument); calls it |
| TAILCALL | | as CALL, the current frame replaced |
| RET | | pops the result, removes the frame, its closure and argument, pushes the result |
| PUSHTRAP | a | pushes a handler: a, fp, trap; trap := sp |
| POPTRAP | | pops the result, removes the handler, pushes the result |
| RAISE | | pops an exception; goes to the innermost handler with it pushed |
| IO | | pops a device, an operation, a, b; pushes the result |
| PEEK POKE | | Mem.peek and Mem.poke |
| PEEKB POKEB | | Mem.peek_byte and Mem.poke_byte |
| SP | | pushes sp, as an int |
| OBJ | | pops an int a, pushes the word a: the value at that address (Mem.obj) |
| ADDR | | pops a value, pushes its word as an int: a block's address (Mem.addr) |
| BLIT | | pops a, b and n, ints, copies the n words at a to b, whole (Mem.blit) |
