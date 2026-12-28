# Is u-ML the right language for u-IX?

An analysis written while the question was discussed (2026-12-08); the
author asked to keep it. ix's own `docs/notes/notes_language_choice.md`
(2026-10-07) asked the same question for ix as a whole and answered:
stay with ML. This note asks it again for u-IX, whose needs are not
ix's: one address space, no MMU, everything in one language, and a
budget of about 7,000 lines in which the compiler is the largest part.

The author: "but before are we sure a micro-ML would be the right
language for micro-IX like OS?", then, on the analysis: "regarding
typechecking, we could also change slightly things in micro-ML, like
imposing signatures for every toplevel entities, which maybe can
simplify some typechecking code? (and still remain valid OCaml code)",
and: "but we could change a few things here and there to make our life
easier".

The answer: **yes, u-ML, with signatures written for every toplevel
definition**. That is decided by the readers and by safety. Two risks
remain, and stage 1's trial (at the end) tests them with code.

## 1. What u-IX asks of its language

1. **A small compiler.** It is the largest single part: 1,700 of the
   about 6,350 lines of the plan's budget.
2. **Low-level code.** The collector, the loader and the drivers are
   written in it.
3. **Safety.** With one address space and no MMU, the language is the
   only protection, and a bug in one module can break all of them.
4. **Interactive use.** The toplevel is the shell, and it also stands
   in for the debugger.
5. **Short code** for the compiler itself, the parsers and the document
   model.
6. **Readers** who come from t-IX and m-IX.

## 2. How ML does

- **Strong on 3, 5 and 6.** Variants and `match` make compilers,
  parsers and documents short. The types matter more than in t-IX,
  because here nothing else protects memory. And every reader of ix
  knows OCaml.
- **Weak on 1.** Type inference, the compilation of `match`, and
  closures make an ML compiler bigger than a Lisp's. A Scheme compiler
  fits in about 800 to 1,000 lines: it has almost no parser and no
  types.
- **Weak on 2.** A collector in ML is `Mem.peek` and `Mem.poke` on
  untyped words: ML used as C, with no help from its types. Oberon (its
  `SYSTEM` module), Lisp and Forth do no better, but ML gains nothing
  there either. ix's note lists ML's other weak side, 31-bit integers:
  a word of 32 bits does not fit in an `int`.
- **Fine on 4.** OCaml's toplevel shows a typed toplevel works.
  Printing any value needs its type, and loading a module needs its
  compiled interface: two small costs, which Lisp and Smalltalk do not
  pay.

## 3. The alternatives

| language | compiler | for | against |
|---|---:|---|---|
| u-ML | about 1,700 | readers, short code, types as protection | the biggest compiler |
| Scheme or Lisp (STEPS' Maru) | about 900 | a small compiler, a live system, macros | no types in a system with no other protection; foreign to ix's readers |
| Oberon-like | about 3,000 | done once already at this size | more verbose, no variants, and Oberon again |
| Smalltalk | a small parser, a bigger VM | the most live system | an image instead of files; far from ix |
| Forth | a few hundred | tiny, close to the machine | unreadable, not in ix's spirit |

## 4. A middle path considered: no type checker in u-IX

Every u-ML file is also OCaml, so OCaml on the host already checks
the types of all of u-IX's sources. u-IX's own compiler could check
none, and save about 450 lines: a constructor's tag comes from its
type's declaration, a field's offset from its record's declaration
(the last one defined winning, as in OCaml), and `compare` works on
the uniform representation.

Not taken, for now: what is typed at u-IX's toplevel would go
unchecked, in a system where the types are the only protection, and
once u-IX builds itself its checking would live outside it. The idea
of a whole system that stands on its own would be broken.

## 5. Making the checker smaller instead

The author's idea: impose a signature on every toplevel definition.
It is still valid OCaml, and ix's rules already want those signatures
in the `.ml` (annotations stay in `.ml`; types say it):

    let map (f : 'a -> 'b) (l : 'a list) : 'b list = ...
    let count : int ref = ref 0

What it simplifies, in what a checker of the Hindley-Milner kind does:

- **No generalization.** A toplevel definition's type is read, not
  inferred, so no variable needs to be generalized at a `let`; and the
  local `let`s can be monomorphic (OCaml accepts a program that does
  not use their polymorphism). The levels, or the scan of the
  environment that a generalization needs, go.
- **No weak type variables.** `let count : int ref = ref 0` has its
  type written. The value restriction itself is still needed: until
  2026-12-22 micro-ml did not have it, and took `let r : 'a list ref =
  ref []`, which could be given ints and read as strings. It is now a
  check of the signature: a value that is computed has no variable in
  its type.
- **Recursion and its order.** Every function's type is known before
  any body is checked, so a `let rec ... and ...` group, and a function
  used above its definition in the `.ml`'s order of checking, need no
  special case.
- **The `.mli` against the `.ml`**: a comparison of two written types,
  equal up to the names of the type variables, instead of a check that
  an inferred type is an instance of the declared one.
- **The type variables of a signature are rigid.** `'a` means "any",
  as in a `.mli`. OCaml reads it as a variable to unify, so it accepts
  more programs than u-ML; every program u-ML accepts, OCaml accepts.
- **Fields and constructors** are found from the type that the
  annotations make known (the record of `frame.frm_buffer` from
  `frame`'s type), as ix's rule for record access already wants. If the
  type is not known at that point, the error says what to annotate,
  instead of the checker guessing by the field's name.

What it does not remove: **unification stays.** It is needed inside
the bodies (`fun x -> ...` passed to `List.map`, `[]`, `ref []`), to
instantiate a polymorphic function at its call, and for the
expressions typed at the toplevel, which nobody annotates. So the
saving is the generalization and its machinery, not the unifier:
perhaps 100 to 150 of the checker's about 450 lines. Stage 3 measures
it.

## 6. Other small changes that make the compiler's life easier

All of them are restrictions: u-ML accepts less than OCaml does, and
what it accepts stays OCaml. A change that leaves OCaml (a new keyword,
another meaning for a construct) loses the host's check and every
reader's knowledge, so it needs a large saving to be worth it; none is
proposed yet.

| restriction | what it saves |
|---|---|
| a signature on every toplevel definition (section 5) | generalization, the weak type variables, ordering of recursion |
| local `let`s monomorphic | the same, inside functions |
| `let rec` only for functions | recursive values and their compilation |
| a record's fields and a type's constructors unique within a module | the ambiguity rules that OCaml's type-directed disambiguation needs |
| `open` only for `Common` | a name's lookup in opened modules |
| ints only, no floats | a second number type, its boxing and its operators |
| no or-patterns that bind names, no `as` inside a pattern | the hardest cases of the `match` compiler |
| no check that a `match` covers every case (plan's decision 4) | about 150 lines; a missing case fails at run time |
| an exception carries at most one argument | the exceptions are variants of one type, compiled as the others |

Two choices of implementation, not of language, also simplify the
compiler:
- **A function called one argument at a time**, a function of two
  being one that returns a closure, when the compiler does not know
  which function it calls. Partial application then needs nothing. A
  known function given all its arguments is called at once: without
  this, 95% of the blocks allocated by u-IX's boot were such closures,
  and it took 2.5 times as long.
- **Evaluation order left to right** (ix's rule: the order is
  unspecified, and code must not depend on it).

## 7. The two risks, and stage 1's trial

The analysis leaves two risks that judgement cannot settle:
1. **ML used as C** in the collector, the loader and the drivers may
   read badly.
2. **A typed toplevel as the shell** may be clumsy: a command needs the
   capabilities it uses, and modules without functors have no way to
   receive them at their initialization.

So stage 1 starts with a trial, before the grammar: about 100 lines
each of the three hardest kinds of code, written in u-ML with every
toplevel definition annotated, compiled by OCaml and by tiny-ml:

- a mark-and-sweep collector over `Mem`;
- a disk driver with a cache of sectors, behind a capability;
- a command that opens a text in a viewer, typed at the toplevel.

The code was in `micro/trial/`. What it found is below. It was
removed on 2026-12-09, after commit `c0d716d07`, which still has it:
by then `micro/kernel/` and `micro/ui/` had grown from it, with a
copying collector in place of its mark-and-sweep, and its checks
tested code that u-IX no longer ran.

## 8. What the trial found (2026-12-08)

The code was in `micro/trial/`, 804 lines with the stand-ins and the
test: Heap (the collector, 190 lines and its 59-line `.mli`), Disk
(the driver, 78 and 30), Edit (the commands, 26 and 21), Mem and
Device as the host plays them, and small stand-ins for Files, Texts
and Viewers. `dune test micro` ran Trial_test's 14 checks on the host;
`micro/trial/tiny_ml_check.sh` compiled the same files by tiny-ml and
ran the checks under tiny-cpu, a 32-bit machine with 31-bit ints. All
14 passed under both.

**Neither risk reopens the choice of language.**

**Risk 1, ML used as C: it reads like Oberon's Kernel, no worse.**
Heap.ml is refs, `while` loops and `Mem.peek`/`Mem.poke` on ints: no
variant, no `match`, and the types say nothing about which int is an
address, a header or a value. Mark and sweep with a mark stack that
may overflow, a free list with splitting and joining, fit in 190
lines. What it taught:

- **31-bit ints work for the collector.** `Mem.peek` gives a word's
  low 31 bits; an address under 1 GiB, a header of 30 bits, and bit 0
  of a value are all the collector needs. Checked under tiny-cpu,
  whose ints have 31 bits. But a whole 32-bit word (an instruction for
  the loader, a pixel) has to go byte by byte: stage 2 decides whether
  the machine helps (a copy instruction, or 16-bit halves).
- **Copying through Mem is a call per byte.** Disk copies a sector
  between its buffer and a `bytes` 512 times. Stage 2: a block copy
  instruction (`Mem.blit`), which also serves the loader and the
  screen.
- **The collector's own globals need memory before the heap exists.**
  Heap's toplevel refs are allocated by the boot, outside the heap,
  and never collected. Stage 4: the kernel's modules' toplevel data is
  static, placed by the loader, not allocated.
- **The stack's scan must not meet stale words.** A frame's slot
  never written may hold an old address into a block since freed and
  joined into a bigger one. Stage 3: the compiler clears a frame's
  slots on entry (or keeps a map of the live ones).
- **Code outside the heap** makes a closure's code address need no
  special case, at the price that code is never collected: a module,
  once loaded, stays.
- **Type abbreviations for documentation.** `type addr = int`,
  `type header = int`: OCaml's abbreviations are transparent, cost
  nothing, and would tell the reader of `take (prev : addr) (b : addr)
  (n : int) (tag : int) : addr` which int is which. To adopt when the
  kernel is written for real.

**Risk 2, the typed toplevel: it works and reads well.** A command is
a function whose first argument is the environment, `Edit.search env
"word"`, and returns a value that the toplevel prints with its type:
the commands print nothing and are 26 lines. Env.mli explains why the
capabilities are an argument: a module without functors cannot receive
them at its initialization, and a global would hand them to every
module. A driver takes its capability and does nothing with it,
`(_ : Cap.disk)`; the protection is that a caller without one cannot
call. It reads oddly at first, and the comment of Disk.mli says why.

**The signature on every toplevel definition** (section 5) was easy to
write and reads well; it is noisy only where every argument is an int,
which the abbreviations above fix.

**What tiny-ml showed** (each a limit of tiny-ml, not of OCaml):
- Two records with the same fields in different modules (`Cap.all` and
  `Env.t`, `disk` and `screen`) are refused in one program, "several
  records have the fields disk, screen: say which", even under the
  annotation `let env : Env.t = ...`: tiny-ml's checker drops a type
  annotation (TinyML/Types.ml, `Tree.Annot (e, _) -> infer env e`).
  Merged into one record, `Env.t`. u-ML's checker must do what
  section 5 says: find the record from the annotation.
- The 31-bit constants `0x7fffffff` and `0x80000000` are refused ("an
  integer beyond 31 bits"), in the host's Mem.ml: rewritten with no
  constant over 31 bits. u-IX's own code meets the same limit, which
  is the point of the trial.
- TinyLibCore lacks a few of OCaml's names: `Bytes.t` (so `x :
  Bytes.t` fails where `x : bytes` passes), `Out_of_memory`,
  `Bytes.fill`. The trial wrote around them (`bytes`, its own
  `Heap.Full`, a loop). To take back to t-IX: `type t = bytes` in
  TinyLibCore's Bytes.

**Next:** the rest of stage 1, the grammar of u-ML and the list of what
it leaves out, then the corpus of small programs.

## 9. What the compiler's first half found (2026-12-08)

`micro-ml` without its type checker (stage 3, first half) compiles the
corpus and the trial; they print on `micro-machine` what they print
under OCaml.

**No PEG library.** The plan wanted the parser written as PEG
combinators, after OMeta. In OCaml they read well because of
operators of one's own (`p <|> q`, `p >>= f`); u-ML has none, so a
grammar rule becomes `alt [ seq [ ...; ... ]; ... ]` with a closure
for each action, longer and harder to read than the recursive descent
it would replace. Parser.ml is that descent, with backtracking where
u-ML needs it (a pattern or an expression after `let`); its helpers
(`accept`, `expect`, `sep_by`) are the PEG's primitives without the
combinators. Whether the other grammars of u-IX (the markup, the file
formats) share them is for stage 6.

**Names are not enough for fields.** Without types a field is found
by its name, the current module's first. The trial has two records
with a field `contents` (Files.t and Texts.t), and `f.contents` in
Texts, f a Files.t, took Texts' index: three checks failed. Until the
type checker, Compile reads the annotation of a parameter (`(f :
Files.t)`) for the module whose fields `f.x` means. The signature on
every toplevel definition (section 5) is what makes this enough.

**Or-patterns bind nothing**, as language.md says. micro-ml now
refuses one with variables, as tiny-ml does; micro-ml's own sources
had five, written out case by case.

**tiny-ml and qualified fields.** tiny-ml refuses `{ Tree.cpat = p;
cguard = None; cbody = e }` ("no record has the fields Tree.cpat,
..."): it compares the labels as written with its records' plain
names. `let c : Tree.case = { cpat = p; ... }` passes both OCaml and
tiny-ml, so u-ML writes that.

**Memory before the collector.** The machine allocates without
collecting until stage 4, so the corpus's tail calls (a million
iterations, each allocating) need `-m 64`: 64 MiB of a heap that never
frees. The collector is what brings it back to 4 MiB.

**Evaluation order.** micro-ml pushes a call's arguments the last
first, so it evaluates them right to left, as OCaml does; the corpus
does not depend on it (ix's rule), but the same order removes one
source of differences.

**The type checker, then** (the same day). Types.ml, 605 lines,
checks each toplevel against its signature and generalizes only
toplevels; the corpus and the trial never needed a local polymorphic
`let`. Its other job removed the stopgap above: it rewrites the tree
with every global name, constructor and field qualified, so Compile
needs no types and no guessing. Two consequences of having types
showed at once:
- `=` and `<` on ints, chars and bools become the machine's
  instruction instead of a call to `compare`: the corpus's tail-call
  loops ran 3x faster (3.9 s to 1.3 s).
- the signature rule needed two allowances to accept the corpus as
  written: a parameter `()` is typed, and a parameter that is a
  pattern carries its annotation into the `match` the parser makes.

The size is the finding that stops stage 3: micro-ml is 2,489 lines
for 1,700 budgeted (the plan, "After stage 3: the compiler's size").

## 10. What self-hosting found (stage 4, 2026-12-08)

micro-ml compiles itself on micro-machine: the host's micro-ml
compiles the compiler with `compiler/hosts/uix/MicroMLUix.ml` as its main (the files
come on the console's input), and that image, run on micro-machine,
compiles the same sources to the same bytes (`micro/tests/self.sh`):
the fixpoint, since that image would make itself again. That was done before the collector: 17 s a
compilation, in a heap of 512 MiB that never frees.

What it took was small, and each was a gap between OCaml on the host
and u-ML on its machine:
- **31-bit ints hold no 32-bit word.** The image is words of 32
  bits; on the host micro-ml builds them as OCaml ints of 63, but on
  micro-machine its ints have 31. The word of `max_int` (2n+1) and
  four bytes of a string packed in a word both need 32, so the first
  self-compiled image differed from the host's in its bit 31.
  Compile now keeps an int and a string's bytes as such (`Int`,
  `Chars`) and assemble() writes them byte by byte, as the trial
  foresaw for the loader (section 8).
- **The names of the files are in the image**, in `Match_failure`:
  both compilers must be given the same paths.
- **The library lacked three functions** (`List.iter2`, `map2`,
  `mem_assoc`) and `read_line`; `if` after `@` needed parentheses,
  u-ML's grammar taking `if` only where an expression starts.
- **An exception may carry several arguments** now: `Lexer.Error of
  string * int * string` was refused, and allowing it removed the
  check (an exception is its identity then its arguments, as a
  constructor's block).

tiny-ml does not compile MicroMLUix.ml: TinyLibCore has no `read_line`.

## 11. What the collector and the loader found (stage 4, 2026-12-08)

The collector is `kernel/image/Heap.ml`. The machine allocates by itself, a
bump of hp up to hl, and calls the collector only when a block does
not fit; the roots are the image's globals (now between two labels),
the loaded modules' globals, and the stack.

- **Mark and sweep first, then copying.** The first collector was the
  trial's mark and sweep, adapted. It worked, but micro-ml compiling
  itself ran out of memory in 64 MiB: its output, one string of 216
  KB, found no free block that big, the compiler's long-lived data
  having been allocated all over the heap. A collector that does not
  move blocks fragments; Cheney's copying collector replaced it, and
  is shorter (no free list, no sweep, no mark stack), costs what is
  live rather than the heap's size, and keeps the machine's bump
  allocation whole. The price: half the heap, and blocks that move.
  micro-ml compiling itself went from 64 s to 30 s, the corpus's tail
  calls from 2.8 s to 0.6 s.
- **A collector in u-ML must not allocate, and u-ML allocates where
  it does not say so.** A local ref, a tuple, and above all a call
  with two arguments: `f a b` is `(f a) b`, and `f a` is a closure
  made on the way. So Heap's functions take one argument. The machine
  stops if the collector allocates, which caught at once a hook that
  pointed at the wrong function. The compiler now calls a known
  function with all its arguments at once, which makes every program
  faster; Heap keeps its functions of one argument, safe whatever the
  caller.
- **Nor can the collector's variables be refs** once blocks move: a
  ref is a block the collection copies while the collector writes it.
  They are words at the code area's start, read and written by Mem,
  as the trial foresaw (section 8, "memory before the heap exists").
- **31 bits, twice more.** Mem.peek() gives a word's low 31 bits, so
  a copy by peek and poke changed bit 31 of strings' bytes and of big
  ints. A block is now copied by `BLIT`, the block copy the trial
  asked for, and only an address is written back to a root. The
  corpus's `garbage.ml` keeps `max_int` live to check it.
- **The stack is precise enough to need no map.** A frame's words
  are values, or words outside the heap (return addresses, frame
  pointers, a handler's), and only pushed words are on the stack, so
  even a collector that moves blocks finds its roots exactly.
- **The emulator was the first lever on speed**: 2x from inlining and
  from not checking an address twice.

The loader, `kernel/image/Load.ml`, has no object files: there is no disk
yet, and the toplevel as the shell will compile what it is given
anyway. It is micro-ml kept running: its tables are those of the
modules loaded, a module's names are resolved against them, its code
goes to a code area outside the heap (so a code address is never
taken for a block) and its globals become roots. `kernel/image/Boot.ml`
loads the library and the corpus's programs from the console
(`tests/boot.sh`, from the disk since stage 5): they run as they do under OCaml, `partial.ml`'s
uncaught `Match_failure` included. Two instructions came with it,
`OBJ` and `ADDR`, between an address held as an int and a value.

micro-ml checks the `.mli` files too, since 2026-12-08 (plan,
decision 10): each `val` must be defined with a type at least as
general, the interface's variables made rigid for the check, and the
next modules see the interface only, its abstract types without their
constructors and fields. About 80 lines, for what makes `Cap` a
capability on u-IX itself and not only under OCaml on the host. The
loader and MicroMLUix take a module's `.mli` right after its `.ml`.

Since 2026-12-12 there are no `.mli` files: 680 lines, most of which
said the `.ml`'s signatures again. `Cap` needs one thing of them, that
no other module makes a capability, and a rule of micro-ml gives it: a
constructor whose name ends in `_` (`Disk_`) is its module's own.
(`../plans/done/plan_smaller_micro_ml.md`, part D.)

OCaml type-checks Mem, Heap, the compiler and the loader against
u-ML's own library (`lib/ocaml_check.sh`); tiny-ml does not compile
them, their externals being micro-machine's instructions and
`read_line` missing from its library.

## 12. What the disk found (stage 5, 2026-12-08)

- **The device copies into a string directly.** `Disk.read` gives the
  machine the address of a `bytes`' own bytes (`Mem.addr`): a block
  moves only at an allocation, and none happens between taking the
  address and the IO instruction. So no buffer outside the heap, and
  no copy byte by byte, which the trial's driver had.
- **The disk is made by u-IX, not by the host first.** The plan had a
  host tool make the first image. The boot formats an empty disk and
  writes to it the files that come on the console instead, so the
  format is written once, in u-ML, with no twin in the host's OCaml to
  keep in step.
- **The loaded world has its own kernel modules.** The loader knows
  only the modules it loaded, not the image's, so a program that uses
  files loads Mem, Cap, Disk and Files again from the disk, second
  copies beside the image's. Files keeps no state (the directory is
  read at each call) so that the two copies agree. The toplevel will
  want the loader to start with the image's modules in its tables.
- **A hole in the capabilities.** Any loaded module may declare an
  `external` itself, `peek` or `io_`, and so do without a capability
  what Mem does. Closed in stage 6 not by the loader but by four rules
  of Datalog (`kernel/analyze.dl`, run by ix's mini-analyze -bugs, as
  t-IX's kernel keeps its own): the machine's externals in Mem alone,
  Mem and `io_` in the kernel and the drivers alone, `Cap.boot` named
  by the boots alone.
- **micro-ml compiles itself from the disk** as a program the boot
  loads: the compiler that the boot compiled from the disk compiles
  the disk's sources and writes its image there, the host's bytes. It
  needed nothing new: MicroMLUix reads files instead of the console. It
  takes twice as long, the compiler being compiled twice.
- Names of 24 bytes, Oberon's FileDir's 32 less its own, were too
  short for paths like `micro/tests/corpus/modules/Shape.ml`: 56.

## 13. What the toplevel and the viewers found (stage 6, 2026-12-09)

- **The two worlds meet at one word.** The toplevel must be the
  image's, its loader alone knowing every module loaded; the viewers
  are loaded modules, which do not see the image's. The boot leaves
  the toplevel, a closure, in a word of the code area made a root of
  the collector, and gives its address to the machine (the kernel's
  entry, device 1). `Command.run` calls what is there: a system call
  made by an ordinary call, typed by an annotation at each end.
- **A phrase is a module.** `let it = fun (env : Cap.t) -> phrase`,
  compiled and loaded as Phrase1, Phrase2..., its value printed by
  walking it with its type. The rule that every toplevel definition
  is signed is lifted for phrases (`Types.check_phrase`): a phrase is
  typed, not written for the next reader. The capabilities come as
  env, so `Edit.store env` says what it touches: the trial's design,
  as it was.
- **Drawing in u-ML is slow where it is a loop per pixel.** A whole
  screen, filled byte by byte, took 8 s of the machine's; `FILL`, one
  instruction for a span of one colour (`Bytes.fill`, OCaml's own
  function), brought an event to 0.7 s. Glyphs are still drawn span
  by span through closures, and every viewer at every event: drawing
  only what changed is next.
- u-ML's lexer has no `'\b'`: `Char.code c = 8`.

