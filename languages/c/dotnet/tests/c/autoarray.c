// Claude Code, Copyright (C) 2026 Yoann Padioleau, LGPL 2.1: see license.txt.
//
// Local arrays given their elements by an initializer: whole, partial
// (the rest zero), a string. -dotnet made each element a variable of
// its own (the array read as zeros), and a partial one ran 5c's
// clearing loop, its pointer in the array's first word (an index out
// of range). tiny-cc has no such initializer: not in TinyC_tests.
#include "libc.h"

int
sum(int *p, int n)
{
	int i, s;

	s = 0;
	for(i = 0; i < n; i++)
		s = s * 10 + p[i];
	return s;
}

void
main(int argc, char *argv[])
{
	int a[4] = { 1, 2, 3, 4 };
	int b[3] = { 5 };
	char c[4] = "ab";

	print("%d %d %d %d\n", sum(a, 4), sum(b, 3), a[2], b[0]);
	print("%s %d\n", c, c[3]);
	exits(0);
}
