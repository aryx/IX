# The timer's trap: set to 20 instructions, it comes while the program
# counts in a loop; the handler prints "t", sets the timer again and
# returns (LEAVE, RET 2), and the loop goes on as if nothing had come.
# At the third, the exit's status is the count, so that the traps must
# come at the same instructions each time.
main:
  CONST 1        # the handler
  CONST 5
  CONST handler
  CONST 0
  SP
  SETGLOBAL -4
  POP 4
  CONST 6        # the timer
  CONST 3
  CONST 20
  CONST 0
  SP
  SETGLOBAL -4
  POP 4
loop:
  GLOBAL count
  CONST 1
  ADD
  SETGLOBAL count
  JUMP loop
handler:
  ENTER
  CONST 0
  CONST 1
  CONST 116
  CONST 0
  SP
  SETGLOBAL -4
  POP 4
  GLOBAL traps
  CONST 1
  ADD
  DUP
  SETGLOBAL traps
  CONST 3
  EQ
  JUMPNZ stop
  CONST 6
  CONST 3
  CONST 20
  CONST 0
  SP
  SETGLOBAL -4
  POP 4
  LEAVE
  RET 2
stop:
  CONST 0
  CONST 0
  GLOBAL count
  CONST 0
  SP
  SETGLOBAL -4
count:
  .word 0
traps:
  .word 0
