# A function that calls itself a million times by a tail call, in a stack
# that would hold some sixty thousand frames: the exit status is 7.
main:
  CONST $1000000
  CONST loop_clo
  DUP
  FIELD 0        # its code
  CALL
  CONST 1
  ASR            # HALT takes a word
  HALT

loop:
  LOCAL -4       # the argument
  CONST $0
  EQ
  JUMPZ again
  CONST $7
  RET 2
again:
  LOCAL -4
  CONST 2        # the int n is the word 2n+1: n - 1 is the word less 2
  SUB
  LOCAL -3       # the closure
  SETLOCAL -3    # a tail call: the frame's argument and closure replaced
  SETLOCAL -4
  LOCAL -3
  FIELD 0
  JUMPI

  .word 1271
loop_clo:
  .word loop
