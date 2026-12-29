# A function that calls itself a million times by a tail call, in a stack
# that would hold some sixty thousand frames: the exit status is 7.
main:
  CONST $1000000
  CONST loop_clo
  DUP
  LOAD 0        # its code
  CALL
  CONST 1
  ASR            # stop takes a word
  JUMP stop

loop:
  ENTER
  LOCAL -4       # the argument
  CONST $0
  EQ
  JUMPZ again
  CONST $7
  SETLOCAL -4    # the result in the argument's slot
  LEAVE
  RET 1
again:
  LOCAL -4
  CONST 2        # the int n is the word 2n+1: n - 1 is the word less 2
  SUB
  LOCAL -3       # the closure
  SETLOCAL -3    # a tail call: the frame's argument and closure replaced,
  SETLOCAL -4    # the frame dropped, the closure's code jumped to
  LEAVE
  SP
  LOAD 4         # the closure, under the return address
  LOAD 0
  JUMPI

  .word 1271
loop_clo:
  .word loop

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
