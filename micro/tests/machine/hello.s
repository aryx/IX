# Two bytes and a newline written on the console, then the exit status
# 0. Each byte is a message of four words on the stack: the console's
# device, 0, its operation 1, the byte, and 0. The message's address,
# stored at -4, gives it to the device.
main:
  CONST 0
  CONST 1
  CONST 104
  CONST 0
  SP
  SETGLOBAL -4
  POP 4
  CONST 0
  CONST 1
  CONST 105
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
  CONST 0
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
