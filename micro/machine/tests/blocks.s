# Blocks made and read: ALLOC and FIELD, MAKE with GETIDX and SETIDX,
# MAKESTR with SETBYTE and GETBYTE, a header's tag and size (FIELD -1),
# an int's low bit. An index and a byte are words. Prints "ok" when each
# check passes; the exit status is the index of the first that fails.
main:
  CONST $0       # local 0's place: main has no frame, fp is the memory's end
  CONST $3
  CONST $4
  ALLOC 520      # 2 fields, tag 8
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
  CONST $5
  CONST $7
  MAKE 0         # [| 7; 7; 7; 7; 7 |]
  DUP
  CONST 2
  CONST $9
  SETIDX
  CONST 2
  GETIDX
  CONST $9
  EQ
  JUMPZ fail4
  CONST $2
  MAKESTR
  DUP
  CONST 0
  CONST 111
  SETBYTE 4
  DUP
  CONST 1
  CONST 107
  SETBYTE 4
  SETLOCAL 0
  CONST $0
  CONST $1
  LOCAL 0
  CONST 0
  GETBYTE 4
  CONST 1
  LSL
  CONST 1
  OR
  CONST $0
  IO
  POP 1
  CONST $0
  CONST $1
  LOCAL 0
  CONST 1
  GETBYTE 4
  CONST 1
  LSL
  CONST 1
  OR
  CONST $0
  IO
  POP 1
  CONST $0
  CONST $1
  CONST $10
  CONST $0
  IO
  POP 1
  CONST $5
  CONST 1
  AND
  JUMPZ fail5
  CONST $0
  HALT
fail1:
  CONST $1
  HALT
fail2:
  CONST $2
  HALT
fail3:
  CONST $3
  HALT
fail4:
  CONST $4
  HALT
fail5:
  CONST $5
  HALT
