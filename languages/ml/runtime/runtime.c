/* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. */
/* mini-ml's runtime (plan_ml.md, decision 5; the tutorial's section
 * 11), in C for mini-cc and goken's libc, on arm and arm64: the
 * allocator and Cheney's copying collector (with a young generation:
 * gc.c), the primitives the stdlib names, the channels, the uncaught
 * exception, and main. No assembly: the code mini-ml generates calls
 * ml_alloc and the others with 5c's and 7c's convention, and main calls
 * ml_start (the start object's, which has ml_modify, the write
 * barrier, in assembly too).
 *
 * A value is a word: an integer n as 2n+1, or the address of a block's
 * first field, the block's header the word before it (its size in
 * words << 10, its tag in the low byte: 247 a closure, 252 a string,
 * 253 a float, whose fields hold no value). The roots: the value
 * stack, from its base to ml_vsp (the ML code stores its top there
 * before calling C), and the units' globals (ml_units, the start
 * object's table of each unit's). A C function that allocates pushes
 * its values on the value stack first, and reads them back: the
 * collector moves them. A static block (a string, a closure, an
 * exception) is outside the heap, and the collector leaves it.
 *
 * ocaml-light's names are kept (format_int, make_vect, caml_flush...),
 * and its behavior on arm64, the contract, but where OCaml's is safer:
 * stdout's buffer is 4096 bytes, flushed by flush, at exit, and before
 * an uncaught exception is said (exceptions.c; ocaml-light lost it);
 * an index out of bounds raises Invalid_argument, as OCaml's (a fatal
 * error in ocaml-light). Floats are for phase 7: their primitives here
 * fail when called. */

#include "mlvalues.h"
#include "memory.h"

#ifdef plan9
/* Plan 9's status is a string: none for 0, else the number's digits
 * (as rc's exit 3; the libc's exit says "error" for all) */
static void
exit_status(int n)
{
	char buf[16];

	if(n == 0)
		exits(nil);
	snprint(buf, sizeof buf, "%d", n);
	exits(buf);
}
#define exit exit_status
#endif

extern void ml_start(value*);
extern void ml_raise_c(value);
extern value ml_callback(value, value);
#ifndef __GNUC__
extern double ml_fsqrt(double);
#endif
extern value ml_units[];

/* the value stack's top while C runs: the ML code keeps it in a
 * register (R10 on arm, R26 on arm64), stores it here before each call
 * of C and loads it back after, so this C may change it (a push, a
 * thread's switch) and may use that register as any other (the
 * conventions between ML and C: mini-ml's Emit) */
value *ml_vsp;
void *ml_handler;
/* for a trace (exceptions.c): whether ml_raise is to keep the top of
 * the machine's stack, its words at the last raise, and how many of
 * the 64 it did not have */
value ml_tracing;
value ml_raise_words[64];
value ml_raise_left;
/* and on arm where its walk starts (frames.c): the raise's address (8
 * after it), the stack pointer, the link register, the handler's stack
 * pointer */
uvalue ml_raise_pc, ml_raise_sp, ml_raise_lr, ml_raise_top;

void failwith(char*);
static void raise_with(value*, char*);
static void raise_const(value*);

static void
fatal(char *msg)
{
	write(2, msg, strlen(msg));
	exit(2);
}

static void
unsupported(char *what)
{
	write(2, "mini-ml: ", 9);
	write(2, what, strlen(what));
	fatal(": not in the runtime yet\n");
}

/* The runtime's parts, a file each, in this order: a part may use what
 * is before it. One C file for the compiler all the same (the static
 * functions and the heap's size, a -D, are the whole runtime's). */
#include "gc.c"          /* the heap: two halves, Cheney's collector, a young generation */
#include "strings.c"     /* strings and bytes */
#include "frames.c"      /* a raise's frames, named by the program's own table */
#include "typed.c"       /* an exception's arguments by their types */
#include "exceptions.c"  /* the predefined exceptions, raising from C, the uncaught one */
#include "compare.c"     /* compare and hash */
#include "arrays.c"      /* arrays, Obj, Callback */
#include "io.c"          /* the channels */
#include "sys.c"         /* Sys: files, the arguments, commands, signals */
#include "floats.c"      /* floats */
#include "ints.c"        /* Int32 and Int64 */
#include "bigarray.c"    /* Bigarray: bytes past a block's largest size */
#include "md5.c"         /* Digest: MD5 */
#include "source.c"      /* a trace's line of code, from /src */
#include "unix.c"        /* Unix: a system call by its number */
#include "marshal.c"     /* Marshal: a value as bytes, and back, in C */

/*****************************************************************************/
/* Not yet: the others below */
/*****************************************************************************/


/* the stdlib's other externals, which a unit's closure of its externals
 * names (Lower's Iexternal): each fails when called. The list is the
 * stdlib's non-% primitives this file doesn't define (the
 * floats' functions, Gc, and some of Sys) */
/* by Linux's numbers: chdir, and clock_gettime of the process's
 * processor time (the clock 2), its seconds and nanoseconds a word each */
value
sys_chdir(value name)
{
#ifdef plan9
	if(chdir((char*)Bytes(name)) < 0)
#else
	if(ux(W == 8 ? 49 : 12, (value)Bytes(name), 0, 0, 0, 0, 0) < 0)
#endif
		raise_with(caml_exn_Sys_error, (char*)Bytes(name));
	return Val_unit;
}

value
sys_time(value unit)
{
	value t[2];

#ifdef plan9
	/* Plan 9's /dev/cputime: the process's milliseconds in its own
	 * code, then in the kernel's (two of six numbers of 12 bytes);
	 * 0 where the file is not */
	char buf[64];
	int fd, n;

	t[0] = t[1] = 0;
	fd = open("/dev/cputime", OREAD);
	if(fd >= 0){
		n = read(fd, buf, sizeof buf - 1);
		close(fd);
		if(n > 12){
			buf[n] = 0;
			n = atoi(buf) + atoi(buf + 12);
			t[0] = n / 1000;
			t[1] = (n % 1000) * 1000000;
		}
	}
#else
	ux(W == 8 ? 113 : 263, 2, (value)t, 0, 0, 0, 0);
#endif
	return copy_double(t[0] + t[1] / 1e9);
}

/* (old: Printexc.get_backtrace called this; now ml_raise_trace, exceptions.c) */
value caml_get_exception_backtrace(void) { unsupported("caml_get_exception_backtrace"); return 0; }

/*****************************************************************************/
/* main */
/*****************************************************************************/

void
main(int ac, char *av[])
{
	char *s;

	machine_top = (char*)&s;
	argc = ac;
	argv = av;
	init_exceptions();
	caml_atom0[0] = 0;
	size = HEAPSTART;
#ifdef plan9
	ml_tracing = 1;
#else
#ifdef TRACING
	/* (a kernel's, mkkernel's: its panics say the raise's addresses,
	 * plan_debugger.md's stage 6) */
	ml_tracing = 1;
#else
	ml_tracing = getenv("ML_TRACE") != nil;
#endif
#endif
	s = getenv("ML_HEAP");
	if(s != nil)
		size = atoi(s);
	if(size < 16)
		size = 16;
	if(size > MAXHEAP)
		size = MAXHEAP;
	from = space0;
	other = space1;
	ml_hp = from;
	ml_limit = from + size;
	/* the young generation (gc.c), unless ML_YOUNG=0 or gcc's C */
#ifdef __GNUC__
	young_words = 0;
#else
	young_words = YOUNG;
#endif
#ifndef plan9
	s = getenv("ML_YOUNG");
	if(s != nil && atoi(s) < young_words)
		young_words = atoi(s);
#endif
	/* (a block of 16 fields always young: Emit's fresh) */
	if(young_words > 0 && young_words < 256)
		young_words = 256;
	if(young_words > 0){
		old_hp = from;
		ml_young_lo = young;
		ml_young_hi = young + young_words;
		young_empty();
	}
	ml_vsp = vstack;
	ml_stack(0, vstack);
	push(ml_string("index out of bounds"));
	bound_exn = ml_alloc(2, 0);
	Field(bound_exn, 0) = (value)(caml_exn_Invalid_argument + 1);
	Field(bound_exn, 1) = pop();
	ml_start(vstack);
	exit(0);
}
