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
- **hp**, **hl**: where the next block is allocated, and the limit;
  from the image's end to the stack's bottom (a fourth of the memory).

## An image

A program is an image: words loaded at address 0.

| word | holds |
|---|---|
| 0 | the image's size in bytes: hp starts there |
| 1 | the address where pc starts |
| 2... | code and data, in the order the compiler wrote them |

An instruction is two words: its opcode, then its operand (0 when it
has none). The opcodes are `micro/machine/Opcode.ml`'s, a module of
u-ML that micro-ml and micro-machine share.

`micro-machine x.s` reads an image written as text instead: a line is
a label (`name:`), an instruction (`CONST 7`, `JUMP loop`) or a word
(`.word 12`, `.word name`). micro-ml prints that text with `-S`.

## Values

As u-ML's (`language.md`): an int n is the word 2n+1; any other word
is a block's address, its header the word before:

    size (20 bits) | color (2 bits) | tag (8 bits)

The machine's arithmetic takes and gives such ints, its results kept
to 31 bits.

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
| GETIDX | | pops a block and an int i, pushes field i (unchecked) |
| SETIDX | | pops a block, i, a value, stores it in field i |
| GETBYTE | | pops a string and i, pushes its byte i as an int (unchecked) |
| SETBYTE | | pops a string, i and an int, stores its low byte |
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

An exception that no handler catches stops the machine: it prints
`uncaught exception X`, X the name in the exception's identity, and
exits with status 2.

## The devices

IO's device 0 is the console: operation 0 exits with the status a,
1 writes the byte a to the output, 2 reads a byte from the input (-1
at its end). Disk and screen come with stages 5 and 6.
