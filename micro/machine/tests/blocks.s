# Blocks made and read: blocks made at hp (the header's word 7) by hand
# as micro-ml's code makes them, read by LOAD, LOADX and STOREX, a
# string's by STOREB and LOADB, a header's tag and size (LOAD -4),
# an int's low bit. An index, a byte and a message's words are words.
# Prints "ok" when each check passes; the exit status is the index of
# the first that fails.
main:
  CONST $0       # local 0's place: main has no frame, fp is the memory's end
  GLOBAL 28      # hp, the header's address
  DUP
  CONST 12
  ADD
  SETGLOBAL 28  # hp past the block
  DUP
  CONST 2056     # 2 fields, tag 8
  STORE 0
  DUP
  CONST $3
  STORE 4
  DUP
  CONST $4
  STORE 8
  CONST 4
  ADD            # the block: its field 0's address
  DUP
  LOAD 4
  CONST $4
  EQ
  JUMPZ fail1
  DUP
  LOAD -4
  CONST 255
  AND
  CONST 8
  EQ
  JUMPZ fail2
  LOAD -4
  CONST 10
  LSR
  CONST 2
  EQ
  JUMPZ fail3
  GLOBAL 28
  DUP
  CONST 16
  ADD
  SETGLOBAL 28
  DUP
  CONST 3072     # [| 7; 7; 7 |]
  STORE 0
  DUP
  CONST $7
  STORE 4
  DUP
  CONST $7
  STORE 8
  DUP
  CONST $7
  STORE 12
  CONST 4
  ADD
  DUP
  CONST 2
  CONST $9
  STOREX
  CONST 2
  LOADX
  CONST $9
  EQ
  JUMPZ fail4
  GLOBAL 28
  DUP
  CONST 12
  ADD
  SETGLOBAL 28
  DUP
  CONST 2300     # a string of 2 bytes, tag 252
  STORE 0
  DUP
  CONST $2
  STORE 4
  DUP
  CONST 0
  STORE 8
  CONST 4
  ADD
  DUP
  CONST 0
  CONST 111
  STOREB 4
  DUP
  CONST 1
  CONST 107
  STOREB 4
  SETLOCAL 0
  CONST 0
  CONST 1
  LOCAL 0
  CONST 0
  LOADB 4
  CONST 0
  SP
  SETGLOBAL -4
  POP 4
  CONST 0
  CONST 1
  LOCAL 0
  CONST 1
  LOADB 4
  CONST 0
  SP
  SETGLOBAL -4
  POP 4
  CONST 0
  CONST 1
  CONST 10
  CONST 0
  SP
  SETGLOBAL -4
  POP 4
  CONST $5
  CONST 1
  AND
  JUMPZ fail5
  CONST 0
  JUMP stop
fail1:
  CONST 1
  JUMP stop
fail2:
  CONST 2
  JUMP stop
fail3:
  CONST 3
  JUMP stop
fail4:
  CONST 4
  JUMP stop
fail5:
  CONST 5
  JUMP stop

# the machine stopped, the status on top: the console's operation 0, a
# message of four words on the stack, its address stored at -4
stop:
  SETGLOBAL status
  CONST 0
  CONST 0
  GLOBAL status
  CONST 0
  SP
  SETGLOBAL -4
status:
  .word 0
