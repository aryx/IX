/* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. */
/* mini-ml's runtime with the heap of mkkernel's kernels (mini-xv6,
 * mini-9pi): two halves of 4M words (32 MB each on the Pi 4) and a
 * value stack of 1 MB, for the boot's use. With the image they stay far
 * below the 256 MB where the processes' pages start (board.h's
 * HEAP_LIMIT). Not runtime.c beside it, the kernel's own C runtime.
 * TRACING: a panic says the raise's addresses (plan_debugger.md, stage
 * 6). The heap is the runtime's bss, sized when it is compiled: an
 * object of this file, one object of one source (plan_simpler_builds.md,
 * step 4).
 * old: mkkernel compiled runtime.c with -DMAXHEAP, -DSTACK and
 * -DTRACING */
#define MAXHEAP 4194304
#define STACK 131072
/* The kernel for a web page (mkkernel's WEB=1), because on an emulator
 * an instruction costs and memory does not: a young generation of 2M
 * words, 8 MB, where the Pi's is 256k (gc.c's MAXHEAP / 16), so fewer
 * minor collections, each copying about as much; and a half at its
 * whole size from the start, where the Pi's starts at 1 MB and doubles
 * after the collections that find it too full. The halves are this
 * image's arrays whatever their size in use, so it costs no memory.
 * The ocaml-light kernel's CAMLRUNPARAM s=2M,o=400 did the same. */
#ifdef WEB
#define YOUNG 2097152
#define HEAPSTART MAXHEAP
#endif
#define TRACING
#include "../../languages/ml/runtime/runtime.c"
