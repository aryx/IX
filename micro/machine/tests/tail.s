# A function that calls itself a million times by TAILCALL, in a stack
# that would hold some sixty thousand frames: the exit status is 7.
main:
  CONST $1000000
  CONST loop_clo
  CALL
  HALT

loop:
  ARG
  CONST $0
  EQ
  JUMPZ again
  CONST $7
  RET
again:
  ARG
  CONST 2        # the int n is the word 2n+1: n - 1 is the word less 2
  SUB
  CLO
  TAILCALL

  .word 1271
loop_clo:
  .word loop
