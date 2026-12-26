# The second operand in the instruction (not 0) or on the stack: the
# same results, the operand negative or past 23 bits (EXT) too. The
# exit status is 0, or the index of the first check that fails.
main:
  CONST 1
  CONST 40
  ADD 25
  CONST 5
  SUB            # 60
  DIV 7          # 8
  LSL 4          # 128
  ADD -100       # 28
  EQ 28
  JUMPZ fail
  POP 1
  CONST 2
  CONST 1
  ADD 100000000
  SUB 99999999   # 2
  MUL -3
  ASR 1          # -3
  LT -2
  JUMPZ fail
  POP 1
  CONST 3
  CONST 7
  AND 5
  OR 2
  XOR 1          # 6
  MOD 4          # 2
  GE 2
  JUMPZ fail
  CONST 0
  JUMP stop
fail:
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
