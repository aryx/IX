# fact 5 by a recursive closure: CALL of its code, ENTER, its argument
# and closure as LOCAL -4 and -3, the result in the argument's slot,
# LEAVE and RET 1 (dropping the closure); the exit status
# is 120. The machine's arithmetic is on words, an int n the word 2n+1:
# n * f is (2n) * (f asr 1), then the tag.
main:
  CONST $5
  CONST fact_clo
  DUP
  LOAD 0        # its code
  CALL
  CONST 1
  ASR            # stop takes a word
  JUMP stop

fact:
  ENTER
  LOCAL -4       # the argument
  CONST $0
  EQ
  JUMPZ rec
  CONST $1
  SETLOCAL -4
  LEAVE
  RET 1
rec:
  LOCAL -4
  CONST 1
  SUB            # 2n
  LOCAL -4
  CONST 2
  SUB            # the int n - 1
  LOCAL -3       # the closure
  DUP
  LOAD 0
  CALL
  CONST 1
  ASR            # fact (n - 1), untagged
  MUL
  CONST 1
  OR
  SETLOCAL -4
  LEAVE
  RET 1

# the closure, a static block: its header (size 1, tag 247), its code
  .word 1271
fact_clo:
  .word fact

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
