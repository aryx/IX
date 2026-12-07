/* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. */
/* rfork(RFNOMNT), Plan 9's sandbox (mini-9pi since 2026-12-07): once
 * set, a "#" device is refused but pipes, the process's descriptors
 * and environment, the console and processes (#| #d #e #c #p), and
 * every child and copy of the namespace keeps it. Before, the flag was
 * accepted and did nothing: #S, the disks, opened as well after it. */
#include <u.h>
#include <libc.h>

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

/* 1 if name opens, else 0 and the error in err */
static int
opens(char *name, char *err)
{
	int fd;

	err[0] = 0;
	fd = open(name, OREAD);
	if(fd < 0){
		errstr(err, ERRMAX);
		return 0;
	}
	close(fd);
	return 1;
}

/* a child's view, its exit status what it found */
static int
child_refused(int flags)
{
	char err[ERRMAX], w[256];
	int n;

	if(rfork(flags) == 0)
		exits(opens("#S", err) ? "opened" : nil);
	n = await(w, sizeof w - 1);
	w[n < 0 ? 0 : n] = 0;
	return n > 0 && !has(w, "opened");
}

void
main(void)
{
	char err[ERRMAX];

	say("#S before: %d\n", opens("#S", err));
	rfork(RFNOMNT);
	say("#S after: %d, %s\n", opens("#S", err), err);
	say("#c after: %d\n", opens("#c/pid", err));
	say("a child refused too: %d\n", child_refused(RFPROC|RFFDG));
	say("a copied namespace too: %d\n", child_refused(RFPROC|RFFDG|RFNAMEG));
	exits(nil);
}
