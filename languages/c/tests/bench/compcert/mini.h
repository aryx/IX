// Claude Code, Copyright (C) 2026 Yoann Padioleau, LGPL 2.1: see license.txt.
//
// What the benchmarks take from C's library, for mini-cc: speed.sh puts
// this file in place of their #include <...> lines. goken's libc is
// Plan 9's: print is printf, and it has no putchar nor puts, no
// size_t, no float functions (cosf: cos's double); its malloc never
// frees, mini.c's does. putc to stdout (mandelbrot's bytes) is mini.c's
// buffer (print's %c of a byte past 127 is UTF-8), written when the
// program's main, renamed, returns to mini.c's: goken's start calls
// exit, not exits, which runs atexit's.

#include <u.h>
#include <libc.h>

#define NULL nil
#define printf print
#define putchar(c) print("%c", c)
#define puts(s) print("%s\n", s)
#define malloc bench_malloc
#define free bench_free
#define calloc bench_calloc
#define main bench_main
#define stdout 1
#define stderr 2
#define putc(c, f) bench_putc(c)
#define fprintf fprint
#define fputs(s, f) fprint(f, "%s", s)
#define cosf cos
#define sinf sin
#define sqrtf sqrt
#define fabsf fabs

typedef ulong size_t;

extern void *bench_malloc(ulong);
extern void bench_free(void*);
extern void *bench_calloc(ulong, ulong);
extern int bench_putc(int);
