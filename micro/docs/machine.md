# The machine of u-IX

`micro-machine` emulates the machine u-IX runs on: a stack machine
made for u-ML (`language.md`). Its instructions are those a u-ML
compiler wants to emit, so that micro-ml's back end needs no register
allocation and its code reads like the expression it came from. It
stays low-level all the same: it knows words, blocks of words and a
stack, not lists or closures' meaning, and the collector is not in it.

## State

- **memory**: bytes, 4 MiB by default (`-m n`: n MiB), read and written
  as bytes or as words of 32 bits (little-endian);
- **pc**: the address of the instruction to run;
- **sp**: the stack's top; the stack grows down from the memory's end;
- **fp**: the current function's frame (below);
- **trap**: the innermost exception handler's frame, 0 when none;
- **hp**, **hl**: where the next block is allocated, and the end of
  the range it is allocated in; at first from the image's end to
  **limit**, the stack's bottom (a fourth of the memory up).

## An image

A program is an image: words loaded at address 0.

| word | holds |
|---|---|
| 0 | the image's size in bytes: hp starts there |
| 1 | the address where pc starts |
| 2 | the hook: the address of the slot that holds the collector's closure, 0 if none |
| 3, 4 | where the globals' slots start and end: the collector's roots |
| 5... | code and data, in the order the compiler wrote them |

An instruction is two words: its opcode, then its operand (0 when it
has none). The opcodes are `micro/machine/Opcode.ml`'s, a module of
u-ML that micro-ml and micro-machine share.

`micro-machine x.s` reads an image written as text instead: a line is
a label (`name:`), an instruction (`CONST 7`, `JUMP loop`) or a word
(`.word 12`, `.word name`); the labels `main`, `hook`, `globals` and
`globals_end` give the header's words. micro-ml prints that text with
`-S`.

## Allocation and the collector

ALLOC, MAKE and MAKESTR allocate a block at hp, which moves up. When
the block does not fit under hl, the machine calls the hook, a
function of u-ML (`Heap.refill`, `micro/kernel/`), with the words
wanted, its header included. It calls it as CALL does, the values the
block will hold still on the stack, and runs it to its RET; the hook
collects, or moves hp and hl to a free range, and the machine
allocates there. If the block still does not fit, or if there is no
hook, the machine stops: out of memory. While the hook runs, no
handler of the program's catches what it raises, and if it allocates
the machine stops: the collector must not allocate.

## Values

As u-ML's (`language.md`): an int n is the word 2n+1; any other word
is a block's address, its header the word before:

    size (20 bits) | color (2 bits) | tag (8 bits)

A word is 31 bits, sign-extended to 32 in memory (bit 31 a copy of
bit 30), so that it is an int of every host, tiny-ml's included. The
machine's arithmetic and comparisons take and give words, not ints,
its results kept to 31 bits, and a comparison gives the word 1 or 0:
micro-ml tags and untags around them (an int's a + b is A + (B - 1),
`Compile.untag`), as a compiler for a real machine does. An index
is a word too, and a byte: micro-ml adds a string's length word (s.[i]
is GETBYTE 4). The machine knows no header either: a block's tag is
its FIELD -1 and 255, its size that word's LSR 10, and an int is a
word whose AND 1 is 1. (`plan_classic_machine.md`: the allocation, the
calls and the exceptions still know blocks.)

## A frame

A call pushes its argument and its closure, then CALL pushes the
return address and the caller's fp, and fp is the new top:

    fp + 12   the argument
    fp + 8    the closure: its field 0 the code's address,
              then the free variables
    fp + 4    the return address
    fp + 0    the caller's fp
    fp - 4    local 0
    fp - 8    local 1 ...  (pushed and popped as the code goes)

Every function takes one argument; `f a b` is `(f a) b`, two calls.

## The instructions

The stack's top is s0, the word under it s1. "Pops a, b" means b was
on top.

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
| GETIDX | k | pops a block's address b and a word i, pushes the word at b + 4(i + k) (unchecked) |
| SETIDX | k | pops b, i and a value, stores the value there |
| GETBYTE | k | pops an address b and a word i, pushes the byte at b + i + k, as a word (unchecked) |
| SETBYTE | k | pops b, i and a word, stores its low byte at b + i + k |
| FILL | k | pops b, i, n and a word: the n bytes from b + i + k become its low byte (unchecked; `Bytes.fill`) |
| ALLOC | n * 256 + tag | pops n values (the first deepest), pushes a new block of them |
| MAKE | tag | pops a size n and a value, pushes a block of n fields, each the value |
| MAKESTR | | pops a length n, pushes a string of n bytes 0 |
| ADD SUB MUL DIV MOD | | pops words a, b, pushes a op b (DIV and MOD truncate, as OCaml's) |
| NEG | | pops a, pushes -a |
| AND OR XOR | | bitwise, on words |
| LSL LSR ASR | | pops a and b, shifts a by b (LSR's a its 31 bits) |
| EQ NE | | pops two words, pushes 1 if they are the same word (NE: not), else 0 |
| LT LE GT GE | | pops two words, pushes 1 if the comparison holds, else 0 |
| JUMP | a | pc := a |
| JUMPZ | a | pops a word; pc := a if it is 0 |
| JUMPNZ | a | pops a word; pc := a if it is not 0 |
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

An exception that no handler catches stops the machine: it prints
`uncaught exception X`, X the name in the exception's identity, and
exits with status 2.

## The devices

IO's device 0 is the console: operation 0 exits with the status a,
1 writes the byte a to the output, 2 reads a byte from the input (-1
at its end).

Device 1 is the memory, for the collector (`Mem`): operation 0 gives
hp, 1 hl, 2 limit, 3 the memory's size; 4 sets hp to a, 5 sets hl to
a; 6 gives the kernel's entry, a word the machine keeps for the
kernel, and 7 sets it to a (`Command`).

Device 2 is the disk (micro-machine's `-d`), of sectors of 1024
bytes: operation 0 reads the sector a to the memory at b, 1 writes
the memory at b to the sector a, 2 gives the number of sectors. b is
an address the kernel takes from a string (`Disk`, `Mem.addr`): it
holds since IO does not allocate.

Device 3 is the screen, of a size the host chooses (1024 by 768, 640
by 480 with `-size`), pixels of a byte (red, green and
blue in 3, 3 and 2 bits): operation 0 gives its width, 1 its height,
2 shows the pixels at a (`Screen.show`, a bytes' address, as the
disk's). Device 4 is the keys and the mouse: operation 0 waits for
the next event, a milliseconds at most (0: as long as it takes), and
gives its kind: 1 a key, 2 the mouse, 0 none in the time, -1 the
input's end; then 1 gives the key's byte, 2, 3 and 4 the mouse's x,
y and buttons. On the host (`Display`), the screen is a window, t-IX's
`tiny-machine-window` run on two pipes (`-window`), or the events come
from a file and the last screen is written to a PPM (`-events`,
`-screen`), for the tests.
