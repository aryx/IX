// Claude Code, Copyright (C) 2026 Yoann Padioleau, LGPL (see TinyC.ml)
//
// Unsigned division and remainder at their edges: divisors past 2^31,
// dividends with the top bit set, powers of two. TinyCPU has only a
// signed division, so tiny-cc calls the runtime's __udivmod; the
// random programs rarely reach its corners. By a constant power of
// two up to 65536, a shift and an and instead (2^30: still the call;
// a signed one still divides).
#include "libc.h"

unsigned vals[] = { 0, 1, 2, 3, 7, 10, 255, 65535, 65536, 1000003,
	0x7fffffff, 0x80000000, 0x80000001, 0xc0000000, 0xfffffffe, 0xffffffff };

void
main(int argc, char *argv[])
{
	int i, j, n;
	unsigned a, b, sum;

	n = sizeof vals / sizeof vals[0];
	sum = 0;
	for(i = 0; i < n; i++)
		for(j = 1; j < n; j++){
			a = vals[i];
			b = vals[j];
			print("%ud / %ud = %ud rem %ud\n", a, b, a / b, a % b);
			sum = sum * 31 + a / b + a % b;
		}
	print("%ud\n", sum);
	for(i = 0; i < n; i++){
		a = vals[i];
		print("%ud: %ud %ud %ud %ud %ud ", a,
			a / 1, a % 1, a / 32, a % 32, a / 65536);
		print("%ud %ud %ud %ud %ud\n", a % 65536,
			a / 0x40000000, a % 0x40000000, a / 3, a % 3);
	}
	i = -37;
	print("%d %d\n", i / 4, i % 4);
	exits(0);
}
