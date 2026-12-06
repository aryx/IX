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
| aes | 874 | 2181 | 2497 | 2476 | 3012 |
| binarytrees | 1025 | 1467 | 1333 | 668 | 8833 |
| chomp | 929 | 1508 | 1282 | 1078 | 1639 |
| fannkuch | 246 | 753 | 720 | 374 | 439 |
| fib | 74.5 | 165 | 146 | 155 | 218 |
| lists | 402 | 1381 | 1432 | 508 | 1057 |
| nsievebits | 67.4 | 183 | 178 | 127 | 4137 |
| nsieve | 120 | 330 | 358 | 135 | 155 |
| qsort | 305 | 516 | 514 | 380 | 1016 |
| sha1 | 466 | 792 | 1318 | 1055 | 944 |
| time over gcc-O3 (geometric mean) | 1.00 | 2.22 | 2.29 | 1.48 | 3.62 |

tiny-arm64's time includes the cost of the translation, about
1.7 arm64 instructions for each tiny-cpu instruction (see
TinyMachineArm64).

nsievebits is tiny-cc's outlier, 60 times gcc-O3. It divides and takes
remainders of unsigned numbers by its word size. tiny-machine has no
unsigned division, so each one is a call to udivmod.s.

binarytrees is 9 times gcc-O3 under tiny-cc. It mostly allocates and
frees nodes, through tiny.c's malloc and free, which tiny-cc compiles,
against glibc's for gcc (not measured apart).
