// Claude Code, Copyright (C) 2026 Yoann Padioleau, LGPL 2.1: see license.txt.
//
// The library calls of tiny.h, compiled by tiny-cc and linked after
// tiny/runtime/c/libc.o, then tiny/runtime/ml/end.s last: its _end is
// where the heap starts.

#include "tiny.h"

extern char _end[];

// printf's verbs are libc.c's print's (d u x s c, l ignored), and i
// (binarytrees' %li, a d), with a width: nsieve's %8u
int
printf(char *fmt, ...)
{
	char buf[1024], tmp[16], verb[3];
	char *o, *s;
	int *ap;
	int n, w;

	ap = (int*)&fmt + 1;
	o = buf;
	for(; *fmt; fmt++){
		if(*fmt != '%'){
			*o++ = *fmt;
			continue;
		}
		fmt++;
		w = 0;
		while(*fmt >= '0' && *fmt <= '9')
			w = w * 10 + *fmt++ - '0';
		while(*fmt == 'l')
			fmt++;
		s = tmp;
		if(*fmt == 's')
			s = (char*)*ap++;
		else if(*fmt == 'c'){
			tmp[0] = *ap++;
			tmp[1] = 0;
		} else if(*fmt == 'd' || *fmt == 'i' || *fmt == 'u' || *fmt == 'x'){
			verb[0] = '%';
			verb[1] = *fmt == 'i' ? 'd' : *fmt;
			verb[2] = 0;
			sprint(tmp, verb, *ap++);
		} else {
			tmp[0] = *fmt;
			tmp[1] = 0;
		}
		for(n = strlen(s); n < w; n++)
			*o++ = ' ';
		while(*s)
			*o++ = *s++;
	}
	n = o - buf;
	write(1, buf, n);
	return n;
}

int
putchar(int c)
{
	char b;

	b = c;
	write(1, &b, 1);
	return c;
}

int
puts(char *s)
{
	write(1, s, strlen(s));
	write(1, "\n", 1);
	return 0;
}

// The heap: from _end up, to 64 KB below the stack. A freed block goes
// on the list of its size, in 8 bytes, the next malloc of that size
// takes it back; a block of 1 KB or more is never given back (the
// benchmarks free small ones: chomp's lists, binarytrees' nodes).
// A block's size is in the word before it.
static char *brk;
static char *freed[128];

void*
bench_malloc(ulong n)
{
	char *p;
	char here;

	n = (n + 7) & ~7;
	if(n < 1024 && freed[n / 8] != 0){
		p = freed[n / 8];
		freed[n / 8] = *(char**)p;
		return p;
	}
	if(brk == 0)
		brk = (char*)(((ulong)_end + 7) & ~7);
	if(brk + n + 8 > &here - 65536)
		return 0;
	p = brk + 8;
	*(ulong*)(p - 4) = n;
	brk = p + n;
	return p;
}

void
bench_free(void *v)
{
	char *p;
	ulong n;

	p = v;
	if(p == 0)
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
	if(p != 0)
		memset(p, 0, n * size);
	return p;
}

void
bench_exit(int status)
{
	if(status == 0)
		exits(0);
	exits("exit");
}

void
bench_assert(char *s)
{
	print("assert failed: %s\n", s);
	exits("assert");
}

void*
memcpy(void *d, void *s, ulong n)
{
	char *p, *q;

	p = d;
	q = s;
	while(n-- > 0)
		*p++ = *q++;
	return d;
}

int
memcmp(void *a, void *b, ulong n)
{
	uchar *p, *q;

	p = a;
	q = b;
	for(; n > 0; n--, p++, q++)
		if(*p != *q)
			return *p - *q;
	return 0;
}

static void
swap(char *a, char *b, ulong size)
{
	char t;

	while(size-- > 0){
		t = *a;
		*a++ = *b;
		*b++ = t;
	}
}

// a quicksort, the last element the pivot (qsort.c's input is random)
void
qsort(void *base, ulong n, ulong size, int (*cmp)(void*, void*))
{
	char *a, *pivot;
	ulong i, last;

	while(n > 1){
		a = base;
		pivot = a + (n - 1) * size;
		last = 0;
		for(i = 0; i < n - 1; i++)
			if(cmp(a + i * size, pivot) < 0){
				swap(a + i * size, a + last * size, size);
				last++;
			}
		swap(a + last * size, pivot, size);
		qsort(a, last, size, cmp);
		base = a + (last + 1) * size;
		n = n - last - 1;
	}
}

// ANSI C's example
static ulong seed = 1;

int
rand(void)
{
	seed = seed * 1103515245 + 12345;
	return (seed / 65536) % 32768;
}
