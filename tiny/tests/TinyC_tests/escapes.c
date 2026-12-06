// Claude Code, Copyright (C) 2026 Yoann Padioleau, LGPL (see TinyC.ml)
//
// A string's hexadecimal escapes, as aes.c's keys in CompCert's
// benchmarks (languages/c/tests/speed.sh) write them (old: \x was an x).
#include "libc.h"

void
main(int argc, char *argv[])
{
	char *s;

	s = "\x01\x0A\xff\x7e";
	print("%d %d %d %d\n", s[0], s[1], s[2] & 0xff, s[3]);
	exits(0);
}
