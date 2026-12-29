# An exception raised two calls deep and caught by main's handler, which
# finds it is Boom by its identity, prints "c" and exits with 2. The
# machine knows no handlers: micro-ml's code keeps their chain in the
# header's word 20 (sp at the innermost, 0 if none) and the exception
# raised in its word 24.
main:
  CONST handler  # the handler pushed: its code, fp, the chain's last
  FP
  GLOBAL 20
  SP
  SETGLOBAL 20
  CONST $0
  CONST deep_clo
  DUP
  LOAD 0        # its code
  CALL
  CONST 1        # not reached
  JUMP stop
handler:
  GLOBAL 24
  LOAD 0
  CONST boom_id
  EQ
  JUMPZ wrong
  CONST 0
  CONST 1
  CONST 99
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
  CONST 2
  JUMP stop
wrong:
  CONST 4
  JUMP stop

deep:
  ENTER
  CONST $0
  CONST deeper_clo
  DUP
  LOAD 0
  CALL
  SETLOCAL -4
  LEAVE
  RET 1
deeper:
  CONST boom     # raise Boom: the stack cut back to the handler,
  SETGLOBAL 24   # which is popped, its fp restored, its code jumped to
  GLOBAL 20
  SETSP
  SETGLOBAL 20
  SETFP
  JUMPI

  .word 1271
deep_clo:
  .word deep
  .word 1271
deeper_clo:
  .word deeper
# the exception's identity, the string "Boom" (size 2, tag 252: its
# length, then its bytes), and the exception, a block of it
  .word 2300
boom_id:
  .word $4
  .word 0x6d6f6f42
  .word 1024
boom:
  .word boom_id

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
