# fact 5 by a recursive closure: CALL, ARG, CLO, RET; the exit status
# is 120. The machine's arithmetic is on words, an int n the word 2n+1:
# n * f is (2n) * (f asr 1), then the tag.
main:
  CONST $5
  CONST fact_clo
  CALL
  HALT

fact:
  ARG
  CONST $0
  EQ
  JUMPZ rec
  CONST $1
  RET
rec:
  ARG
  CONST 1
  SUB            # 2n
  ARG
  CONST 2
  SUB            # the int n - 1
  CLO
  CALL
  CONST 1
  ASR            # fact (n - 1), untagged
  MUL
  CONST 1
  OR
  RET

# the closure, a static block: its header (size 1, tag 247), its code
  .word 1271
fact_clo:
  .word fact
