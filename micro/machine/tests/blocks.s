# Blocks made and read: ALLOC and FIELD, MAKE with GETIDX and SETIDX,
# MAKESTR with SETBYTE and GETBYTE, TAG, SIZE, ISINT. Prints "ok" when
# each check passes; the exit status is the index of the first that
# fails.
main:
  CONST $0       # local 0's place: main has no frame, fp is the memory's end
  CONST $3
  CONST $4
  ALLOC 520      # 2 fields, tag 8
  DUP
  FIELD 1
  CONST $4
  EQ
  JUMPF fail1
  DUP
  TAG
  CONST $8
  EQ
  JUMPF fail2
  SIZE
  CONST $2
  EQ
  JUMPF fail3
  CONST $5
  CONST $7
  MAKE 0         # [| 7; 7; 7; 7; 7 |]
  DUP
  CONST $2
  CONST $9
  SETIDX
  CONST $2
  GETIDX
  CONST $9
  EQ
  JUMPF fail4
  CONST $2
  MAKESTR
  DUP
  CONST $0
  CONST $111
  SETBYTE
  DUP
  CONST $1
  CONST $107
  SETBYTE
  SETLOCAL 0
  CONST $0
  CONST $1
  LOCAL 0
  CONST $0
  GETBYTE
  CONST $0
  IO
  POP 1
  CONST $0
  CONST $1
  LOCAL 0
  CONST $1
  GETBYTE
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
  ISINT
  JUMPF fail5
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
