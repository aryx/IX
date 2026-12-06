// Claude Code, Copyright (C) 2026 Yoann Padioleau, LGPL 2.1: see license.txt.
//
// What the benchmarks take from C's library, for mini-cc: speed.sh puts
// this file in place of their #include <...> lines. goken's libc is
// Plan 9's: print is printf, and it has no putchar nor puts; its
// malloc never frees, mini.c's does.

#include <u.h>
#include <libc.h>

#define NULL nil
#define printf print
#define putchar(c) print("%c", c)
#define puts(s) print("%s\n", s)
#define malloc bench_malloc
#define free bench_free
#define calloc bench_calloc

extern void *bench_malloc(ulong);
extern void bench_free(void*);
extern void *bench_calloc(ulong, ulong);
