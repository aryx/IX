# Bugs and limits found in ocaml-light, from ix

mini-xv6 (`kernels/`, [`plans/plan_kernel.md`](../plan_kernel.md))
runs OCaml bare-metal on the Pi1 with ocaml-light (`~/ocaml-light`)
cross-compiled for arm (`kernels/ocaml-light.sh`: a clone configured
with `-target-arch arm`). What its first step found (2026-09-25), for
the author to decide. Each has a workaround in `kernels/steps/step1/`.

## 1. `-output-obj` calls the host's `ld -r` when cross-compiling (a bug)

**What**: `ocamlopt -output-obj` links the OCaml modules into one
object with the partial linker from `utils/config.ml`'s
`native_partial_linker`, which `configure` sets to `ld -r` whatever the
target. With `-target-arch arm` on an aarch64 host, that is the
aarch64 `ld`, which refuses the arm objects:

```
ld: /tmp/camlstartup0.o: error adding symbols: file in wrong format
```

**Fix**: `configure`'s `-target-arch` cases could set PARTIALLD to the
cross toolchain's (`arm-linux-gnueabihf-ld -r`, `aarch64-linux-gnu-ld
-r`, ...), as they set AS and NATIVECC.

**Workaround** (`kernels/steps/step1/Makefile`): an `ld` symbolic link to
`arm-linux-gnueabihf-ld`, first in PATH when calling ocamlopt.

## 2. The arm target is ARMv7 and VFPv3 only (a limit)

`configure`'s arm case compiles the runtime with `-march=armv7-a
-mfpu=vfpv3-d16 -mfloat-abi=hard` and assembles with the same. The
Pi1's ARM1176 is ARMv6KZ with VFPv2. The code ocaml-light's arm backend
emits, and `asmrun/arm.S`, use no ARMv7-only instruction (no movw/movt,
sdiv, ldrex, dmb; checked by grep, and the kernel runs on QEMU's and
mini-qemu's ARM1176), so the ARMv6 build is only a matter of flags:
`kernels/steps/step1/Makefile` compiles the runtime itself with
`-march=armv6kz -mfpu=vfp`. A `-target-arch armv6` (or an `-march`
option) would make it a supported target.

## 3. `List.init` is not tail recursive (a limit)

`List.init 100000 f` recurses 100,000 frames deep: on a Linux stack
(8MB) it works; on a kernel's (64KB here) it overflows. Today's OCaml's
`List.init` switches to a tail-recursive version above 10,000
elements. Worth doing the same, or saying so in `list.mli`.

## 4. A cross build takes Int64's C type from the host (a bug)

**What**: configured on an aarch64 host with `-target-arch arm`,
`config/m.h` says `#define ARCH_INT64_TYPE long`: `configure` probed
the *host's* compiler, where `long` has 64 bits; on the arm32 target it
has 32, so the runtime's `int64` operations there would be 32-bit ones
(found 2026-09-25, `kernels/xv6`: its Pi1 build uses no Int64 because of
it, the fault registers cross from C already formatted).

**Fix**: as for issue 1, the target's facts from the target: under
`-target-arch arm`, `long long` (or a probe compiled with the cross
compiler, `sizeof` read from its object, as autoconf does).

**Workaround**: none needed while the kernel avoids Int64 on the Pi1;
the Pi4's build (`-target-arch arm64` on this aarch64 host) is native
and right.

## 5. A stack argument breaks the ARM backend's frame descriptors (a bug)

**What** (found 2026-09-26, `kernels/9pi`: a kernel crash in the
collector): `asmcomp/arm/emit.mlp`'s `frame_size` rounds the whole frame
to 8, `stack_offset` included (the AAPCS alignment fix):

```
let size = !stack_offset + 4 * num_stack_slots.(0) + 8 * num_stack_slots.(1)
           + (if !contains_calls then 4 else 0) in
Misc.align size 8
```

That is right only if `stack_offset` is itself a multiple of 8, and
`asmcomp/arm/proc.ml`'s `calling_conventions` returns the outgoing
stack area unrounded (`(loc, !ofs)`). One argument on the stack (an
application of more than 8 arguments, whose closure call is
`caml_apply9`'s; a C call of more than 4) makes `stack_offset` 4, and
every call site recorded while it is pushed gets a descriptor 4 bytes
too big. In `kernels/9pi`'s `Usbdwc.chanio`, a `Printf.sprintf` of 8
format arguments:

```
sub   sp, sp, #4           @ the 9th argument on the stack
bl    caml_apply8          @ its descriptor: frame size 56
                           @ the frame: 48 (prologue) + 4 = 52
```

A minor collection during that call walks the stack off by a word: the
next "return address" is a saved sp, not in the frame table, and the
lookup's probe reaches an empty slot (a NULL descriptor dereferenced in
`oldify_local_roots`). Any program applying a function to more than 8
arguments (Printf with 8 or more, a record of 9 fields built by a
function...) can crash this way, depending on when the collector runs.

**Fix**: upstream OCaml's, in `calling_conventions`: `(loc, Misc.align
!ofs 8)` ("keep stack 8-aligned"), so that `Istackoffset` is always a
multiple of 8 and `frame_size`'s rounding stays exact. (The arm64
backend already has upstream's `Misc.align !ofs 16`.)

**Fixed** in ~/ocaml-light (f89595a9, 2026-10-26); until then a patch
in `kernels/ocaml-light-patches/`, applied by `kernels/ocaml-light.sh`
to its clone.

## 6. A nan in a structure is equal to itself (a difference with OCaml)

**What**: `let x = 0.0 /. 0.0 in x = x` is false, the floats compared
as floats; but `[x] = [x]` is true, where OCaml's is false:
`byterun/compare.c` begins with `if (v1 == v2) return 0`, for `=` as
for `compare`. OCaml keeps that shortcut for `compare` only (its
`total`), `=` looking into a value that may hold a nan. Found
2026-10-01, making mini-ml's `=` IEEE's (plan_ml_bootstrap.md, step
5e).

**What depends on it**: `test/boyer.ml`. Its terms are cyclic (a
head's lemmas name the head), and `List.mem x lst`, which is `a = x`
in ocaml-light's `list.ml`, ends only by that shortcut. OCaml's
`List.mem` is `compare a x = 0`, and so are `assoc`, `mem_assoc`,
`assoc_opt`: ix's stdlib (`lib_core/collections/List`) now has
OCaml's.

## 7. The stdlib ix took from it: what was missing or not OCaml's

Found 2026-10-01, compiling ix with mini-ml and ix's copy of the
stdlib (`lib_core/`, ocaml-light's f397c6bf), each fixed in the copy:

- `Bytes.of_string` and `to_string` are the identity (`bytes` is
  `string`): the bytes of a literal changed are the literal's. They
  copy now.
- `Float.mli` declares `infinity`, `nan`, `max_float`... and
  `Float.ml` has them in a comment (Pervasives had none); so a program
  naming `Float.infinity` fails at the link.
- `Printf` has no `%ld`, `%Ld` (commented out), no `%S`, `%C`.
- `Fun.protect`'s `~finally` is a positional argument (no labels).
- `Int64.min`, `max` (and Int32's) are OCaml's `min_int`, `max_int`.
- `Digest.file` asks the channel's length; OCaml's reads to the end.
- `print_endline` does not flush (OCaml's does): what is printed comes
  after what a child, or a write on the descriptor, prints later.
- No `flush_all`, no `Sys.sigbus` and the signals after it.
- `Bytes` has no `unsafe_set`, and its `get`, `set`, `unsafe_get` and
  `length` are functions calling String's, where String's are the
  primitives (found 2026-10-08, the kernels' written strings made
  bytes: `docs/plans/done/plan_kernel_ocaml4.md`; mini-9pi's pixels
  are set with it). The five are `external`s in
  ~/ocaml-light now (f89595a9, a patch of the kernels' before); the
  same in ix's copy (`lib_core/base/Bytes.ml`).

## 8. The stdlib ix took from it: what differs from OCaml's when a program runs

Found 2026-10-02, running ix's programs compiled by mini-ml with ix's
copy of the stdlib, each by a wrong output; fixed in the copy, with a
test (`languages/ml/tests/modern/stdlib.ml`, `formats.ml`):

- **`List.concat_map f` and `List.init n f` call f on the last element
  first**: `f a @ concat_map f l` and `f i :: init_aux ...` compute
  their right side first. OCaml's call f in the list's order. mini-ld's
  `rewrite` keeps the current function's frame in a reference while
  `concat_map` goes through the instructions: a RETURN took the next
  function's frame, and the executable was wrong.
- **`Printf.sprintf fmt` applied to some arguments can't be used
  twice**: the text before the first `%` is written when the format is
  applied, into a buffer of that application, so `List.map
  (Printf.sprintf "R%d") [4; 5]` is `["R4"; "5"]`. mini-cc printed
  `MOVM.U [R4,5]`. ix's Printf now keeps a format's pieces and writes
  them when the last argument comes, as OCaml's: `printf "a%d"`
  without its argument writes nothing either.

## 9. `Hashtbl.replace` never grows the table, and recurses down a bucket (a bug)

**What**: `stdlib/hashtbl.ml`'s `replace` has its resize in a `TODO`
comment (`h.size <- succ h.size; if h.size > ... then resize`), and
its `replace_bucket` is a call per binding of the bucket, raising
`Not_found` at the end for a new key. A table filled by `replace`
keeps its first number of buckets, and each new key costs a call per
binding already in its bucket. lib_core's copy had the same `TODO`
(bugs/ix.md, 2026-10-09: fixed there for mini-ml's programs);
ocaml-light's own, which the kernels by ocaml-light link, still has it.

**Found** 2026-10-22, mini-9pi's copy on write at fork (Fault): a table
of the pages several processes hold, `Hashtbl.create 1024` then
`replace` at each page given or taken; mini-page's four helpers made it
tens of thousands of pages. `replace_bucket` went more than 1,024
calls deep, past a process's kernel stack (runtime.c's `KSTACK`, 16
KB) into its neighbour's, and the next collection stopped the kernel
(`kernel fault: in the kernel, data abort, lr ... far 00000000`, in
`do_local_roots`: a return address not in the frame table). Found by
gdb on QEMU: at the fault, slots 4 to 7 of `kstacks` used to their
first byte, and one of them full of `Hashtbl.replace_bucket`'s return
address.

**Fix**: `replace` as OCaml's: count the bindings, resize as `add`
does; `replace_bucket` and `remove_bucket` by a loop or a tail call.

**Workaround** (`kernels/9pi/memory/Fault.ml`'s `set`): `remove` then
`add`, which resizes.

## 10. A program dies or not by its argv[0]'s length (a bug, arm64)

**What**: bench/interp.ml as it was on 2026-12-05 (a stack machine's
loop, then an expression tree evaluated and simplified, then
`Printf.printf "%d\n"`), compiled by ocaml-light's arm64 ocamlopt,
prints 43389724 or dies of a segmentation fault after about 1.2 s,
by the length of its argv[0]. Started by `exec -a` with names of 1 to
160 zeros: 1 to 47 run right, 48 to 71 crash, 72 to 95 run right, 96
to 119 crash, 120 to 159 run right, 160 crashes. Bands of 24 and more:
the initial stack's layout, which argv[0] moves, not the name itself.
The same program by ocaml-light's ocamlc, by OCaml 5's ocamlopt or by
mini-ml runs right whatever its argv[0]. Either half of the main
alone, with the Printf, runs right; so does the whole with
`print_int` in place of the Printf. Probably a read of a stack slot
never written, or a frame's alignment, that one layout shows; not
investigated further.

**Reproduction**: [`ocaml_light_argv0.ml`](ocaml_light_argv0.ml), its
header has the commands.

**Found** 2026-12-05 by `languages/ml/tests/speed.sh`, which runs each
program by its absolute path (59 characters in the scratchpad): every
run crashed, and since ocaml-light's ocamlopt was the reference, the
other compilers' right outputs were marked as differing. A pipe, a
file or /dev/null as stdout makes no difference.

**Workaround**: bench/interp.ml prints with `print_int` (for tiny-ml,
which has no Printf), and no longer shows it.

## Not ocaml-light's, found on the way

- **Ubuntu's armhf libgcc is Thumb-2 for ARMv7**: an ARMv6 cannot run
  its division routines (`blx __udivsi3` switches to Thumb). Linking a
  kernel for the Pi1 needs other ones: `kernels/steps/step1/libc.c` has them
  (the ABI's `__aeabi_*`, and the older `__divsi3`, `__modsi3` that
  ocaml-light's arm backend calls for `/` and `mod`).
- Number literals with `_` (`100_000`) are not accepted: OCaml 1.07's
  lexer. Not a bug; a difference to know when porting code.
- **GCC vectorizes the runtime's C for arm64** (Advanced SIMD `movi`,
  `ldr q`): mini-qemu's arm64 does the scalar floating point only, so
  `kernels/xv6`'s Pi4 build compiles the runtime with
  `-fno-tree-vectorize`.
- A string's `"\xHH"` is not an escape: OCaml 1.07's lexer has
  `"\ddd"` only, and keeps `\`, `x` and the two digits as four
  characters, with no message. Not a bug; a difference that cost an
  hour (2026-10-06: kernels/9pi/buses/lib_usb's `Hid`, shared with a
  program compiled by OCaml 4.14 and mini-ml: `"\xe0"` right there,
  wrong in the kernel; docs/notes/notes_debugging_techniques.md, section
  14). A byte in code for the kernel: `String.make 1 (Char.chr 0xe0)`,
  or `"\224"`. Also absent there: `String.iter`,
  `String.get_utf_8_uchar`.
