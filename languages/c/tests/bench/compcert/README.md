# CompCert's benchmarks

22 of the C benchmarks of CompCert's test suite (INRIA's; now
https://github.com/AbsInt/CompCert-small-tests), most of them from
the Computer Language Shootout. They were copied from goken's
benchs/compcert/, with goken's comments (aes.c, bisect.c,
nsievebits.c, sha3.c, vmach.c). Their .out files are its Results/.

`../../speed.sh` times them under gcc -O3 and -O0, mini-cc (compat's
code, and -O3's), and tiny-cc translated to arm64 by tiny-arm64. It
prints a table and each compiler's mean against gcc -O3, as
languages/ml/tests/speed.sh does for the ML compilers.

tiny-cc builds the ten that use neither floating point nor long long:
aes, binarytrees, chomp, fannkuch, fib, lists, nsieve, nsievebits,
qsort and sha1. The twelve others are for gcc and mini-cc: almabench,
bisect, fft, fftsp, fftw, integr, mandelbrot, nbody, perlin and
spectral (floating point), sha3 and vmach (64-bit integers).

Two of goken's are left out. knucleotide reads its input by C's FILE
functions (fopen, fgets), which goken's libc does not have.
siphash24's typedef of u64 is commented out in goken's copy (Plan 9's
u.h has one), so gcc refuses it as it is.

## What each compiler is given

The sources are the same for all three. What changes is what stands in
for `#include <stdio.h>` and the rest:

- gcc: glibc's own headers, and `-fgnu89-inline` (spectral's inline
  function, which -O0 does not inline, has no other definition).
- mini-cc: `mini.h`, goken's libc (Plan 9's: `print` for `printf`),
  and `mini.c`. goken's malloc never frees (port/minimal_malloc.c),
  and binarytrees, which frees its trees, ran out of its 64 MB.
  `mini.c` has an allocator that gives freed blocks back. mini.h also
  gives what Plan 9's libc lacks: `size_t`, `cosf` and the other float
  names as the double functions, `fprintf` to stderr as `fprint`, and
  `putc` to stdout (mandelbrot's bytes) as mini.c's buffer, written
  when the program's main returns to mini.c's.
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

Three bugs were fixed instead of changing the programs. tiny-cc's
hexadecimal escapes were missing (aes.c's keys), and a local read
through a cast to a byte gave all of it (sha1.c). mini-cc -O3 lost a
local array's initializer past its first element (fftw.c's).
docs/plans/bugs/ix.md has all three.

## Times (2026-12-06)

Milliseconds, the best of 5, on this arm64 Linux machine (an Ampere
Altra), with the default arguments; other sessions were using the
machine (nsieve's gcc-O3 time moved between 107 and 181 ms over runs).
gcc-O0's spectral is from a second run, once speed.sh gave gcc
-fgnu89-inline.

| ms | gcc-O3 | gcc-O0 | mini-cc | mini-cc-O3 | tiny-arm64 |
|---|---:|---:|---:|---:|---:|
| aes | 869 | 2189 | 2502 | 2475 | 3006 |
| almabench | 268 | 415 | 644 | 629 | |
| binarytrees | 1025 | 1460 | 1305 | 653 | 1306 |
| bisect | 4069 | 5705 | 6163 | 4237 | |
| chomp | 926 | 1475 | 1260 | 1052 | 1487 |
| fannkuch | 242 | 732 | 729 | 379 | 422 |
| fft | 56.6 | 92.3 | 112 | 85.2 | |
| fftsp | 9.2 | 9.6 | 8.9 | 8.8 | |
| fftw | 654 | 7109 | 7124 | 2310 | |
| fib | 69.1 | 147 | 123 | 138 | 208 |
| integr | 18.7 | 54.9 | 58.9 | 59.9 | |
| lists | 376 | 1408 | 1403 | 515 | 1043 |
| mandelbrot | 884 | 2133 | 2293 | 1083 | |
| nbody | 2429 | 11064 | 26809 | 21077 | |
| nsievebits | 79.4 | 193 | 192 | 130 | 101 |
| nsieve | 108 | 225 | 241 | 119 | 128 |
| perlin | 1347 | 9687 | 13343 | 12939 | |
| qsort | 308 | 511 | 512 | 383 | 883 |
| sha1 | 475 | 793 | 1324 | 1053 | 943 |
| sha3 | 737 | 7964 | 8327 | 5058 | |
| spectral | 592 | 2055 | 1897 | 2598 | |
| vmach | 3305 | 11441 | 11218 | 8130 | |
| time over gcc-O3, all 22 (tiny-cc: its 10) | 1.00 | 2.66 | 2.95 | 2.11 | 1.97 |
| time over gcc-O3, tiny-cc's 10 | 1.00 | 2.13 | 2.19 | 1.46 | 1.97 |

On the twelve that tiny-cc does not build, mini-cc -O3 is furthest
from gcc where the time is floating point: nbody (8.7 times gcc -O3)
and perlin (9.6), where even its compat code is slower than gcc -O0.
sha3's 64-bit integers are 6.9 times. -O3 loses to compat's code on
spectral (2598 against 1897 ms), and a little on fib (138 against
123) and integr (59.9 against 58.9).

tiny-arm64's time includes the cost of the translation, about
1.7 arm64 instructions for each tiny-cpu instruction (see
TinyMachineArm64).

Before tiny-cc made an unsigned / or % by a power of two a shift or
an and (Machine.immediate), each was a call to udivmod.s, as
tiny-machine has no unsigned division. tiny-arm64 was then 3.62 times
gcc-O3: nsievebits (i / 32, i % 32) took 4137 ms, 60 times gcc-O3,
and binarytrees 8833 ms, its time in tiny.c's malloc and free, which
index their lists by n / 8.
