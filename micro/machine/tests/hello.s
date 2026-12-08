# Two bytes and a newline written on the console (IO 0 1 c 0), then the
# exit status 0.
main:
  CONST $0
  CONST $1
  CONST $104
  CONST $0
  IO
  POP 1
  CONST $0
  CONST $1
  CONST $105
  CONST $0
  IO
  POP 1
  CONST $0
  CONST $1
  CONST $10
  CONST $0
  IO
  POP 1
  CONST $0
  HALT
