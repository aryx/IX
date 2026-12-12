# Blocks made and read: blocks made at hp (the header's word 7) by hand
# as micro-ml's code makes them, read by FIELD, GETIDX and SETIDX, a
# string's by SETBYTE and GETBYTE, a header's tag and size (FIELD -1),
# an int's low bit. An index, a byte and IO's operands are words.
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
  SETFIELD 0
  DUP
  CONST $3
  SETFIELD 1
  DUP
  CONST $4
  SETFIELD 2
  CONST 4
  ADD            # the block: its field 0's address
  DUP
  FIELD 1
  CONST $4
  EQ
  JUMPZ fail1
  DUP
  FIELD -1
  CONST 255
  AND
  CONST 8
  EQ
  JUMPZ fail2
  FIELD -1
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
  SETFIELD 0
  DUP
  CONST $7
  SETFIELD 1
  DUP
  CONST $7
  SETFIELD 2
  DUP
  CONST $7
  SETFIELD 3
  CONST 4
  ADD
  DUP
  CONST 2
  CONST $9
  SETIDX
  CONST 2
  GETIDX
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
  SETFIELD 0
  DUP
  CONST $2
  SETFIELD 1
  DUP
  CONST 0
  SETFIELD 2
  CONST 4
  ADD
  DUP
  CONST 0
  CONST 111
  SETBYTE 4
  DUP
  CONST 1
  CONST 107
  SETBYTE 4
  SETLOCAL 0
  CONST 0
  CONST 1
  LOCAL 0
  CONST 0
  GETBYTE 4
  CONST 0
  IO
  POP 1
  CONST 0
  CONST 1
  LOCAL 0
  CONST 1
  GETBYTE 4
  CONST 0
  IO
  POP 1
  CONST 0
  CONST 1
  CONST 10
  CONST 0
  IO
  POP 1
  CONST $5
  CONST 1
  AND
  JUMPZ fail5
  CONST 0
  HALT
fail1:
  CONST 1
  HALT
fail2:
  CONST 2
  HALT
fail3:
  CONST 3
  HALT
fail4:
  CONST 4
  HALT
fail5:
  CONST 5
  HALT
