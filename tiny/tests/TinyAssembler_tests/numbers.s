; tiny-as's numbers at their edges (TinyAssembler_test.sh): read by
; Int64.of_string_opt, their bits past 32 dropped; -S prints the
; words (numbers.expected). The refused ones are in the script.
	li	r1, 0xffffffff
	li	r1, -1
	li	r1, 2147483647
	li	r1, -2147483648
	li	r1, 4294967295
	li	r1, 0x100000000
	li	r1, 0x123456789
	li	r1, 0X7f
	li	r1, 'A'
	addi	r1, r1, 32767
	addi	r1, r1, -32768
	addi	r1, r1, -0x10
	ldw	r1, -4(sp)
	lui	r1, 0x1234
	.word	0xdeadbeef, -2, 65536
	.byte	0x1ff, 255, -1
