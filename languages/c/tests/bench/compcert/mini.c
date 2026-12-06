// Claude Code, Copyright (C) 2026 Yoann Padioleau, LGPL 2.1: see license.txt.
//
// The allocator of mini.h, its putc, and the main around the program's,
// compiled by mini-cc and linked before goken's libc. goken's malloc (port/minimal_malloc.c) is a bump that never
// frees: binarytrees, which frees its trees, runs out of its 64 MB.
// This one is tiny.c's, its heap an array: a freed block goes on the
// list of its size, in 8 bytes, and the next malloc of that size
// takes it back; a block of 1 KB or more is never given back. A
// block's size is in the word before it.

#include <u.h>
#include <libc.h>

enum { HEAPSIZE = 256*1024*1024 };
static char heap[HEAPSIZE];
static char *heapnext = heap;
static char *freed[128];

void*
bench_malloc(ulong n)
{
	char *p;

	n = (n + 7) & ~7;
	if(n < 1024 && freed[n / 8] != nil){
		p = freed[n / 8];
		freed[n / 8] = *(char**)p;
		return p;
	}
	if(heapnext + n + 8 > heap + HEAPSIZE)
		return nil;
	p = heapnext + 8;
	*(ulong*)(p - 4) = n;
	heapnext = p + n;
	return p;
}

void
bench_free(void *v)
{
	char *p;
	ulong n;

	p = v;
	if(p == nil)
		return;
	n = *(ulong*)(p - 4);
	if(n < 1024){
		*(char**)p = freed[n / 8];
		freed[n / 8] = p;
	}
}

void*
bench_calloc(ulong n, ulong size)
{
	void *p;

	p = bench_malloc(n * size);
	if(p != nil)
		memset(p, 0, n * size);
	return p;
}

// putc's bytes, buffered as stdio's, written when full and when the
// program's main returns
static uchar out[8192];
static int nout;

static void
flush(void)
{
	if(nout > 0)
		write(1, out, nout);
	nout = 0;
}

int
bench_putc(int c)
{
	if(nout == sizeof out)
		flush();
	out[nout++] = c;
	return c;
}

extern int bench_main(int, char**);

void
main(int argc, char **argv)
{
	int r;

	r = bench_main(argc, argv);
	flush();
	exits(r == 0 ? nil : "fail");
}
