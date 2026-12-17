// Claude Code
// Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
//
// host.s for mini-asm: what the kernel built for a page asks of its
// machine, in a kernel built by ix's tools (mkkernel's WEB=1). host.s
// says what each request does. Each is a read of a register of CP15
// that no processor has, which mini-qemu's board (Board.host_call)
// answers from r0, r1 and r2. mini-cc's C passes the first argument in
// R0 and the others on the stack, so they are loaded into R1 and R2
// first.

// host_move(to, from, n): as memmove
TEXT host_move+0(SB), $0
	MOVW	from+4(FP), R1
	MOVW	n+8(FP), R2
	MRC	15, 7, R0, C(15), C(0), 0
	RET
// host_fill(to, byte, n): as memset
TEXT host_fill+0(SB), $0
	MOVW	c+4(FP), R1
	MOVW	n+8(FP), R2
	MRC	15, 7, R0, C(15), C(0), 1
	RET
// host_input(buf)
TEXT host_input+0(SB), $0
	MRC	15, 7, R0, C(15), C(0), 2
	RET
// host_cursor(buf)
TEXT host_cursor+0(SB), $0
	MRC	15, 7, R0, C(15), C(0), 3
	RET
// host_draw(desc)
TEXT host_draw+0(SB), $0
	MRC	15, 7, R0, C(15), C(0), 4
	RET
// host_code(pa, n)
TEXT host_code+0(SB), $0
	MOVW	n+4(FP), R1
	MRC	15, 7, R0, C(15), C(0), 5
	RET
