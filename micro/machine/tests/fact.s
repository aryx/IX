# fact 5 by a recursive closure: CALL of its code, its argument and
# closure as LOCAL -4 and -3, RET 2 (dropping them); the exit status
# is 120. The machine's arithmetic is on words, an int n the word 2n+1:
# n * f is (2n) * (f asr 1), then the tag.
main:
  CONST $5
  CONST fact_clo
  DUP
  FIELD 0        # its code
  CALL
  CONST 1
  ASR            # HALT takes a word
  HALT

fact:
  LOCAL -4       # the argument
  CONST $0
  EQ
  JUMPZ rec
  CONST $1
  RET 2
rec:
  LOCAL -4
  CONST 1
  SUB            # 2n
  LOCAL -4
  CONST 2
  SUB            # the int n - 1
  LOCAL -3       # the closure
  DUP
  FIELD 0
  CALL
  CONST 1
  ASR            # fact (n - 1), untagged
  MUL
  CONST 1
  OR
  RET 2

# the closure, a static block: its header (size 1, tag 247), its code
  .word 1271
fact_clo:
  .word fact
