/* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. */
/* A program's text is read only, as on Plan 9 (mini-9pi's Fault, since
 * 2026-12-06): a store into it is the program's trap, here a child's,
 * and its parent, which shares the text, runs its code unchanged; a
 * read into it is refused. Before, the store went to the text's
 * page, shared by every process running the file, and by the next
 * exec of it. */
#include <u.h>
#include <libc.h>

typedef int (*fn)(int);

/* (ix's libc formats into a buffer only: snprint, vsnprint) */
static void
say(char *fmt, ...)
{
	char buf[256];
	va_list arg;

	va_start(arg, fmt);
	vsnprint(buf, sizeof buf, fmt, arg);
	va_end(arg);
	write(1, buf, strlen(buf));
}

/* (no strstr in ix's libc) */
static int
has(char *s, char *t)
{
	for(; *s != 0; s++)
		if(strncmp(s, t, strlen(t)) == 0)
			return 1;
	return 0;
}

int
seven(int x)
{
	return x + 7;
}

/* (a function's address as an argument: *(ulong*)seven = x is
 * compiled as a store to seven+0(SB), which mini-ld sends elsewhere,
 * docs/plans/bugs/ix.md) */
static ulong*
code_of(fn f)
{
	return (ulong*)f;
}

void
main(void)
{
	char w[256];
	int n, p[2];

	if(fork() == 0){
		*code_of(seven) = 0xE3A00009;	/* MOVW $9, R0 */
		exits("text written");
	}
	n = await(w, sizeof w - 1);
	w[n < 0 ? 0 : n] = 0;
	say("a store into the text a trap: %d\n", has(w, "fault write"));
	say("the text unchanged, seven(1) = %d\n", seven(1));
	pipe(p);
	write(p[1], "abcd", 4);
	say("a read into the text refused: %d\n", read(p[0], code_of(seven), 4) == -1);
	exits(nil);
}
