// Claude Code, Copyright (C) 2026 Yoann Padioleau, LGPL 2.1: see license.txt.
//
// What the benchmarks take from C's library, for tiny-cc: speed.sh puts
// this file in place of their #include <...> lines, then runs cpp on
// them (tiny-cc's preprocessor has no #ifdef and no macro with
// arguments). The names are tiny/runtime/c/libc.h's (Plan 9's) and
// tiny.c's; where libc.c has one already (malloc, a bump that never
// frees) tiny.c's has another name.

#include "libc.h"

#define NULL 0
#define malloc bench_malloc
#define free bench_free
#define calloc bench_calloc
#define exit bench_exit
#define atol atoi
#define assert(x) do { if(!(x)) bench_assert(#x); } while(0)

extern int printf(char*, ...);
extern int putchar(int);
extern int puts(char*);
extern void *bench_malloc(ulong);
extern void bench_free(void*);
extern void *bench_calloc(ulong, ulong);
extern void bench_exit(int);
extern void bench_assert(char*);
extern void *memcpy(void*, void*, ulong);
extern int memcmp(void*, void*, ulong);
extern void qsort(void*, ulong, ulong, int (*)(void*, void*));
extern int rand(void);
