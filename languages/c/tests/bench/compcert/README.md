# CompCert's benchmarks

Ten of the C benchmarks of CompCert's test suite (INRIA's; now
https://github.com/AbsInt/CompCert-small-tests), most of them from
the Computer Language Shootout. They were copied from goken's
benchs/compcert/, with goken's comments in aes.c and nsievebits.c.
Their .out files are its Results/.

`../../speed.sh` times them under gcc -O3 and -O0, mini-cc (compat's
code, and -O3's), and tiny-cc translated to arm64 by tiny-arm64. It
prints a table and each compiler's mean against gcc -O3, as
languages/ml/tests/speed.sh does for the ML compilers.

These are the ten that use no floating point: tiny-cc has none.
They are aes, binarytrees, chomp, fannkuch, fib, lists, nsieve,
nsievebits, qsort and sha1. goken has fourteen more that do use it.

## What each compiler is given

The sources are the same for all three. What changes is what stands in
for `#include <stdio.h>` and the rest:

- gcc: glibc's own headers.
- mini-cc: `mini.h`, goken's libc (Plan 9's: `print` for `printf`),
  and `mini.c`. goken's malloc never frees (port/minimal_malloc.c),
  and binarytrees, which frees its trees, ran out of its 64 MB.
  `mini.c` has an allocator that gives freed blocks back.
- tiny-cc: `tiny.h` and `tiny.c`, over tiny/runtime/c's libc. tiny.c
  has printf with a width, putchar, puts, memcpy, memcmp, qsort and
  rand, and the same allocator as mini.c, its heap after the program.
  The program goes through the host's cpp first, because tiny-cc's
  preprocessor has no `#ifdef` and no macros with arguments.

## What was changed, and why

As in ../../../ml/tests/bench/, the copies are changed only where a
compiler refuses them for a reason that is not what the program
measures. The original is kept beside each changed file, as `X.c.orig`.

| change | file | for tiny-cc, which has |
|---|---|---|
| `pow(2, n)` made `1 << n` | binarytrees | no floating point |
| the byte order's `union`, made `*(unsigned char *) &u` | sha1 | no union |

Two bugs of tiny-cc were fixed instead of changing the programs.
Hexadecimal escapes were missing (aes.c's keys), and a local read
through a cast to a byte gave all of it (sha1.c).
docs/plans/bugs/ix.md has both.

## Times (2026-12-06)

Milliseconds, the best of 5, on this arm64 Linux machine (an Ampere
Altra), with the default arguments; other sessions were using the
machine (nsieve's gcc-O3 time moved between 107 and 181 ms over runs).

| ms | gcc-O3 | gcc-O0 | mini-cc | mini-cc-O3 | tiny-arm64 |
|---|---:|---:|---:|---:|---:|
| aes | 872 | 2191 | 2499 | 2467 | 3007 |
| binarytrees | 1026 | 1465 | 1330 | 663 | 1308 |
| chomp | 932 | 1499 | 1266 | 1056 | 1501 |
| fannkuch | 242 | 743 | 718 | 369 | 422 |
| fib | 69.4 | 157 | 124 | 145 | 208 |
| lists | 387 | 1450 | 1414 | 510 | 1045 |
| nsievebits | 77.5 | 193 | 189 | 126 | 113 |
| nsieve | 107 | 223 | 244 | 130 | 126 |
| qsort | 307 | 502 | 515 | 379 | 883 |
| sha1 | 465 | 793 | 1326 | 1065 | 932 |
| time over gcc-O3 (geometric mean) | 1.00 | 2.16 | 2.20 | 1.47 | 1.99 |

tiny-arm64's time includes the cost of the translation, about
1.7 arm64 instructions for each tiny-cpu instruction (see
TinyMachineArm64).

Before tiny-cc made an unsigned / or % by a power of two a shift or
an and (Machine.immediate), each was a call to udivmod.s, as
tiny-machine has no unsigned division. tiny-arm64 was then 3.62 times
gcc-O3: nsievebits (i / 32, i % 32) took 4137 ms, 60 times gcc-O3,
and binarytrees 8833 ms, its time in tiny.c's malloc and free, which
index their lists by n / 8.
