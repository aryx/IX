# Plan: tiny-ml erases the capabilities

The author (2026-12-08), when typed memory areas made tiny-kernel 7% to
9% slower: "I don't understand why it has a perf penalty; tiny-ml and
mini-ml already consider this argument empty, and types in ml do not
have runtime cost; they are erased, so why the 8%???", then: "if it
has a cost, tiny-ml should erase the cap to restore the performance".

**Status: done** (2026-12-08): the areas cost nothing (the ledger).
Left: mini-ml's erasure, polymorphic caps and local functions (What is
not done).

## Why there is a cost

A capability's type is erased, but the capability itself is a value,
passed as an argument like any other. tiny-ml passes it at every call,
and so does OCaml's native compiler (only inlining removes it there).
User programs pay a few instructions per system call, so the cost
doesn't show. The kernel's memory areas (plan_kernel_caps.md, C8) put
a cap and an area on every byte that KAudio mixes and KFS reads, where
the access itself is about five instructions.

Measured by tiny/tests/KernelSpeed_test.sh (kernel instructions,
tiny-machine -prof), with KRaw.peekb and KRaw.pokeb already made direct
externals:

| session | HEAD | with areas | change |
|---|---|---|---|
| grep | 41,393,861 | 45,235,666 | +9.2% |
| pipes | 63,447,706 | 67,985,117 | +7.1% |
| tetris | 121,509,973 | 131,153,782 | +7.9% |

The first version, with KRaw functions wrapping the externals, cost
29% on tetris: tiny-ml doesn't inline across units.

## What makes erasure possible

Every capability has the same value at run time, `()`. Kcap's `main`
gives `caps_ ()`, `%identity`, and TinyLibSystem's `main` calls `f ()`.
A parameter whose type is a capability therefore carries no
information. It can be left out of a call, and inside the function's
body its name can stand for the constant `()`, wherever the body still
needs it as a value (passed to a function that doesn't erase it, or
stored in a record).

## The design

1. **Object types become one type.** Today tiny-ml's parser reads
   `< Kcap.fs; .. >` as a fresh type variable ("any"), so the checker
   can't tell a cap from any other argument. It becomes one type
   constant, `<>`, as in mini-ml, where all object types are one. A
   type declared as an object (`type all = < >`, `type 'c area = < >`)
   is a name for `<>`. These names are stored qualified (KRaw.area),
   so that `'c KRaw.area` in another unit's .mli is found.
   `(< Kcap.fs; .. > as 'c)` makes `'c` that type too.
2. **Which parameters are erased.** A top-level function's parameter
   is erased when its type in the function's generalized type is `<>`.
   An external's parameter is erased when its declared type is `<>`.
   A polymorphic `'c` is not erased (KMachine.dev_get's): the call
   doesn't decide, the callee's type does, so definition and calls
   always agree. Local functions are not erased: a top-level function
   is enough for the kernel, and it keeps the change small.
3. **Two entries for a function with erased parameters.** Its label
   is the body, compiled with the parameters that remain; a direct call
   (a known function, enough arguments) evaluates only those. Its
   closure, for calls through a value (partial applications, a
   function passed as an argument), gets a small wrapper of the full
   arity that drops the erased arguments and calls the body. The
   closure's free variables are the same for both.
4. **The decision travels with the binding.** A known function's
   binding (Compile.binding) holds which parameters are erased. The
   .tmi interface marshals it, so the units compiled after it call it
   the same way, without deciding again.
5. **An erased argument that isn't a name or a constant** is still
   evaluated, for its effects, and its value dropped.
6. **An annotated parameter** (`(caps : < Kcap.fs; .. >)`) is a
   pattern, which Parser turns into a fresh parameter and a `let` of
   the pattern in the body. When the fresh parameter is erased, the
   `let` binds the name to `()` too, with no slot (Compile's bind).

tiny-ml's test (TinyML_test.sh, forgotten.ml against plain.ml) now
compares the functions' code without the closures and their wrappers
(`_w`): plain.ml, which has no caps, needs no wrapper, and tiny-lk
drops both when nothing uses them.

With areas declared `type 'c area = < >` in tiny's KRaw.ml, an area is
erased too, and KRaw's typed accesses become the machine's externals
themselves, declared with their caps and area first:

    external row_copy : < .. > -> 'c area -> int -> 'c area -> int -> int
      -> unit = "row_copy"

After erasure the call is `row_copy dst src n`, kdraw.s's. No function
of KRaw's is left around an external, and kruntime.c's `peekb_area`
variants are not needed. An area's address, which KMachine and KMemory
read through KRaw.base, becomes a named constant of KRaw's.

## What is not done

- **mini-ml.** It compiles ix's m-ix programs, not the kernel. Its
  capabilities cost what tiny-ml's did. The same design would apply
  there; it is left for when a measure shows a need.
- **Polymorphic caps** (`(_ : 'c) (d : 'c dev)`): not erased, as at
  HEAD.
- **Local functions:** not erased.

## Steps

1. The speed test, KernelSpeed_test.sh, recorded on HEAD (done).
2. tiny-ml: object types as `<>`, qualified forgotten names, the
   alias. Fix the programs that relied on objects being "any". Gate:
   tiny-ml's tests (TinyML_test.sh against OCaml) and make test
   (done).
3. tiny-ml: the erasure (Types records each top-level function's
   erased parameters; Compile's two entries; externals). Measure
   HEAD's kernel compiled by the new tiny-ml (done: within 0.5%, the
   kernel's own caps were few).
4. The areas on top: KRaw's externals with caps and areas. Measure
   against the recording; make test; the tiny-kernel sessions (done).
   Two sessions recorded again: paint, whose screen is taken a frame
   apart now that the programs' caps are erased too (the same screen
   on HEAD's kernel); tracedebug, whose recording predated
   interrupted() (ca95479f, the background shell's calls) and whose
   main has one parameter fewer in the debugger's frame.

## The ledger

| step | kernel instructions (grep / pipes / tetris) |
|---|---|
| HEAD | 41,393,861 / 63,447,706 / 121,509,973 |
| areas, no erasure | +9.2% / +7.1% / +7.9% |
| HEAD's kernel, erasure | -0.1% / +0.2% / -0.5% |
| areas, erasure | 0.0% / 0.0% / -0.4% |
