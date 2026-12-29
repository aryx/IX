# Plan: analyses that would have found ix's past bugs (`analyzers/datalog/`, `analyzers/`)

The author (2026-11-03): "we recently added some analyzers/ to find bugs
in C or ML. Can you study the git history of this repo and your own
memory to study the bugs we had in the past in this repo, and the
bugfixes, and maybe design analysis (using datalog and the ml and cc
frontend in analyzers/) that would have found those bugs, and so can
then be used to find possibly other similar bugs."

The short answer: **ix's past bugs fall in a dozen classes. Five of
them are worth an analysis now: deep recursion, swallowed errors,
integers wider than arm's 31 bits, output that depends on a hash
table's order, and physical equality with a fresh value. They hold
about 60 of the bugs, and each needs at most one or two new facts. The
other classes are either cheap extensions of what `-dead` and `-exn`
already do (unread fields, more roots), or need what the engine does
not have yet (numbers, the order of statements), or were only ever
findable by running the code (hardware, timing).** Each analysis is
checked the same way: it must report the bug on the code as it was
before the fix (`git show FIX^:path`) and stay quiet on the fixed code.
Then it runs over ix through the sweep, as `-dead`, `-caps` and `-exn` do.

**Status: done** (2026-11-04; the author: "let's close the plan").
A1, A2, A3, A6 (both halves) on 2026-11-03 and 11-04; A4's first step,
A5, A10, A8's handlers, A9's exceptions, A7 (the compilers', then as an
exercise checked against OCaml), A11's layout over A12's tree facts on
2026-11-04. Each analysis has its history test and its lines on ix in
`bugs_ix.txt`. Not done, each with its reason in its section: A4's step
2 (intervals: none of its bugs re-found), A8's threads (the points
where ix's threads switch), A9's counts and a resource given back in
another function (a function's summary), A11's evaluation order
(56934c32: purity, plan_datalog.md's stage 11), A12's patterns. None of
the reports on ix was fixed: the author decides (A4's seven worth a
look, mini-5i's lost signal in bugs/ix.md). A13, a recursion that
takes nothing (termination), proposed after the plan closed
(2026-11-06), on tiny-c's crash fixed by a18dbc6d: not written.
`mini-analyze -bugs` runs `bugs/physeq.dl` (`==` or `!=` with a side
made in the comparison), `bugs/stack.dl` (a loop through a `try`, a
frame a list's element), `bugs/swallowed.dl` (an error of the
system silenced), `bugs/intwidth.dl` (an int past the Pi 1's 31
bits), `bugs/order.dl` (a table's order given to an output) and
`bugs/init.dl` (a start reading a later unit's global), `bugs/races.dl`
(a field a signal's handler and the program both write, a wait not in
a `while`), `bugs/pairs.dl` (a resource held on a path to a call that
raises, over mini-ml's SSA). Each
reports its bugs on the code before the fix and not after
(`analyzers/tests/bugs/`: eb5378a5, 021c562b, f46346db, c5086383,
4f00134c, 4436f60d, e92ae1ec, d22c56e4, 410d04a2, 70b6b2bf,
6264d271, 11c5d5f0, ddb60eef, f7b1aef0, 282b689b). On today's ix,
`physeq` finds nothing; `stack` gives 145 reports on the 44 programs
and 9 on the kernel, `swallowed` 11 on the programs, `int31` 29,
`order` 2, `race` 1, `leak` 1 (`analyzers/datalog/tests/bugs_ix.txt`),
read in A1, A3, A4, A5, A8 and A9 below. A7 turned out to be
`-dead`'s already (below).
The evidence is in
[`bugs/history/`](../bugs/history/): `from_git.md` has 73 bug fixes found in
`git log`, with their commits, about 25 of them read diff by diff.
`from_docs.md` has about 280 rows read from `bugs/*.md`. Both were made
by two subagents and are not checked row by row. Ten of the commits they
cite were checked against `git log`, and the bugs this plan relies on
were read in their diffs: 021c562b, e92ae1ec, eb5378a5, 62d811be,
c5086383, d22c56e4.

## What there is

| | finds | over |
|---|---|---|
| `-dead` (`dead.dl`) | functions no run reaches, dead code after a jump, fields stored and never read (`dead_field`) | the call graph from `points_to/` |
| `-caps` (`capabilities.dl`) | a function reaching a system call without the capability | the same, plus `takes_cap`, `declares`, `holds_field` |
| `-exn` (`exceptions.dl`) | the exceptions a toplevel may let escape | the same, plus `raise_*`, `catches*`, `in_try` |
| `bugs/pointers.dl` (C) | `free` given what is not the heap's, a returned local's address, a call through a pointer that is never set | Andersen's `pts` |
| `-flow` | liveness, dominators | one function's SSA (ML) or stack code (C) |

The real bugs these analyses have found so far: one, awk's `Next_file`,
uncaught in END (89e79b5e), from the `-exn` sweep. `-caps` found gaps
(`Fs.branch`, `Eval.redirect`), but none of them led to a fix. The
analyses were built to answer questions about the code (what is dead,
which capability, which exception), not from the bugs ix actually had.
This plan starts from the bugs.

## The bugs, by class

Counted in `bugs/history/` (the two files overlap; a bug may be in two
classes):

| class | git | docs | examples | findable by |
|---|---:|---:|---|---|
| deep recursion: a non-tail call over input, a call in a `try`, small stacks | 10 | 17 | 021c562b `Devmnt.rpc`'s `wait` in a handler; f46346db `Css_syntax.components`; 2fe7e116 `&&`; `Hashtbl.remove` down a bucket | call graph plus a tail-call fact (**A1**) |
| exceptions uncaught, or swallowed by `with _ ->` | 9 | 21 | 89e79b5e; c5086383 rc's child `with _ -> 1`; 4f00134c `with Unix_error _ -> ()` on /env; the kernel's fault handler to `guard` | `-exn` plus roots (**A2**), a trivial handler plus what `arrives` (**A3**) |
| ints wider than 31 bits on arm, sign, overflow | 11 | 19 | e92ae1ec Sha1's `0xffffffff`; d47f0829 `land 0x7fffffff` then `mod`, a negative `List.nth`; 7f15c58f a guard that wraps | literals and shifts per target, then intervals (**A4**) |
| output that depends on `Hashtbl`'s order or on `Marshal`'s sharing | 7 | 9 | d22c56e4 Unbox; 410d04a2; ca664887 `Asm.save` | taint to an output, `List.sort` cleans it (**A5**) |
| `==` and `!=` against a fresh value, identity of what is mutated | 6 | 5 | eb5378a5 `!drawn != Some !model` | points-to (**A6**) |
| an encoder or a back end dropping a field | | 14 | mini-asm's register index never read by `Arm64.aclass`; `sys_open` ignoring its flags | `dead_field` for ML too (**A7**) |
| races: signal handlers, threads, forked jobs | 9 | 13 | TinyMachine's ^C lost; `Event.sync`'s one `Condition.wait` | handler and thread roots, shared writes (**A8**) |
| resources and counts not given back on some path | 6 | 8 | 62d811be dup's `o != c`; 15f1a021, f7b1aef0, 35a236d8 | needs the order: SSA facts with calls (**A9**) |
| initialization and link order, two units of one name | 4 | 8 | Poly1305 reading `Bignum.base_bits` first; two `Collide` linked | toplevel reads plus link order (**A10**) |
| layout and evaluation order | 4 | 6 | b9fea684 `else a; match`; 56934c32 `f a @ concat_map f l` | the tree with columns, purity (**A11**) |
| quadratic algorithms | 6 | 22 | `List.assoc` in a loop, `^` accumulating | a lint; not a correctness bug, not here |
| differences from OCaml/C, hardware, emulator, timing, plain logic | ~22 | ~90 | the compiler's own bugs; device registers | differential tests, `tests/modern/`, the boards: not static |

About half the bugs are in the last two rows. No analysis here would
have found them, and none is proposed.

## The analyses

Each one lists: the bugs it re-finds, the facts it reads (existing or
new), the rules, the false reports to expect, and the cost in lines.
The order is by bugs re-found per line of code.

### A1. Deep recursion (`bugs/stack.dl`)

**Done** (2026-11-03), as `stack` in `-bugs`. It re-finds 021c562b,
both overruns: `wait` calling itself in a handler, and `Hashtbl.remove`
going down a bucket a call a binding (lib_core's `remove_bucket`, still
so, and `replace_bucket`, `insert_bucket`: reported on lib_core's own
`Hashtbl.ml` by `-library`). It also re-finds f46346db
(`Css_syntax.components`, a call a token).

**The facts** (`Closure_facts`, about 45 lines):
- `tail(I)`: call I is a tail call *as mini-ml compiles it*: its result
  is the function's, with no `try` around it (mini-ml compiles a `try`
  as a function of its own, so neither its body nor its handler makes a
  tail call).
- `tail_but_try(I)`: I would be a tail call if not for a `try` around it.
- `in_handler(I, T)`: like `in_try`, but for the handler.
- `list_like(T)`: a variant one of whose constructors holds one value
  of the type itself and none two: a list of its own (Hashtbl's
  `bucketlist`), not a tree.
- `&&` and `||` are no longer an external's two arguments: the right
  operand's value is the result, so a call there is a tail call
  (mini-ml's `Lower` since 2fe7e116).

The plan's `rec_over` (a string or an array walked by an index) was
not written: in the history that shape was the compiler's bug (2fe7e116),
not the program's.

**The rules** (`bugs/stack.dl`, 20 lines). A call I in F is `recursive` if
its target is F, or a function of F's unit that calls back to F (the
closure of the calls is per unit: small, but a recursion through two
units is not found), and F is reached. Two reports:
- `in_try_rec`: the call is `tail_but_try`, in a try's body or handler.
  It is a loop as written, through a try. Requiring that the call's
  result is the function's own leaves out an interpreter walking its
  tree through a try (awk's `exec`), which is as deep as the tree.
- `on_list`: the call is no tail call, F (or an earlier stage of F,
  `let rec f l x`) takes a list or a `list_like`, and *no* call of F
  back to F is a tail call. That last condition tells f46346db's bug
  from its fix: the fixed `go` loops by a tail call along a level and
  calls back only for a bracket's inside, as deep as the nesting.

**On ix** (the sweep of the 44 programs, 1 min; the kernel by hand from
`kernels/9pi/mkfile`'s `KML`, 4 s): 145 reports in the programs, 9 in
the kernel, all in `analyzers/datalog/tests/bugs_ix.txt`.
- **In a try, 8.** `machine/CLI.ml`'s `go` calls itself in a handler
  at each breakpoint (a frame each, mini-5i built by mini-ml), and `run`
  calls itself at each `exec`. git's `dial` loops over the few addresses
  of a host. The kernel's `Kchan.step` loops over a union's members.
  These are bounded and harmless. awk's `exec` and `loop_body` are its
  tree. acid's `exited` is a closure the analysis merges with others: a
  false report.
- **Over a list, 137.** These are the f46346db shape: a frame for each
  element. mini-cc's peephole passes (`languages/c/opti/Opti.ml`'s
  `imm`, `incs`, `puts`, `branch`: an instruction each, as long as a C
  function), mini-ml's `Opti`, the IL emitters, git's `Diff.take` (a
  line of a file each), `Texts.split`. Whether a list can be long
  enough is not known from the code. None is a known crash; they are
  where to look when a long input dies. Not triaged one by one.

**Not done:**
- The check of the compiler against the facts, which would have found
  2fe7e116: mini-ml's own tail calls (`Ir.Call`'s flag, `Ssa.Tail`)
  against `tail(I)`, as `-dflow` compares liveness. It needs a call's
  line in the SSA's facts.
- Recursion through two units.
- A string or an array walked by an index.

### A2. Exceptions: more roots, the primitives' (`exceptions.dl`)

**Re-finds:** the fault handler's out-of-memory reaching `guard` (it
panics); 2ec2c2a1's `Failure "usage"` from 21 mains (only partly,
since `-exn` already looks at toplevels); d47f0829's `List.nth` (with
A4).

**New:** roots besides the toplevels. These are the kernel's `guard`
(an exception arriving there is a panic), the functions given to
`Thread.create`, and the handlers given to `Sys.signal`. `Closure_facts`
already sends what `thread_new` and `ml_signal` keep to `ext`; it would
also say `root_of(F, thread)`. The exceptions of the primitives
(`Invalid_argument` from `%array_safe_get`, `String.sub`, `List.nth`)
go in as `raise_of` facts at the call (`prim_body` is where). This is
what exceptions.dl's header lists as "not here".

**Done with A3** (2026-11-03): the primitives that raise `Sys_error`,
a raise at their call. Each external says it where it is declared,
`external remove : string -> unit = "sys_remove" [@@raise Sys_error]`
(mini-ml's parser keeps it in `Annotations.raises`; OCaml ignores it),
11 in lib_core's Pervasives, Sys, Filename: the rest of A2's
primitives (`Invalid_argument`, `Division_by_zero`) are more
attributes, no list in the analysis. `-exn` sees
them too: 12 programs' toplevels may now let `Sys_error` escape, a
lib_core exception that `exn_ix.txt` leaves out; nothing else changed.

**The annotations checked against the C** (2026-11-03; the author: "it
would be interesting to check those @@raise annotations are correct
via an analyzer itself since we can also analyze the C code"):
`bugs/raises.dl`, run by `mini-analyze -bugs` given C files and ML
ones, the facts of both front ends in one program. The names meet
without a table: a primitive's C function is its name (`sys_open`), and
the exception the C raises is the global the ML facts already name it
by (`caml_exn_Sys_error`). A C raise is a call of `raise_with` or
`raise_const` (or of a wrapper passing its argument on), with
`failwith`'s `Failure` and the callers' following by the call graph;
`ml_raise_c(bound_exn)` is a one-line model. Two reports:
`undeclared` (the C may raise E, the external does not say it) and
`overdeclared` (it says E, the C never raises it). 15 lines of rules,
10 of facts, 25 of report. Test: `analyzers/tests/raises/prims/` (said
right, through `failwith`, not said, through a wrapper, said wrong).
On the runtime and lib_core, 0.6 s (`analyzers/datalog/tests/raises.sh`,
a make test job, against `raises_ix.txt`): the 11 `[@@raise
Sys_error]` all backed by the C, none wrong; 25 externals that do not
say what their C raises, what -exn has never seen: `int_of_string`,
`float_of_string` and the `of_string`s' `Failure`, `Sys.getenv`'s
`Not_found`, `compare`'s `Invalid_argument` (a functional value),
`Int32`/`Int64` `div`/`rem`'s `Division_by_zero`, `Array.make`'s and
`Bytes.create`'s `Invalid_argument`, `input_binary_int`'s and
`Digest.channel`'s `End_of_file`, `Thread.thread_new`'s `Failure`.
Some are the call graph's only: `Sys.readdir`'s `Invalid_argument` is
an allocation's of a size that cannot be negative there. Not yet
added: adding them is the rest of A2, and changes `-exn`'s answers.

**The primitives' exceptions said** (2026-11-03, the rest of A2's
primitives): the 23 others annotated where they are declared, 39 lines
of lib_core (a `.ml`'s and its `.mli`'s). `raises_ix.txt` now 2, the
call graph's false ones: `Sys.get_argv` and `Sys.readdir` call
`make_vect` with `argc` and a count checked `>= 0`, a size never
negative; not annotated, a wrong `[@@raise]` would be a lie to `-exn`.
The sweeps of the 44 programs, before and after: `-bugs` the same;
`-exn` the same for each program's own exceptions, more toplevels and
sites for lib_core's: `Invalid_argument` 118 lines to 165 (`compare`,
`String.make`, `Hashtbl.create`, ...), `Failure` 73 to 79,
`Division_by_zero` 2 to 8, `End_of_file` 1 to 2. (Wrong then:
`exn_ix.txt` keeps `Division_by_zero`, bc's and dc's; the 6 new ones,
`Int32`/`Int64` `div` and `rem`, are recorded with the roots below.)

**The roots** (2026-11-03): what C calls was an entry for `-dead` only
(`dead.dl`'s `escaped`); now `contexts.dl`'s `callback(F)`, for every
analysis: a function in `ext` (`Callback.register`, `Sys.signal`, a
thread's), one given to a C function with no body (`c_callback`), and
one made an `Obj.t` (ocamlyacc's actions, mini-dotnet's JIT call-outs,
called back by `Obj.magic` or their address). The kernel's `trap`,
`irq`, `fault`, `process_start`, `Proc.scheduler` are read at last.
`exceptions.dl`: `from_c(F, E)`, E leaving a function C calls (`-exn`:
"Main.trap, called from C, may let Failure escape"); `ends_in(T, E)`,
E reaching a try that catches all and raises from its handler, not
what it caught (`guard`, whose `Machine.panic` ends in `failwith`):
`-exn`'s "the try in Main.guard, its handler raising, may be reached
by", and `-bugs`' `crash` for a program's own exception. A handler
raising `Invalid_argument` (by `^`) is not one; one giving what it
caught to a raise, there or in another function (git's `proto_die`),
neither. Found on the way: a `with e ->`'s caught object had no frame
(no `var_in`), so it never pointed anywhere and exceptions.dl's rule
for "kept and raised again" had never run; it is in its function now,
typed `exn`. And `raised(E, R)` scanned every raise for each tuple of
`leaves`: 187 s of mini-ml's `-bugs`, reordered, 248 s to 66 (75 at
HEAD). Test `analyzers/tests/bugs/4436f60d/`: Before.ml, the fault's
refused page reaching `guard`, reported; After.ml, its fix, a cleanup
raising `e` again, a handler answering, a `proto_die`, not. The sweeps
of the 44, HEAD and after: `-dead`, `-caps` the same; `-bugs` 1 more,
rio's `Terminal.take` (a callback's); `-exn` git's `Proto.Error` and
`Serve.Fatal` (passed on by `proto_die`), no program's "called from C"
line. The kernel: 3 more, `Devenv.replace` and `Usermem.go` (a page
at a time, bounded) for `stack`, and the crash: `Errors.Error` may
reach `guard` (and `Queue.Empty`, lib_core's), a panic, not triaged:
`Syscall.syscall` catches it, so it comes another way (an interrupt's
device, a note, a kernel process) or the analysis merges too much.
`bugs_ix.txt`, `exn_ix.txt` recorded. Not done: a thread's function
(`Thread.make` catches all already) and a signal's handler as roots of
their own, with their own report.

**Cost:** about 20 lines of facts and 5 of rules. The `Invalid_argument`
ones will be many. Report them only on paths where the index comes from
the outside, which needs A4, or leave them behind a switch.

### A3. Errors swallowed (`bugs/swallowed.dl`)

**Done** (2026-11-03), as `swallowed` in `-bugs`, not in `-exn` (the
one switch). It re-finds c5086383 (`try f () with _ -> 1` in rc's
forked child, a pipe's open failing) and 4f00134c (`with Unix_error _
-> ()` around a write to /env). 7f7ce094 (a fork's `Unix_error` in the
same child) is the same try, found by the same report.

**The facts** (`Closure_facts`, about 30 lines):
- `silent(T, E)`, `silent_all(T)`: a case of T (no guard) that catches
  E, or everything, and answers `()` or a number: nothing of what it
  caught is used, so the pattern needs no look. `None`, `false`, `[]`
  are left out: `try Some (stat f) with Unix_error _ -> None` asks a
  question, the answer the caller's (24 of the first sweep's 45). A
  case that names what the exception holds (`Unix_error (EINTR, _,
  _)`) is a choice, not silent.
- The runtime's primitives that raise `Sys_error` (`sys_open`,
  `sys_remove`, ...: `raise_with` in `languages/ml/runtime/`), their
  externals marked `[@@raise Sys_error]` (A2 above), are a
  raise at their call (`raise_of`, and `primitive(I, P)` naming it).
  That is A2's primitives, the part A3 needed: without it no
  `Sys_error` arrives anywhere, `open_in` failing in C. `Unix_error`
  needs nothing: lib_core's `Unix` raises it in ML.

**The rules** (`bugs/swallowed.dl`, 30 lines): `swallowed(T, E)` when
E is an error of the system (`Unix_error`, `Sys_error`), E may come to
T from its body (`exceptions.dl`'s `at`, through the try's own calls
and the tries in it), and a silent case catches it. A call whose
failure is told by what follows or does not matter is not a cause
(`release`): a close, a remove, a kill (best effort), an exec (it comes
back only when it failed, the next line saying so). That list came
from reading the first sweep's reports (12 of its 45). `Failure`, `Invalid_argument`
and `Not_found` are left out: `with Not_found -> None` and
`int_of_string`'s `with Failure _ -> 0` are how ix asks a question.
`-bugs` now runs `exceptions.dl` over `insensitive.dl` (`-context`
chooses another).

**On ix** (the sweep, 1 min, the longest program 74 s; the kernel 6 s):
12 reports, in `analyzers/datalog/tests/bugs_ix.txt`, the kernel none
(its errors its own `Error`). Read one by one:
- **Worth a look, 3.** rio's `mount_files` writes `/env/wsys` and says
  nothing when it cannot: 4f00134c's shape, the window's rc without
  `$wsys`. rc's `finish` runs `sigexit` and drops its `Unix_error` and
  `Sys_error`. git's `mkdir_p` drops every error of `mkdir`, not only
  `EEXIST`: a directory not made shows only at the next write.
- **A read error as the end, 3.** acid's console, usbd's and fdisk's
  reads answer 0 on an error: the input ends early, in silence.
- **Best effort, 6.** ed's save on hangup and its and hoc's `recover`
  (an `lseek` after an interrupt), the highlighter's `Names_ml`, rio's
  `chdir` of a window (its comment says why), rio's note to a process.
None was fixed: the author decides.

**Not done:** `Failure` and the program's own exceptions; a case that
says something but drops the error (`with _ -> prerr_endline "?"`);
the `Invalid_argument` of an index out of bounds (`%array_safe_get`).

### A4. Ints on 31 bits (`bugs/intwidth.dl`)

**Step 1 done** (2026-11-04), as `int31` in `-bugs`. It re-finds
e92ae1ec (Sha1's `let mask = 0xffffffff` and its constants), the
gigabyte bound of cc6eb618's note (`0x40000000`, min_int on the Pi 1),
and a word read from four bytes, the last `lsl 24`
(`analyzers/tests/bugs/e92ae1ec/`). Its fix (Int32's words) is quiet,
and so are a function only called under `if Sys.int_size >= 63`
(Poly1305's `mac_limbs`), `0x3fffffff`, a char's code `lsl 16`, and
`x lsl 30` of a value of no known width.

**The facts** (`Closure_facts`, 60 lines; `Analyze`, 25):
- `wide_int(S, U, F, W)`: a literal past `0x3fffffff` (or below
  `-0x40000000`); a shift by 31 or more; `x lsl k` when x says its
  width (a constant, a mask `land m`, a char's code, an `lsr` of one)
  and k takes it past bit 30. Only the primitive: `linker/Arm.ml`'s own
  `lsl`, Int32's, is not one.
- `wide_site(I)`: a call in the branch of an `if Sys.int_size >= 63`
  (or `< 63`'s else), where no `wide_int` is said either.
- `unit_dir(U, D)`: each directory of a unit's file from the top of the
  tree, lib_core's parent (`-L`): `kernels/lib_machine/pi4` whether
  mini-analyze runs from the top or from `kernels/9pi`.

**The rules** (`bugs/intwidth.dl`, 10 lines): `narrow(F)`, what the
entries and callbacks reach by calls not in a wide branch; `int31` a
`wide_int` in a narrow function of a unit not in a `wide_dir`
(`kernels/lib_machine/pi4`, `raspberry`, `machine`: Decisions). The
report is a line a function, its first values and how many more: a
table of constants is one line.

**On ix** (the sweep, 2 min; the kernel), 29 lines in `bugs_ix.txt`,
read one by one. None was fixed: the author decides.
- **Worth a look, 7.**
  - mini-git's pack index (`Pack.ml:215`, `Pack.offset`): on 31 bits
    `1 lsl 31` is 0 and `0x80000000` is 0. So every offset is written
    to the 64-bit table, and what is read back is the table's index,
    taken as the offset.
  - `Query.probe`: `land 0xffffffff` is `land -1`, so after `mod` the
    slot may be negative: d47f0829's shape.
  - Scheme's `random` (`Scheme_eval`, `Scheme_secd`): `mod 2147483647`
    is `mod -1`, always 0.
  - mini-dotnet's `ILogB` (`Library.ml:357`): Int32's minimum written as
    an int, 0 on the Pi 1.
  - `Dbm.key_of`, the plan's one to check: a negative key stays
    negative where chidb's cast makes it unsigned.
- **The same bits on both sides, 12.**
  - A magic number compared with a word read the same way (`Image.read`'s
    BSJB).
  - A header's fields below 2^30 (`Symbols.be32`, `Exec.be32`,
    `Syscall.trace`'s user addresses, Etherusb's registers, the PE's
    `0x60000020`, its low 31 bits right).
  - A mask that is `land -1` on small values (`Record.get4`, Schema's
    root, Dbm's cursor).
  - Delta's gear hash (two lines, 191 constants): split by
    `land 0xff`, the low bits the same.
  - Packer's murmurhash2, a sort key for deltas, not a name: another
    pack, not a wrong one.
- **Host only, 10.** acid's Frame64 (an arm64 program's prologue), Gas
  (GNU as, compat/), the linker's Mach-O (`Exe.macho`, `CLI.link`'s
  `1 lsl 32`), mini-ml's .NET ids (`Il_exprs.var`, distinct still).

**Step 2, not done: intervals.** A value's range over the SSA of
`-flow`, by abstract interpretation in ML (`Ssa_facts` writing
`range(V, Lo, Hi)`). Datalog cannot compute this until plan_datalog.md's
stage 3 gives it numbers. It would find:
- Adler's `(b lsl 16) lor a` (7a8c6af7), b below 65521: no width said,
  so step 1 is quiet;
- the sign that d47f0829's `mod` kept;
- the guard that 7f15c58f wrapped (`2 * n + 1 < 256`);
- and it would excuse Delta's hash, a value used only through a small
  mask.

**Step 2 not worth it (2026-11-04),** read against the diffs before
writing it (the author: "yes", of skipping it). Adler's `b` is a ref,
its value in the heap, where intervals over the SSA's locals do not
go; d47f0829's `land 0x7fffffff` is step 1's already (`Query.probe`,
the same shape); 7f15c58f's `n` is only `>= 0`, an unbounded range, so
`2 * n + 1` "may wrap" as every sum of an unbounded int in ix would
(thousands), and the bug was a compiler judging the target's ints by
its host's, fixed by comparing as the target's word holds it. None
re-found, at 200 lines and numbers in mini-datalog. Delta's hash is
triaged already.

### A5. Output in a hash table's order (`bugs/order.dl`)

**Done** (2026-11-04), as `order` and `sharing` in `-bugs`. Re-found:
- **d22c56e4**, the Unbox pass's boxes in `Hashtbl` order
  (`analyzers/tests/bugs/d22c56e4/`). Also on the whole of mini-ml with
  Unbox.ml as it was before the fix: its `Hashtbl.iter` (line 129) is
  reported, its order reaching the objects' `Marshal` (`Asm.ml:214`,
  `232`) and the summaries' (`Summary.ml:112`).
- **410d04a2**, Typing's places, a `Hashtbl.fold` marshalled in X.inline
  without `No_sharing` (`analyzers/tests/bugs/410d04a2/`, both reports).
- **ca664887**'s class, `Marshal` without `No_sharing`: `sharing`.

The fixes are quiet: the list sorted first, `No_sharing`. So are the
look-alikes in `After.ml`: a sum over a table, a table filled from
another, a message to stderr, a string built in a Buffer of its own.

**The facts** (`Closure_facts`, 36 lines), at each model's call
(`analyzers/ml/Models`):
- `walked(S, M, V)`: the model of M walks V in order, a table's
  bindings or a list's cells;
- `walk_call(I, S)`: the calls of the closure it was given;
- `model_new(S, H)`: the blocks it makes;
- `shares(S, F)`: `Marshal.to_string`, `to_bytes` or `to_channel`
  whose flags do not say `No_sharing`.

**The rules** (`bugs/order.dl`, 43 lines): a taint of the objects whose
source is the table's walk.
- In the walk's order: a list cell that a walk's closure makes and that
  accumulates (its tail a cell of its own site: `k :: acc`,
  `l := x :: !l`; not a list literal, Prolog's `$ops` terms); the list
  a model makes from a list in that order (`List.map`, `rev`, `@`); and
  what a walk of such a list makes.
- `List.sort`, `sort_uniq`: a list of their own, in no table's order.
- Output: a walk in that order whose closure writes (`output_string`,
  `print_*`, `Console.print`, `printf`, `FS.write`, or an add to a
  global Buffer, through the program's own functions); or `Marshal`
  given what holds such a list.
- A Buffer given around is not one. Every `Buffer.create`'s object is
  one object here, and most build a string (Show_ast's `to_string`,
  Prolog's `atom_text`: their walks were the first sweep's false ones).
  So a string built in a walk's order and written later is not found,
  nor a walk written by hand (`let rec go = function x :: r -> ...`).

**On ix** (the sweep: no time added; the kernel): 2 lines in
`bugs_ix.txt`. Both are a table's order shown to the user: acid's
`whatis` lists the variables in it, mini-5i's profile writes its counts
in it (machine/CLI.ml:50). Not among the 44 programs: mini-ar's
`Link.write_library` (`sharing`, run by hand: the libraries' bytes
are the compiler's, as Asm.save's were before ca664887), and office's
`Saved.to_string` (a document, not compared). None was fixed: the
author decides.

### A6. Physical equality (`bugs/physeq.dl`)

**Re-finds:** eb5378a5, both halves: `!drawn != Some !model` is always
true, since `Some` makes a new block; and mini-emacs's model, changed in
place, so a cache comparing it by `!=` never saw it change. Also
fbfc0317 and 282b689b.

**Done, the first half** (2026-11-03). The facts: `phys_compare(I, F, Op)`
for each `==` and `!=` and the function it is in, and
`fresh_operand(I, What)` for a side made there (a constructor applied, a
tuple, a record, an array, a string or a float written there). What is
fresh is read off the tree by `Closure_facts.fresh`, not by `pts`: a
temporary that a block is made into cannot be told from a `let`'s
variable in the facts, and `let x = Some 1 in x == x` is no bug. The
rule, `always(I, F, Op, What)`, is a join of the two; 25 lines of facts,
one rule, 25 lines of report (`Bugs_report`). Test:
`analyzers/tests/bugs/eb5378a5/`, Before.ml reported, After.ml not, nor
`l == []`, `o != None`. Today's ix: nothing.

**Not done, the second half:** `identity_key(I, S)`: X may point to S,
and S is changed in place somewhere (a field set, not a block's
initialization, which the facts do not tell apart yet: a fact
`mutates(V, Fld)` for `<-`, `:=` and `.() <-`). Comparing by identity
then misses the change: mini-emacs's model behind a cache. This needs
`pts`, so `-bugs` would then run the pointer analysis (its cost, as
`-dead`'s).

**Done, the second half** (2026-11-04), `physeq`'s `stale(I, F, H)`:
`==` or `!=` comparing a value kept, read from an object the comparing
function itself writes into a place (a cache's refresh, `drawn := Some
!model`), with H, changed in place somewhere (A8's `store_in`), in a
function that does not know the value's type (a type variable,
`'model`). The facts: `compared(I, V)`, the comparison's two sides.
The last condition is the sweep's: without it, 16 lines on the 44
programs, each identity meant (rio's window list, ed's marks, a
selection's text, mini-emacs's buffers and frames: "another one", not
"changed"), and mini-cc's `-bugs` past the sweep's 180 s; with it, the
relations restricted to those comparisons, nothing on ix, mini-cc 28 s.
Test `analyzers/tests/bugs/282b689b/` (mini-emacs's model, one record
changed in place, behind the generic painter's `m != !model`: reported;
the fix, a box made again, and a window list's identity: not).
fbfc0317 is not seen: its picture changed by its bytes, which are no
`store_in`. 14 lines of rules, 3 of facts, 25 of report. The kernel's
run is `analyzers/datalog/tests/kernel.sh` now, in the tree.

### A7. A field that nothing reads, for ML too (`dead.dl`)

**Meant to re-find:** `from_docs.md`'s class 8. mini-asm parsed a
register index into a field that `Arm64.aclass` never read. `sys_open`
ignored its flags. mini-ld kept no line for a reference, so it reported
line 0.

**Found when starting it (2026-11-03): this is `-dead`'s already.**
`dead.dl`'s `dead_field` is over `store` and `load` of both languages,
and `Dead_report` says ML's fields (`dead field: x stored in F`). And
it could not have found the register index: a field is by its name,
whatever the program, and `index` is read by the arm 32 encoder
(`linker/Arm.ml`'s `aclass`, a `Mem { index = Some _ }`), only not by
arm64's. The bug is a field one consumer of two ignores, which needs
the consumers named (`Arm64.aclass` against `Arm.aclass`): not a rule
for now. What is left is `unused_param(F, N)`, a parameter nothing reads
in a function reached; but the facts say no read of a value used only
by arithmetic (`n + 1` writes nothing of `n`), so it needs the
`-flow` facts' `use`, whose names are SSA's, not `Closure_facts`'. Put
after the others.

**Not an analysis: the compilers' (2026-11-04).** The author: "I
thought the ocaml checker was already checking for unused parameter,
and that you had to use the _prefix to whitelist them". It does:
warning 27, an error in dune's dev profile, which ix keeps (only
`assembler/highlight` turns 26 and 27 off). C108's diff (70b6b2bf)
shows it: Plan 9's `Udp.ask` had `_seconds`, silenced on purpose with
"(Not done: giving up after [seconds].)": known, not hidden. C19,
`sys_open`'s flags, is the runtime's C, compiled by mini-cc; gcc's
`-Wall` would not have said it either (`-Wunused-parameter` is
`-Wextra`'s). Its place is the compiler: kencc's "not used" warning,
silenced by `USED(x)`, in mini-cc's front end, if it has not it (not
checked). A local check of the syntax, the compiler's (`Analyze.mli`).

**In mini-ml too, since 2026-12-05** (the author: "Let's add unused
var in mini-ml at least; I love this feature and think it's almost
fundamental"): `Unused`, after the types, an error as in dune, a
binding's `[@@warning "-26"]` or `"-27"` honored. m-ix's code had 25,
all in what OCaml does not check (lib_core's stdlib, 23; Highlight_st's
two, its dune turning the warnings off): renamed `_`.

**Done anyway, as a teaching exercise** (2026-11-04; the author: "let's
implement also A7 as datalog, with the _prefix whitelisting too, as a
teaching exercise"): `bugs/unused.dl`, `-bugs`' `unused`, OCaml's
warnings 26 and 27 as one negation over three facts of Closure_facts:
`bound_var(F, V)` (each local a pattern binds: a parameter's, a case's,
a let's; not a toplevel's, the unit's), `read(V)` (an expression names
it), `underscore(V)` (the name's `_`, the whitelist a fact, since
Datalog compares no prefixes). Checked against the compiler by
`analyzers/datalog/tests/unused_ocaml.sh` (a make test job): the same
names as OCaml's 26 and 27 on the test's files and on the two
highlighters whose dune turns them off (Highlight_st's `name` and
`selector`, none in Highlight_asm). On the 44 programs: those two, and
nothing else, warnings being errors there. On the kernel, which dune
does not build and no compiler of ix warns for: 6, harmless leftovers
(Devdraw's `bg`, three devices' `walk` not using `nc`, Memshape's
`inside`, Memgeneral's `grey`: its RGB2K made for every pixel, a grey
destination or not). Test `analyzers/tests/bugs/unused/` (Udp.ask's
`_seconds` quiet, the same unsaid reported, a pair's second; read by
arithmetic only, in a closure, given back to itself: not). A line is
the function's, not the variable's (a pattern has no line in the
facts): Highlight_st's `selector` at 248, OCaml's 257. 1 line of rule,
25 of facts, 15 of report, 40 of check.

### A8. Races with handlers and threads (`races.dl`)

**Re-finds:** TinyMachine's console queue, changed by the signal handler
while the main loop replaced it; `Event.sync` waiting once, not in a
`while`; mini-mk's jobs sharing `/env` (only partly: that one was a
system call's flag).

**Rules:** A2's roots, read as threads. A global's object written from
one root and read or written from another, in a function that takes no
`Mutex.lock` (a coarse lockset: Eraser's, Savage and others, 1997, made
static). And `Condition.wait` not inside a `while` (a check of the
tree). Today all of ix's `Condition.wait` calls are inside a `while`
(Map_worker, Js_coroutine, Tab_worker), so this rule would report
nothing now and only prevents regressions.

**Cost:** about 20 lines of rules, and 5 of facts for `while`.

**Done for handlers** (2026-11-04): `bugs/races.dl`, two kinds of
`-bugs` line. `race`: a field written by what a signal's handler runs
and by the program, of an object the program made. The roots are what
`Sys.signal` is given in `Signal_handle` and what `Thread.make` is
given (not C callbacks: Pervasives keeps the handlers and runs them
where the program waits, `run_signals`); the program's code is what
the entries and C's callbacks run, not through a root. Not reported: a
bool (a flag, the fix's), an object the handler makes, a handler that
ends the program (`exit`: ed's hangup saving the buffer). `wait`: a
`Condition.wait` neither in a `while` nor in a function calling itself.
New facts: `store_in(O, Fld, W, F)`, a field written once its block is
made, in which function (`assign_store_field` did not say it of a
global), and `loop_site(I)`. 30 lines of rules, 25 of facts, 70 of
report. Tests `analyzers/tests/bugs/11c5d5f0/` (TinyMachine's handler
typing the ^C into the queue console_poll replaces: reported; the flag:
not) and `ddb60eef/` (basic_sync's one wait: reported; in a `while`,
and in a recursive retry: not).

On ix: the kernel, nothing (no signals, no threads); the 44 programs,
one `race`, mini-5i's `Linux.raise_signal` appending to `pending`
while `deliver` filters it (`pending := List.filter ... !pending`).
Under ix's runtime a handler runs only at a system call, none between
that read and that write: harmless. Under OCaml 4.14 a signal is
handled at an allocation too, `List.filter`'s: a signal arriving there
is lost, in OCaml's build of mini-5i (not reproduced;
`docs/plans/bugs/ix.md`).

**Not done: threads.** The first sweep gave 406 lines, 88 once a
model's new cells and an object the root makes were left out; 75 of
those were threads, mini-emacs's and lib_graphics' `Display`, none
seen a race: ix's threads switch only where one yields or waits, and
every thread of `Source`'s is one root. They need the switch points
and the lockset (a function calling `Mutex.lock` as holding it) before
they are reported.

### A9. Resources and counts on every path (`pairs.dl`, flow)

**Re-finds:** 62d811be (`dup(1, 1)`: a reference taken, then the old
chan closed only `if o != c`, one count too many, and the pipe never
closed), 15f1a021, f7b1aef0, 35a236d8.

**This needs the order of statements:** `-flow`'s SSA facts with the
callee of each call (`call_at(P, F)`, which `Ssa_facts` does not say
today) and the edges of an exception. Then a typestate check: from an
`acquire` (`open_in`, `incref`, `Mutex.lock`: pairs named in a file of
facts), every path to the function's exit goes through its `release`,
or returns the thing. 62d811be's bug is path-sensitive: the release
depends on `o != c`. The rule reports the path where it is skipped, and
someone has to judge whether that path is legitimate. This is
bugs/pointers.dl's "use after free needs the order", and Engler's checkers'
shape.

**Cost:** about 40 lines of facts and 30 of rules. Later than A1 to A7.

**Done for exceptions** (2026-11-04): `bugs/pairs.dl`, `-bugs`' `leak`:
a resource a function takes (`open_in`, `open_out`, `Unix.openfile`,
`Mutex.lock`) and gives back (`close_in`, `Unix.close`,
`Mutex.unlock`), one object by points-to, held on a path of the
function to a call that may raise (`exceptions.dl`'s `at`) outside any
`try`. Not counted: an exception that is another bug's
(`Invalid_argument`, `Division_by_zero`, `Assert_failure`,
`Match_failure`): nearly every call may raise the first. Test
`analyzers/tests/bugs/f7b1aef0/` (read_file's `really_input_string`
between its open and close: reported; `Fun.protect`, a close before a
raise, a handler closing and raising again: not); 4f00134c's `put`
reported too, before and after its fix, rightly (its write may raise).

The paths are mini-ml's own SSA, not a graph of the analyzer's (the
author: "seems redundant to build both a CFG and both an SSA? Is it
possible to "higher" a bit the SSA"): the SSA is the lowered code,
its library calls through closures and a curried call two calls on an
arity check's branches, but a call can be named by its application.
`Lower.sites` (off for the compiler, whose code stays the same) puts an
`Ir.Site` (the applied function's span, no code) before each call of
an application; `Ssa_build` keeps it, `Ssa.func`'s `sites` and
`tail_sites`; `Ssa_facts` says `site(P, Unit:start-stop)`, Closure_facts
`site_key(S, Unit:start-stop)`, so a rule asks points-to what a call
takes and the blocks when. `-bugs` loads the program's own files in SSA
form, `ssa_` before each relation (`function` and `entry` are
`contexts.dl`'s); all 639 files of the 44 programs lower (each of the
program's directories searched: 97 named a unit of another one).
`Ssa_facts.mli`'s header says how an SSA gives an analysis that ignores
the order the order back, and `Analyze.mli` when a question is
Datalog's and when OCaml's. Found on the way: lib_core's
`Queue.take_opt` called `take`, whose `raise Empty` the analysis could
not rule out, so every `Condition.wait` (through `Thread.sleep`) seemed
to raise `Queue.Empty`; it has its own body now, as OCaml's. 39 lines
of rules, about 60 of facts and of the compiler, 25 of report.

On ix: the kernel nothing; the 44 programs one, mini-5i's `openat`
(`Host.ml`), a descriptor kept if `Unix.fstat` of it raises: harmless,
it does not fail on a descriptor just opened. Few, as expected: ix's
reads are `Files.read`'s since f7b1aef0, and the other opens are closed
in another function (ed's `read`, its `read_file`), which a pair in one
function does not see. Not done: a resource returned or stored and
given back elsewhere (a function's summary: takes, gives back), a
count's (62d811be's dup), a path that is not a raise's (a `return`
without the close), a branch's condition.

### A10. Toplevel initialization and link order (`bugs/init.dl`)

**Done** (2026-11-04), as `init` and `link` in `-bugs`. Re-found:
- **70b6b2bf's Poly1305**, its toplevel reading Bignum before Bignum
  started: `analyzers/tests/bugs/70b6b2bf/`. Also on the real files:
  Poly1305.ml and Bignum.ml as of 70b6b2bf, with `-start "Poly1305
  Bignum"`, give "Poly1305's start reads Bignum.modulus and 4 more";
  with the fixed order, nothing.
- **6264d271's two `Collide`**, mini-doom's beside lib_physics's:
  `analyzers/tests/bugs/6264d271/`.
- Not done: tiny-ml exporting the first of two toplevel definitions of
  one name, a check of tiny-ml's own rule, not the link's.

**The facts** (mini-analyze, 65 lines; none from Closure_facts):
- `starts_before(I, J)`: the order of the units' starts, by a new
  option, `-start "units"`, the list mini-ml -start is given.
  `mk_units.sh`'s `start_of` makes it from a mkfile as mkprog does:
  STD, COMMONS, each `LIBDIRS` library's `UNITS`, `LIBUNITS`, `SRC`.
  The sweep passes it. Without it, only "the library's units before the
  files'" is known.
- `unit_start(U, I)`: a unit's start.
- `unit_file(U, F)`: each file of a unit's name in a directory whose
  units name it. A file of the name in an `-I` that only gives
  interfaces, or whose units do not name it, is not linked: the first
  sweep's 24 false reports (`Main`, `CLI` beside the programs they read
  from).

**The rules** (`bugs/init.dl`, 6 lines):
- `early(I, G, F, J)`: what a start runs (its code and what it calls,
  through `target`) names a global that a later start makes.
- A function of a unit that starts later is not counted. It could run
  there only as a value its own start registered, later: the
  flow-insensitive call graph does not order that (Oberon's tasks, the
  first sweep's 40 false reports). A call of it from the earlier code
  is reported where it is named.
- `twice(U, F1, F2)`: two such files.

**On ix** (the sweep with `-start`: no time added; the kernel with its
`KML` as the order): nothing. The order bug was fixed by 70b6b2bf, and
no two linked units share a name.

### A11. Layout and evaluation order (a lint over the tree)

b9fea684 (`if ... then (...) else a; match ...`, which ran the program
twice) needs the columns. That is a check of mini-ml's parsed tree in
ML, not Datalog: a `;` after an `else` branch whose next line is
indented as the branch. 56934c32 (`f a @ concat_map f l` evaluates its
right side first) needs to know what writes: purity, plan_datalog.md's
stage 11, as `writes(F, Object)`. Then it is an operator whose two
sides both call something that writes.

**Cost:** about 40 lines of ML for the layout check. Purity is a stage
of its own.

**Done, the layout** (2026-11-04), over A12's tree facts rather than in
ML: `bugs/layout.dl`, `-bugs`' `layout`, `dangling(I, A, B, L)`: after
an `if`, its last branch starting a line, the next statement in that
branch's column, which OCaml runs whatever the test (`;` binds looser
than `if`). A branch on the `else`'s line is quiet. Test
`analyzers/tests/bugs/b9fea684/` (Helpers.run's `else` line then its
`match`: reported; `begin ... end`, an `else` on its line, an `if`'s
next statement in the `if`'s column: not). On the 44 programs nothing;
on the kernel one, Memdraw's `else for ... done; true`, the `true`
meant after both branches (right, its layout only misleading). 5 lines
of rules, 15 of report. Not done: 56934c32's order of evaluation,
which needs purity.

### A12. The tree as facts, and patterns (an idea, the author's)

The author (2026-11-04): "One idea would be to use semgrep patterns in
some datalog rules". What is a check of the syntax is OCaml's today
(Closure_facts' `in_loop`, `wide_int`; A11 a lint in ML). The tree as
relations, `node(N, Kind)`, `parent(N, P)`, `at(N, Line, Column)`,
would make such a check a rule (`ancestor`, a while above a wait), and
joined with the semantic ones (`target`, `pts`, `at`): CodeQL's one
database. Patterns, semgrep's, would be a small matcher over mini-ml's
tree giving `matched(Rule, Node, Var, Value)`, which rules join: ix's
own, written from scratch, not osemgrep. First the tree facts (A11's
columns with them); patterns when a second check would be one.

**The tree facts done** (2026-11-04): `analyzers/ml/Tree_facts`, for
the program's own units: `expr(N, Kind)`, `child(P, K, N)`,
`pos(N, Line, Col)`, `leading(N)` (60 lines). A11's layout is their
first rule. Patterns not done.

### A13. A recursion that takes nothing (termination; proposed 2026-11-06)

The author (2026-11-06), of tiny-c's crash on `int f( {` (a18dbc6d,
docs/plans/bugs/ix.md): "is it something that a datalog analysis could
have detected? (and detected similar bugs on the rest of the
codebase)?", then "start this termination analysis if [not] too many
LOC otherwise add it in the (done) plan with the recently fixed bug as
an example to find back automatically".

**Re-finds:** a18dbc6d. TinyCParser's `params` called itself until it
read `)` or `...`; on `{`, or at the file's end, `base_type` and
`declarator` took no token and raised nothing, and the recursion went
on until the stack was gone (a segmentation fault):

```
let rec params () =
  if accept ")" then [], false                (* takes ) on true *)
  else if accept "..." then (expect ")"; [], true)
  else begin
    let _, pt = base_type () in               (* may take nothing *)
    let pname, pt = declarator pt in          (* may take nothing *)
    ignore (accept ",");                      (* may take nothing *)
    let rest, variadic = params () in         (* <- reached, nothing taken *)
```

**The question:** does a recursive function call itself on a path
where the measure that bounds it has not moved? Here the measure is the
tokens left, `Array.length !toks - !pos`: the recursion must take one at
least (`incr pos`) on every path to its own call. The general form is
the size-change principle (Chin Soon Lee, Neil Jones, Amir Ben-Amram,
"The size-change principle for program termination", POPL 2001): every
cycle of calls decreases a measure. Coq's and Agda's structural
recursion is its strictest case (an argument smaller at each call).

**A rule, a may-analysis over mini-ml's SSA (A9's paths):**

```
taken(P)      a call at P that takes a token on every path through it
                (next, expect: a must-summary, which takes or raises)
taken_on(P, true)  a call whose true result means taken (accept)
idle(P)       P reached from the function's entry with nothing taken:
                idle(entry); idle(Q) :- idle(P), edge(P, Q), \+ taken(P);
                an edge out of a test of accept's result idle only
                on its false side
report        a call to the function itself at an idle point; a path
              that raises ends: base_type raising on { reports nothing
```

**New facts:** the side of an edge (`branch(T, V, Then, Else)`: the
test of value V at the end of block T, which `Ssa_facts` does not
say); what a function returns on each path, to know that `accept`
returns true exactly where it took (a constant returned, by path).
The cursor: a global ref that a function increments (`incr pos`,
points-to's object), or an index parameter (`go (i + 1)` against `go
i`), the two shapes of ix's hand-written readers.

**Where else it would look:** every reader with a position, tiny-ml's
parser (the same `pos` and `accept`), tiny-build's and tiny-vcs's
parsers, TinyLibRegex, TinyBrowserTokens, mini-rc's and mini-mk's
lexers, awk's. What it finds there is not known until it is written;
the false reports to expect are recursions bounded by a callee that
raises, which the rule follows, and a measure other than tokens (a
depth, a list's length: A1's `list_like`).

**Its history test:** `analyzers/tests/bugs/a18dbc6d/`, `Before.ml`
(the `params` above, with a `peek`, `accept` and `next` over an array
of tokens) reported, `After.ml` (a18dbc6d's `if not (accept ",") &&
peek () <> P ")" then error "expected )"`) quiet.

**Cost:** about 40 lines of facts (the edge's side, the returned
constants), 80 of rules with the must-summary, the history test: 250
lines in all, with the report's hookup. Not written: proposed after
the plan closed.

### A14. A library's Failure shown to the user (proposed 2026-12-02)

The author (2026-12-02), of tiny-as's `.space ten` printing
"tiny-as: int_of_string", no file, no line: "why the -exn didn't find
this possible uncaught exn?", then "note the idea".

**Why -exn is silent:** the exception does not escape. TSys.main
(TinyLibSystem.ml) runs every tiny program's main under
`with Failure m -> said m`, so the Failure is caught, and printed. What
is wrong is its message: the standard library's Failure names the
function (`int_of_string`, `List.nth`, `nth`, `String.sub`'s
Invalid_argument for its kin), not the problem, and no handler on the
way said where it came from. tiny-as's own errors are
TinyLibMachine.Error, caught in read() and said "file:n: ..."; the
directive's int_of_string was the one path around them.

**Re-finds:** tiny-as's .space and .align (fixed the same day, by
TinyAssembler's number()).

**The rule:** exceptions.dl already says which exceptions come to a
try (`arrives(T, C1, C2, E)`) and where they were raised
(`raised(L, E, R)`). Report a Failure raised in a library function
(lib_core's or TinyLibCore's, with its own message, not the program's
failwith) that arrives at a handler printing the message as it is:
TSys.main's `Failure m`. A handler of the program's own on the way
(`try int_of_string s with Failure _ -> error ...`) makes it quiet.
Likely finds: each int_of_string on what a user typed (an option's
number, a file's field); the false ones, where the input was checked
before (a digit tested first).

**Cost:** a fact for the handlers that only print the message (a few
lines of Closure_facts), 20 of rules beside exceptions.dl's, a toy
test. Not written:
proposed after the plan closed.

### A15. A closure compared by `=` (proposed 2026-12-05)

From `plan_ml_features.md`'s candidate 7, a check on `=` (Scala 3's
multiversal equality, `CanEqual`). The author asked whether
mini-analyze could do it, rather than a warning in mini-ml.

**The bug:** OCaml's structural comparison (`=`, `<>`, `compare`, `<`
and the others) accepts any type, then raises `Invalid_argument
"compare: functional value"` when it meets a closure, whether at the
top or deep in a record. It also compares an abstract type's
representation, a `Hashtbl.t`'s internal state for example.

**Re-finds:** none known. As for every analysis here, the history must
show such a bug first (`docs/plans/bugs/`, `git log`); without one, A15
is not worth writing.

**The types are there:** since 2026-11-02, `mini-ml -facts` keeps
Typing's types (`Typing.keep`). `vtype` and `htype` give a variable's
and an object's type head, `->` for a function, and `vfull` and
`hfull` give the whole type when it has no type variable (FACTS.md,
"Types").

**The facts, about 5 lines:** Closure_facts already writes
`phys_compare` and `compared` for `%eq` and `%noteq` (`==`, `!=`). The
same for `%equal`, `%notequal`, `%compare`, `%lessthan` and the others
gives `struct_compare(I, F, Op)`, `compared` reused. `=` reaches them as
a primitive: Stdlib.mli declares `external (=) : 'a -> 'a -> bool =
"%equal"`.

**The rule** (`bugs/structeq.dl`, about 10 lines): from each side of a
comparison, by `pts` and then `fpts` through fields, an object whose
`htype` is `->`. It follows the objects, not the declared types: a
closure in a record's field, or one passed through a generic `'a`
function, is found as well. The comparison raises then, so a report is
a bug unless its path never runs. `List.mem`, `List.assoc` and
`Hashtbl.find` compare too. Models already models them at each caller's
site, and says they may raise `Invalid_argument` for a functional value.
The rule joins those calls as well, so the caller's own objects are
used, not the single `'a` inside List.

**Not done, the abstract half:** `=` at a type abstract in the unit's
view. There `vtype` is absent, the same as for a type variable, so it
would need a new fact from Typing. It would also report many comparisons
that are right (`Fpath.t` is a string). What makes such a comparison
wrong (a closure inside, a table's state) is its representation, which
the objects' `hfull` already shows.

**Cost:** 5 lines of facts, about 10 of rules, 20 of report
(`Bugs_report`); the toy test `analyzers/tests/bugs/<commit>/` once a
past bug is found, or a toy of its own. Not written.

### A16. A division by a value that may be 0 (proposed 2026-12-05)

The author, as tiny-ml's `/` and `mod` began to raise
`Division_by_zero` as OCaml's do: "wonder if the mini-analyzer could be
extended to try to detect statically some of those cases".

**The bug:** `a / b` or `a mod b` where `b` can be 0. OCaml and
mini-ml raise `Division_by_zero`, now tiny-ml too (TinyLibCore's
Stdlib: the test, then the machine's divide, which gave 0).

**Re-finds:** mini-asm's `Parser_asm`, `$(1/0)` in an assembly's
expression raised out of the assembler (docs/plans/bugs/ix.md, fixed;
exn_ix.txt's 2026-11-04 notes). Also seen false: dc's and bc's (a test
before the divide, "divide by 0" printed), `Fold.int2` (`b <> 0L`
tested).

**Why -exn is not enough:** it follows an exception from its raise,
not the value that leads there. In t-IX every division is now a raise
in ML, and `-exn` reports `Division_by_zero` escaping from 30 programs
(exn_tiny.txt, recorded so); in m-ix the int primitive `%divint` is not
followed at all, only Int32's and Int64's `div` and `rem` (`[@@raise]`).
Both are wrong in opposite ways: one says every division, the other
none.

**The rule** (`bugs/divzero.dl`, about 15 lines): a divisor is safe
when it is a constant other than 0 (most of t-IX's: `/ 2`, `mod 4096`),
a length plus a constant, or a variable tested `<> 0` (or `> 0`) on
the path to the division (the dominators of lib_code, as A9's paths).
Every other division is a report, the program's own rather than its
library's. The facts: `divide(I, F, Divisor)` for `%divint`,
`%modint` and Stdlib's `( / )` and `( mod )` (a call of them, by name,
in either system), `const_int(V, N)` from Lower's constants, and the
tests from the SSA's branches.

**Then:** `-exn` takes the divisions A16 proves safe off its
`Division_by_zero` reports (t-IX's 30 lines go, mostly), and m-ix's
`%divint` is followed like t-IX's, so that both systems are read the
same way.

**Cost:** about 15 lines of facts, 15 of rules, 20 of report; the toy
test from Parser_asm's `$(1/0)`. Not written.

## C

The C bugs are mostly hardware (device registers, the boards, the
emulator's differences) and goken's, which is outside ix. For ix's own
C (mini-ml's runtime, the kernels' C, lib_core's libc), the classes that
apply are A1 (the runtime's statics corrupted by f46346db's depth: a
guard page, not an analysis), A9 (counts and locks), and unchecked
lengths (plan_datalog.md's stage 10, taint: `argptr`, `copyin`). The
existing `bugs/pointers.dl` stays as it is. Taint is the next step for C, after
A9's flow facts exist for both languages.

## The method: each analysis against its history

`analyzers/tests/bugs/<commit>/` holds two units, `Before.ml` and
`After.ml`, the smallest extract of the code before the fix and after
it, with the commit named in its first comment. Each is cut down until
it parses alone, and the two are read as one program by `-bugs`.
`analyzers/tests/run.sh` compares the report with `expected.out`, which
has `Before.ml`'s lines and none of `After.ml`'s (a look-alike that must
stay quiet goes in `After.ml` too). A false report
that a later change removes is a regression too. This is the test of a
rule and also its documentation: a student reads the bug, the rule, and
the commit.

Then the sweep (`tests/sweep.sh FLAG=-bugs`) over the 44 programs
gives one list, `bugs_ix.txt`, each line naming its analysis, triaged
like `dead_ix.txt`.
Each report is read and marked real, harmless, or false. A false report
is a test to add, and a real one goes in `bugs/ix.md` with its
reproduction.

## Order

| # | analysis | new facts | lines (est.) | bugs re-found | first |
|---|---|---|---:|---:|---|
| 1 | A6 physical equality, a side made there | `phys_compare`, `fresh_operand` | 50 | 1 | done |
| 2 | A6, identity of what is changed in place | `compared` (and A8's `store_in`) | 40 | 1 | done |
| 3 | A1 deep recursion | `tail`, `tail_but_try`, `in_handler`, `list_like` | 65 | 3 | done |
| 4 | A3 errors swallowed | `silent`, `silent_all`, `primitive` | 60 | 3 | done |
| 5 | A2 roots and primitives | `root_of`, primitive `raise_of` | 25 | ~5 | A8 uses its roots |
| 6 | A4 31 bits, step 1 | `wide_int`, `wide_site`, `unit_dir` | 95 | 3 | done |
| 7 | A5 output order | `walked`, `walk_call`, `model_new`, `shares` | 80 | 3 | done |
| 8 | A10 init and link order | `starts_before`, `unit_start`, `unit_file` | 70 | 2 | done |
| 9 | A8 races | `store_in`, `loop_site` | 125 | 2 | handlers done; threads need the switch points |
| 10 | A9 pairs on every path | `site_key`, the SSA's `site` | 125 | 1 | exceptions done, over mini-ml's SSA |
| 11 | A4 step 2, intervals | `range` (ML) | 200 | 0 | not worth it: none of its bugs re-found (above) |
| 12 | A11 layout, evaluation order | A12's tree: `expr`, `child`, `pos`, `leading` | 80 | 1 | layout done; evaluation order needs purity |
| 13 | A7 unused variables (fields: `-dead`'s) | `bound_var`, `read`, `underscore` | 40 | 0 | the compilers' (OCaml's 26 and 27); done as an exercise, checked against OCaml |
| 14 | A13 a recursion that takes nothing | `branch`, returned constants | 250 | 1 | proposed 2026-11-06, a18dbc6d its test |
| 15 | A15 a closure compared by `=` | `struct_compare` (`compared` reused) | 35 | 0 | proposed 2026-12-05; a past bug to find first |
| 16 | A16 a division by a value that may be 0 | `divide`, `const_int`, the branches' tests | 50 | 1 | proposed 2026-12-05; then `-exn`'s Division_by_zero by it, in both systems |

These estimates come from reading the existing rule files (`bugs/pointers.dl` is
53 lines and `exceptions.dl` 100) and are not measured. The counts of
bugs re-found are the history files' and are checked by the history
tests as each analysis is written.

## Decisions

- **One switch, `mini-analyze -bugs`** (the author, 2026-11-03: "a
  single -bugs would be more practical for the user for now"). It runs
  every analysis written so far over one `points_to/` fixpoint, which
  is the cost, and each report line names its analysis
  (`bug? Devmnt.ml:78: deep: wait calls itself in a handler`). The
  existing `-dead`, `-caps` and `-exn` stay as they are.
- **The catalogues stay as they are** for now (the author: "the
  catalogue can stay like this for now").

- **A4's code is all of ix, on 31 bits** (the author: "assume all of it
  should run both on pi1 and pi4. what is in lib_machine/pi4 is meant
  only for pi4 I think"). No mkfile is read: every unit is taken to run
  on the Pi 1 too, except those named in a file of the units meant for
  64 bits only: `kernels/lib_machine/pi4/`, and for now `machine/raspberry/`
  (mini-qemu) and `machine/` (mini-5i, mini-7i), which run on the
  author's arm64 machine (the author: "let's skip machine/raspberry/ too then
  and machine/ for now since yes we are mostly running this code from
  this machine (an arm64)"). So `machine/raspberry/boards/Pi4.ml`'s 29 literals
  are not reported.

## Open questions

- **Tests from history and the 80 columns**: an extract keeps the code
  as it was, long lines included.
