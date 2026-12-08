# fact 5 by a recursive closure: CALL, ARG, CLO, RET; the exit status
# is 120.
main:
  CONST $5
  CONST fact_clo
  CALL
  HALT

fact:
  ARG
  CONST $0
  EQ
  JUMPF rec
  CONST $1
  RET
rec:
  ARG
  ARG
  CONST $1
  SUB
  CLO
  CALL
  MUL
  RET

# the closure, a static block: its header (size 1, tag 247), its code
  .word 1271
fact_clo:
  .word fact
