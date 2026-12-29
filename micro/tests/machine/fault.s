# Two faults given to a handler: a division by zero, then a stack that
# overflows, whose handler needs the sp the word refuge gives. It prints
# the cause (4, then 3) and goes on elsewhere; the second time, the exit.
main:
  SP
  SETGLOBAL refuge
  CONST 1
  CONST 5
  CONST handler
  CONST refuge
  SP
  SETGLOBAL -4
  POP 4
  CONST 1
  CONST 0
  DIV
  JUMP stop      # not reached
handler:
  ENTER
  LOCAL -4       # the cause
  CONST 48
  ADD
  SETGLOBAL digit
  CONST 0
  CONST 1
  GLOBAL digit
  CONST 0
  SP
  SETGLOBAL -4
  POP 4
  GLOBAL digit
  CONST 51       # 3, the overflow
  EQ
  JUMPNZ stop
fill:
  CONST 1
  JUMP fill
stop:
  CONST 0
  CONST 0
  CONST 5
  CONST 0
  SP
  SETGLOBAL -4
refuge:
  .word 0
digit:
  .word 0
