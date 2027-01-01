# Bugs found in ix

What writing the -h helps of every program found (2026-09-28), each
example run as shown: bugs in ix's own programs, not fixed then, as
not essential. The last three need a decision first.

| program | input | what it does | where, why |
|---|---|---|---|
| mini-5i | `mini-5i /bin/echo hi` (an x86-64 ELF) | `unimplemented instruction 464c457f at 0`: the ELF header's first word run | machine/CLI.ml: Elf.parse rejects the file (PIE?), and Plan9.parse then accepts it as an a.out; meant to be the host's to run, as a script is |
| mini-git | `mini-git clone repo copy` (a relative path) | `could not clone repository` | an absolute path works; git9 takes a path as ssh's, and the relative one reaches it without its directory |
| mini-ld | a program calling an undefined function | `hello.c:0: undefined: print` | the line is 0: the reference's line is not kept to the link |
| mini-merge3 | its usage and its .mli | the usage says `theirs base ours`, Difftool.mli `ours base theirs` (2026-10-14: Plan 9's merge3.c says the same usage, of files it reads as mine base theirs: the twin copies its mistake) | one of the two is wrong; the help says `mine base theirs` meanwhile |
| mini-chrome's engine (browsers/javascript), macOS | in an async function, deep recursion (5000 calls; MINI_OPTI=off or walk) | the process dies by SIGBUS, where Linux says RangeError | eval/Js_coroutine.ml runs an async body on a Thread, whose stack is the system's default: 512 KB on macOS, 8 MB on Linux, and OCaml 4.14 cannot ask for more; Js_eval's max_depth (2000) is too deep for 512 KB by the simple paths. A smaller limit inside a coroutine, or the bodies run otherwise. Unit_js_promise's "deep calls in one" left out there (modes.sh) |
| languages/ml/tests/run.sh | `OCL=... run.sh 7 w fact.ml` | the stdlib still read from /tmp/ix-ocaml-light-arm64 | its `S=` hardcodes the path its `OCL=` line honors |

To decide first:

| program | input | what it does | the question |
|---|---|---|---|
| mini-asm | `FOO R1`, or `MOVW $2` (no destination) | accepted, an object written; only mini-ld then says `unknown opcode FOO` (the missing operand: not seen) | 5a refuses a name that is no instruction: should mini-asm, or is the linker's check enough, the encoding being its (toolchain-design)? |
| tiny-c | `#include <u.h>` | ignored, silently: only "file" includes are read | refuse it (an error at its line), or keep ignoring, as a program of goken's includes both? |
| mini-rc | `mini-rc -z` (an unknown flag) | set as a flag variable, silently; its usage never printed | what does rc do: compare with 9base's rc first |

## What writing ix's manual pages found (2026-10-14)

Each page of `docs/man/1` was written from its program's usage and
code (the 39 that Plan 9 has none of, then the 52 it has); what did
not hold, and what became of it:

| program | input | what it did | now |
|---|---|---|---|
| the playground's programs (mini-netscape, mini-rebirth, mini-office, mini-drscheme, mini-page, the games, the examples) | `mini-netscape -help`, or an option not known | `Fatal error: exception Failure("usage: game ...")`: Session.parse made Arg.Help and Arg.Bad a failwith | fixed: Session.parse is Arg_.parse_argv (xix's, imported): the usage, named by the program, on the standard output for -help (status 0), with the mistake on the standard error (status 2), by Exit.ExitCode; the mains run under Exit.catch |
| mini-node | `import {y} from "./y.js"` | `ReferenceError: y is not defined`: a file was run as a script, where an import does nothing | fixed: a file that imports (or .mjs) is run by Js_module, its files found from its directory |
| mini-qemu | `mini-qemu -help` | `unknown option -help`; -qmp and -display none not in the usage | fixed: -help is -h; the usage has both |
| mini-lynx | a link to a file that is not there, in a page read from a file | `Tcp.connect: can't resolve "file"`: the file:// address given to the network | fixed: `no such file` (a link to a file that is there was followed: the page's report was of this case) |
| mini-asm, mini-ld | their usage | -m written as if needed (arm is the default); ld's -R and -s in no usage | fixed: the usages and helps |
| mini-xargs | `echo a \| mini-xargs false` | status 0 | Plan 9's (xargs.c ends by exits(nil)): the page says so |
| mini-chidb | `DELETE FROM t` | `SQL syntax error.` | chidb's: its machine and its B-tree have no delete, and its shell says that of all it does not compile (CHIDB_EINVALIDSQL); the page says so |
| mini-dossrv | -v, -s | taken, nothing done | on purpose, Plan 9's command lines taken; the page says so |
| mini-touch | `mini-touch -t 0 z; mini-mtime z` (the pages of Plan 9's 52, the same day) | now, not 1970 | OCaml's Unix.utimes takes 0.0 for now; not fixed, in its BUGS |
| mini-seq | `mini-seq -f%03g 3` | its usage, status 1: -f is in the usage (Plan 9's seq.c's line) and not done | not fixed, in its DIFFERENCES |
| mini-du | `mini-du -z` | the usage lists Plan 9's options (`[-aefhnqstu] [-p si-pfx]`), which it refuses | not fixed, in its BUGS |
| mini-awk | `mini-awk -mf 10 'BEGIN{}'` | `unknown option -mf ignored`, though its usage has it | not fixed, in its DIFFERENCES |
| mini-cmp | an offset written with a 0 first | read in decimal, Plan 9's in octal (int_of_string "010" is 10) | not fixed, in its DIFFERENCES |
| mini-ps | `mini-ps` on Linux | lines that mean nothing: Linux's /proc read as Plan 9's | not fixed, in its BUGS (on mini-9pi it is right) |
| mini-rc | `rfork n`; -v, -p | taken and nothing done, on mini-9pi too (no new name space); -v does not write the input | not checked on the board; in its DIFFERENCES |

## mini-ml (2026-10-01, goal 2 of plan_ml_bootstrap.md)

Found by `tests/modern/`, whose programs are run by OCaml 4.14 then by
mini-ml. Not fixed:

| what | input | what it does | where, why |
|---|---|---|---|
| a `.mli`'s `val` the `.ml` doesn't define | `val missing : int` in the `.mli`, nothing in the `.ml` | accepted; a unit naming it fails only at the link | no check of a unit against its interface's values (how `Float.infinity` went unseen) |
| `Sys_error`'s message | a file that is not there | the file's name alone | OCaml's is `name: No such file or directory`: the runtime doesn't ask the error |
| `&&`'s and `\|\|`'s right operand is no tail call | `let rec go i n = i = n \|\| (i >= 0 && go (i + 1) n)` with n of 10 million (`lib_core/base/String.ml`'s `for_all` on a string of 262,144 bytes: tiny-assembler by mini-mk on a `.space 262144`, 2026-10-19) | a segmentation fault: the stack exhausted, one frame a character | `languages/ml/simple/Lower.ml`'s `app`: `%sequand` and `%sequor` lowered by `value` as an `if`, never by `control ... true`, whose branches are tail; OCaml's are (the manual: `e1 && e2` evaluates e2 in tail position). Not fixed: it changes the code of every program; tiny-assembler no longer calls `String.for_all` |
| stdout at an exit by a fatal error | a runtime's `unsupported`, an uncaught exception | what was printed and not flushed is lost | ocaml-light's contract (plan_ml.md); OCaml flushes at exit |
| `tests/tiny/arrays` | `run.sh 7`, `run.sh 5` | FAIL | known since before goal 2: `a.(i) <- v` evaluates v, then i, then a in OCaml 4.14 and in mini-ml; the `.out` was ocaml-light's ocamlopt's (i, a, v). Fixed 2026-10-03: `arrays.out` is OCaml 4.14's, `arrays.tiny-ml.out` keeps tiny-ml's order |
| `tests/tiny/arith`, `strings` on arm | `run.sh 5` | FAIL | their `.out` recorded on 64 bits |
| `corpus.sh` | | 2 failures: `kernels/9pi/*.ml` and `*.mli` | globs of a directory that moved. Fixed 2026-10-03: those files are `compile_ix.sh`'s (each needs the others' directories) |
| `tiny/tests/TinyMachinePi_test.sh` | in `make test` | "echo: QEMU's output differs", seen twice (2026-10-01, 10-02), each time inside `make test`; not reproduced alone (60 runs of QEMU on echo, 6 with every core busy, 8 of the script) | open. echo is the test whose input comes by interrupts: a race in echo.s, or in how QEMU feeds its input file, or the harness. The script now tries three times, and prints `FLAKY` with the diff when a try differed: to close when a diff shows which. Closed without its cause 2026-10-11: the test went with tiny-pi (TinyMachinePi), removed |
| mini-ld, laying the code along its flow | `mini-ld` without `-nofollow` on mini-cc's objects (1 MB of code) | "branch too far" | a conditional branch reaches 1 MB on arm64, and Follow moves its target farther; 7l inserts a branch there (to check). The mkfiles link with `-nofollow` |
| signal handlers | `Sys.set_signal s (Signal_handle f)` in a program built by mini-ml | nothing: the signal has its default effect (mini-rc's `fn sigint` is not run; mini-ed's interrupt ends it) | fixed 2026-10-02: the runtime notes the signal, the stdlib runs the handler where the program waits (plan_mkfiles.md, step 2). Left: a handler is not run inside a computation that asks nothing of the system (`while true do () done` under `catch_break`); a second interrupt then ends the program |
| `tests/modern/signals`, `floats`, `unix_calls`, `files` on arm | `run.sh 5` (goken's libc; with `GAS=1` they pass) | FAIL: `Unix.sleepf` says EINVAL, the floats' output differs | floats on arm with goken's libc: plan_mkfiles.md, step 4. Fixed 2026-10-02: mini-ld's floats on arm are VFP's (`5l -f`'s), not FPA's, which no processor runs |
| `tests/modern/files` | `modern.sh` with a seekable stdin (a file, `/dev/null`) | FAIL, for OCaml too: `in_channel_length stdin` does not raise | the test's own: it supposes stdin a terminal or a pipe (`true \| modern.sh`) |
| mini-ml `-ssa` | built by mini-ml | its allocator went through `Hashtbl.iter` (`ssa/Alloc`): the slots' numbers depended on the stdlib's hash function, as mini-cc's `-O` did | fixed 2026-10-02: in the values' order |
| a deep recursion in a program built by mini-ml | `let rec f n = if n = 0 then 0 else 1 + f (n - 1)`, `f 300000` (ocamlopt's goes to 500,000, then says `Stack_overflow`); mini-ld by mini-ml linking mini-cc | Segmentation fault, nothing said | a call takes 32 bytes of the system's stack (8 MB), ocamlopt's 16. Rewritten where it was met: `List.concat_map` (OCaml 4.14's), `Link.load`'s `@`. Left: `List.map`, `@` and the others are OCaml 4.14's, a call for each element; the frame to halve, or the limit raised by the runtime, and the overflow said |
| `String.escaped`, `Char.escaped`, `%S` | `String.escaped "\r\b"` | `\013\008`, OCaml 4.14 writes `\r\b` | ocaml-light's; fixed 2026-10-02 (mini-lex's output differed by who built it) |
| mini-ld built by mini-ml | linking mini-cc (1 MB) | 18 s, dune's about 4 s | open: where the time goes not looked at |
| `run.sh 5` with `LIVE=1` | | every program `FAIL: ocamlopt` | needs `/tmp/ix-ocaml-light-arm`, which /tmp's cleaning removes (`kernels/ocaml-light.sh arm`) |

Fixed the day they were found, each with its test:

| what | it did | test |
|---|---|---|
| `=`, `<` on floats | `compare`'s order: `nan = nan` true, `x <> x` false for a nan | `floats.ml` |
| `-. x`, `abs_float` | `-. 0.0` was `0.0`; a nan negated changed its bits (goken.md, 28) | `floats.ml` |
| `ceil`, `floor` | a zero result without its sign (goken.md, 29) | `floats.ml` |
| `%ld` in a format | typed as an `int` (the `l` a flag); `%Ld` refused | `formats.ml` |
| `%S` | typed, then `bad format` when run | `formats.ml` |
| `sys_open` | its flags ignored: every file opened to be written, none read | `files.ml` |
| a call without labels of a function with some | `f 1` for `let f ~a b`: passed by position | `labels.ml` |
| `-7L` | read as the negation of `7L`, not a literal | `boxed_ints.ml` |
| `let f : t = fun x -> ...` | not generalized: the annotation hid the function from the value restriction, so `f` had the type of its first use | `formats.ml` (`error`) |
| `let rec f : t = function ...` | "let rec f: only functions" | `constructors.ml` (`count`) |
| mini-cc `-simple -O` | the registers given followed `Hashtbl.fold`'s order: not the same code by OCaml's stdlib and by ix's (found when mini-cc was built by mini-ml); sorted | `mkfiles/check.sh` |
| mini-ml's runtime | "out of memory" at 64 MB a half: a link of mini-ld's needs 150; 512 MB on 64 bits | `mkfiles/check.sh` (mini-ld links mini-asm) |
| a `# 1 "file"` as a file's first line | "illegal character '#'": the rule wanted a newline before it (ocamllex's and ocamlyacc's files start so) | (the census: `database/sql/Sql.ml`) |

Known, not a bug: mini-5i does not run glibc's programs (gcc's):
their SIMD and more are beyond its subset (plan_arm.md).
| `sqrt` in a program built by mini-ml | mini-5i built by ix, `MINI5I=_mk/7/machine/mini-5i machine/tests/random_blocks.py -64fp 100 30`: `fsqrt` gives `3fe6a09e667f3bcc`, the CPU `...bcd`; of a negative, `7ff0000000000001`, the CPU `7ff8000000000000` | the last bit sometimes, and another NaN | the runtime calls the C library's `sqrt` (goken's `port/sqrt.c`, in software), OCaml's is the processor's. Fixed 2026-10-02: on arm64 the start object has `ml_fsqrt`, the processor's `FSQRTD` (written by `Gen`, as `ml_callback`: still no assembly file), and the runtime calls it; on arm the C library's still (its floats there are not the processor's yet); by gcc, libm's. mini-5i built by ix is then the CPU on `-vfp` (300 blocks), and on `-64fp` but the row below |
| `Float.fma` in a program built by mini-ml | mini-5i built by ix, `MINI5I=_mk/7/machine/mini-5i machine/tests/random_blocks.py -64fp 300 30`: one block of 300, `fnmadd` gives `0000000000000000`, the CPU `8000000000000000` | a zero's sign, at the range's end | `lib_core/base/Float`'s `fma` is computed (two floats for the product, rounding to odd), "not for the ends of the range" as it says: a product's low part below the smallest float is lost. OCaml's is the C library's, the processor's instruction. Open: `FMADD` as `ml_fsqrt` is done, when mini-ld has the instruction |
| tiny programs built by ix | `mini-mk` in `tiny/`, then each test with the program from `_mk/7/tiny/` (`V=... tiny/tests/TinyVCS_test.sh`, `T=... tiny/tests/TinyCPU_test.sh`...) | FAIL: tiny-vcs, tiny-cpu, and through it tiny-c, tiny-ml, tiny-machine | fixed 2026-10-02, three causes, the three rows below; the twelve tests are in `mkfiles/check.sh` |
| an index out of bounds | `let rec go i = if a.(i) = x then i else go (i + 1)` under `match ... with exception _ -> None` (tiny-cpu's search of a table) | "Fatal error: out-of-bound access in array or string", the program ended; OCaml raises `Invalid_argument "index out of bounds"` | the runtime was ocaml-light's ocamlopt's on arm64 (a fatal error); now OCaml's exception, made once at the start (the generated code calls without the value stack's top: nothing may be allocated then). tiny-ml keeps the fatal error: `tests/tiny/array_bounds.tiny-ml.out` |
| `Open_append` without `Open_wronly` | `open_out_gen [ Open_append; Open_creat ] 0o644 f`, then `output_string` | the file opened to read: nothing written, no error (tiny-vcs's store stayed empty) | OCaml's flag for `Open_append` is `O_APPEND \| O_WRONLY`; the runtime looked at `Open_wronly` only. Fixed 2026-10-02 |
| `Sys.rename` in a program built by the mkfiles | any rename | SIGILL, in goken's libc's `dirfwstat` (`~d->mode`) | bugs/goken.md 27: 7c's `~x` of a 32-bit unsigned is `EORW $0xffffffff`, which 7l, and so mini-ld, encoded as an undefined instruction. `tests/run.sh`'s libc is by goken's 7c with its optimizer, which does not write it: only the mkfiles' (mini-cc) had it. Fixed 2026-10-02 in mini-ld: 32 bits of ones as the register forms (`MVNW`, `MOVW`) |
| a program built by mini-ml, under mini-5i | `bin/mini-5i _mk/7/assembler/mini-asm -m 7 -o x.o lib_core/libc/arch/arm64/main9.s` | `openat` says ENOENT, mini-asm prints the file's name and exits 1; under the mini-5i built by ix, "out of memory" (the program's heap is 1 GB of bss, mini-5i's own 512 MB) | open: plan_mkfiles.md's step 4 |
| an uncaught exception's name on arm | `let () = ignore (String.sub "abc" 2 5)`, `run.sh 5` | `Fatal error: uncaught exception ("String.sub")`, no name; `Printexc.to_string` of it a segmentation fault | the runtime kept each predefined exception's name in 4 words: enough for 16 letters on 64 bits, not on 32 (`Invalid_argument`, `Division_by_zero` ran into the next). Fixed 2026-10-02: 8 words |
| the runtime by gcc (`GAS=1`) | `GAS=1 run.sh 5` | did not compile from `c5bf4fc` (mini-xv6 by ix) to this fix: `mlvalues.h`'s `#define NULL nil`, for the kernel's C, against `gnu.h`'s `#define nil NULL` | not in `make test`. Fixed 2026-10-02: the definition for mini-cc only |
| a large unit's object, by mini-ml built by mini-ml | `mkfiles/fixpoint.sh`: its second build stops at `machine/arm64/Arm64.ml` (52,000 lines of assembly); `_mk/7/languages/ml/mini-ml ... Arm64.ml` | exit 1, nothing said | the runtime's Marshal grew its buffers by the C library's `realloc`, and goken's `malloc` (`port/minimal_malloc.c`, "a temporary placeholder") gives 64 MB in all and takes nothing back: past it, `abort()`. Fixed 2026-10-02: Marshal's buffers are the system's (mmap, munmap), given back when one grows. Left: a channel is still `malloc`'s (4 KB that a close does not give back: 16,000 files opened is the end), and the library's `abort` says nothing |
| mini-asm and mini-ld built for arm | `mini-mk O=5`, then `_mk/5/assembler/mini-asm -m 7 kernels/steps/step0/hello.s` and `_mk/5/linker/mini-ld -m 7 -H0 -T 0x80000 -E _start` (under qemu-arm) | the image's first word `553800a0`, on arm64 `d53800a0`: the top bit lost | an OCaml int has 31 bits in a 32-bit program, and the linker makes instruction words (32 bits) and arm64's addresses in ints. Fixed 2026-10-03: the linker's words are int32 (plan_mkfiles.md, step 4). Left on a 32-bit host: an address or a size of 1 GB and more (Mach-O's text at 4 GB; an arm64 program of mini-ml's, whose bss is 1.1 GB), still ints; mini-cc and mini-ml on arm write the same assembly as on arm64, and mini-rc, mini-ed, mini-mk, mini-chidb pass their tests |
| a function of 8 parameters, for arm | `mini-ml -m 5` on `linker/CLI.ml` (`link`, 8), `languages/c/CLI.ml` (`compile`, 9), `builder/Mkfile.ml` (`add_rules`, 8), `machine/arm64/Arm64.ml` (`bitfield`, 8) | "ml_curry8_6: an expression too deep", "9 parameters" | arm has 8 registers for the stack machine: the closure and 7 arguments. ix rewritten 2026-10-02 (two parameters in a pair, or a flag); the message says so. Fixed 2026-10-22: the arguments past the registers on the value stack, in the callee's slots (Gen), and a function of more than seven its unit's own curry functions (Lower): no limit but an expression's depth |
| a signal between two system calls | `shell/tests/corpus/sigint.rc` with mini-rc built by ix (`_mk/7/shell/mini-rc`), 200 runs on a machine with every core busy | 2 runs of 200: no "caught interrupt", "not reached" printed, exit 0 (found by GitHub Actions' whole suite, `FAIL mini-rc: FAIL sigint`) | the runtime only notes a signal, and the stdlib ran the handlers when a system call came back interrupted (EINTR): a signal arriving between two calls interrupts none. Now asked after every call of `Unix`'s (`check`), the runtime answering at once when none is noted: 600 runs of 600 |
| mini-9pi: a process listed twice by `ps` | `kernels/9pi/tests/session-d.cmds` under mini-qemu, 96 runs side by side (`make -C kernels/9pi run-mini-d`): `ps \| grep plumber` | 1 run of 96: plumber's second process (pid 50) on two lines | a directory is read in several reads, by position, and `#p`'s entries were asked again at each read, in the slots' order: a process started in an earlier slot in between (the pipeline's `grep`) shifted them by one. Now `#p`'s entries are taken at a directory's first read and kept to its end (`Sysfile.syspread`, the channel's `snap`): 192 runs of 192. Not for the other devices: a mounted directory's entries are 9P messages, and their number shows (plumber's two processes take turns) |
| a test that raced: `echo 1.5*2 \| hoc` | `kernels/9pi/tests/session-c.cmds` with the kernel built by ix (`mini-mk check` in `kernels/9pi`), 40 runs side by side | 20 runs of 120: `echo: write error: write on closed pipe` after hoc's suicide | not a bug of the kernel's: hoc dies of its undefined instruction (as on the C 9pi) before or after echo has written, by the processes' order, which a slower kernel on a busy host changes. The session now says `hoc -e 1.5*2` (the C 9pi's answer recorded again: the same suicide, pid 47): 120 runs of 120. As `shell/tests/corpus/status.rc`'s `echo \| x=inpipe` |
| a grammar's action typed as another record, by luck (mini-chidb) | `database/sql/Parser.mly`: `{ $1 with alias = $2 }`, `$1` an `expression`; `alias` is a field of `Ast.expr` and of `Ast.table_ref`, the last defined; `make test-lite` after `72379fc` (a written type variable, `'expression`, is one type in a whole definition, as OCaml's) | "Parser.ml:248: this record has type Ast.expr but is used with type Ast.table_ref"; before that commit mini-ml took the record for a `table_ref` and said nothing: each action's `'expression` was a variable of its own, and the two records have the same shape | the record's type said, `($1 : Ast.expr)` (2026-10-05) |
| mini-9pi (the reference build): a thick line panics | a program that draws a line of thickness 10 on the draw device (`lib_graphics/tests/Hellodraw.ml`); `make check-draw` | `mini-xv6: panic: sqrt`: `kernels/lib_machine/libc.c`'s square root was a stub, and the draw device's `Memshape` calls it for a thick line and a disc | a square root there, by Newton's steps (2026-10-05) |
| the Pi4's kernels: an AArch32 process's first float is an undefined instruction | mini-rc (by mini-ml: it computes with the VFP from its start) as `/boot/boot`'s shell on the Pi4, `make BOARD=pi4 ix` in `kernels/9pi` | `boot 1: suicide: undefined instruction`, the boot process died; principia's C programs have no float at their start | `FPEXC32_EL2`'s EN at the start (`kernels/lib_machine/pi4/start.s`, `l.s`); mini-qemu's Pi4 has the register (2026-10-05) |
| mini-9pi: a USB device unplugged, and no device answers any more | QEMU, the image of `make ix-usb`, `-device usb-kbd,id=kbd -device usb-mouse,id=mouse`; QMP's `device_del` of the mouse (`make -C kernels/9pi check-plug`) | `usbotg: ep4.1 error` (the mouse's, as it should), then `ep3.1 error` (the keyboard's) and `ep2.0 error` (the hub's) twice a second for ever: the keyboard dead | `kernels/lib_machine/usb.c`'s `usb_transfer` starts a transfer on the controller's channel 0 and waits for it to halt; a transfer to a device that is gone does not halt in time, the channel stays enabled, and a channel still enabled starts nothing: every transfer after fails | fixed 2026-10-06: a channel found enabled is disabled first (HCCHAR's disable bit), and waited on |
| mini-9pi built by ix's tools (`mini-mk` in kernels/9pi) did not link | `cd kernels/9pi && mini-mk` after `8ac55c2` (2026-10-05: xix's `Chan` imported into lib_core/commons) | `mini-ld: files/Chan.ml:1: Chan.Init defined twice`: the kernel's `Chan` and the commons', both linked (the kernel links all of COMMONS); no check builds that kernel, so a day unnoticed. The same day's `Latin1` was missing from the mkfile's list too | fixed 2026-10-06: the kernel's module is `Kchan` (the author's name for it); `Latin1` and the new units in kernels/9pi/mkfile; `mini-mk check` passes |
| a check said to pass that did not: `make check-ix` after a file was added to the boot directory | `make -C kernels/9pi check-ix` after `962756f` (2026-10-06: `words=tests/words.txt` in `BOOTDIR_IX`) | stage B's session lists /boot: one line more than recorded, the check fails, and make stops before check-card. It was reported as passing for four commits: its output was read through `grep -E '^ok\|FAIL'`, which hides diff's lines, and not by its exit status | fixed 2026-10-06: `tests/session-ix-b` has the line; a check is read by its exit status |
| mini-9pi with the C pixels (`make PIXEL=c` in kernels/9pi) did not link | `make -C kernels/9pi PIXEL=c` after the graphical checks' rules came (2026-10-05) | `ld: cannot find build/pi1/gfx/ml_graphics.o`: the Makefile had `GFX` twice, principia's lib_graphics (the C pixels' sources) and, further down, `tests/graphics.py` with its options; make keeps the last, so the sources' wildcard was of a script's name. No check builds that variant | fixed 2026-10-06: the script's is `GRAPHICS` |
| mini-rio: the line typed after a program that read the keyboard ended was lost | in a window of mini-rio's: `hellorio`, `q` (it ends), then `echo back in rc` and Enter (`kernels/9pi/tests/win-new.steps`) | the line is shown and not run; the next one is. The session's recorded screens had it: its step typed `q` and Enter, and the Enter was what was lost, or not, by how fast hellorio ended (the session failed one run in three with the kernel's USB) | hellorio's read of /dev/cons was waiting when it ended; `P9_server` kept a read to be answered later for ever (a clunk of its file, a Tflush of its request did nothing), and the window gave it the next line | fixed 2026-10-06: `P9_server` forgets the waiting reads of a file closed and of a request flushed, and the answer's function says whether someone still waited (`Later of ((string -> bool) -> unit)`); `Window` gives the line to the next reader |
| mini-9pi: a directory made on the kernel's own FAT is a file | the image of `make ix-kernel` (no dossrv: `/mnt/fat` is `Kdos`), `mkdir /mnt/fat/made`, `ls -l /mnt/fat/made` (`kernels/9pi/tests/session-card-ixk.cmds`) | an empty file of that name, and `cp: can't create /mnt/fat/made/readme.txt: ... not a directory`. Nothing had made a directory there: ix had no mkdir before utilities/'s | `Kdos` looked for DMDIR at the permissions' bit 31 (`1 lsl 31`), which a Pi1's int does not have: `Systab`'s `perm_arg` gives it as the int's sign. The kernel's xv6 device (`Kfs`) made files only, whatever was asked | fixed 2026-10-07: both look at the sign |
| mini-asm: a long file is a stack overflow | `mini-mk` in `kernels/singularity` with four programs in the image: `images.s`, the programs as `DATA` lines, 278,857 of them (`mini-asm -m 7 images.s`; with one program, 70,000 lines, it passed) | `Segmentation fault (core dumped)`, nothing said; `ulimit -s unlimited` and it assembles | `Lexer_asm.preprocess` mapped the file's lines with `List.map`, a frame of the stack a line (OCaml 4.14's) | fixed 2026-10-07: `List.rev_map`, then `List.rev` (the lines still in their order: a `#define` is for the lines after it) |
| mini-git: `repack` loses a tag with a message | a repository with `git tag -a -m "the first version" v1` (`version_control/tests/repo.sh`), cloned, then `mini-git repack` in the clone and `git fsck --strict` | `error: refs/tags/v1: invalid sha1 pointer`: the reference names a tag object, which names the commit; `Packer` walked commits only, the tag object was in no pack and the loose objects are removed (and a commit that only such a tag reaches was lost with it). Unnoticed while `objects.sh` read ix's own repository, which has no tag | fixed 2026-10-07: `Packer.pack` packs a head's tag object and takes the commit it names as the head; `objects.sh` and `net.sh` read a repository they make |
| a test that failed in Docker only: `mini-ml compiles kernel` (`make build-docker`) | `languages/ml/tests/compile_ix.sh -v kernel` in a checkout without `kernels/9pi/build` and `_mk` | 3 files of 129: `Memchan` and `Memfont` (`unbound module Memdata`), `kernels/singularity/Process.ml` (`unbound module Programs`; this one on the author's machine too) | the two units that need the generated `Memdata` were left out by their path, which had changed (`lib_graphics/ocaml/` is `lib_graphics/lib_memdraw/`); mini-singularity's `Programs` is generated by its mkfile and the test knew nothing of it | fixed 2026-10-07: the path; a `Programs` of no name made by the test |
| mini-qemu: a framebuffer of 32 bits had its red and its blue changed places | `kernels/squeak` (the first kernel to ask the mailbox for 32 bits a pixel), its first screen dumped by QMP under mini-qemu and under QEMU: Squeak's blue title bars were orange under one | the screen's dump, and the window, with blue where the kernel wrote red; QEMU's `raspi4b` shows a pixel's first byte as red | `machine/raspberry/video/Framebuffer.ml` read a pixel as a word with red in its bits 16 to 23, and `Sdl_display` gave SDL the format `argb8888`: fixed 2026-10-07, both red first, as the model's 24 bits already were. Which the real board's firmware does is not known |
| mini-ml: an integer too large for the machine's int is another number, nothing said | `let m = 2147483647` and `Printf.printf "%d\n" m`, by mini-ml for arm (`languages/ml/tests/run.sh 5`: an int has 31 bits there) | `-1`. OCaml refuses the program ("Integer literal exceeds the range of representable integers of type int") | the lexer's number is the host's int, cut to the target's when the code is made. Found 2026-10-07 by the playground's `Lehmer` (2^31 - 1, its modulus), which made Tetris die at its start on mini-9pi's Pi1 | not fixed: mini-ml should refuse it for the machine it compiles for. `lib_playground/Lehmer.ml` keeps its state in a float |
| mini-ml on arm: an int divided by zero is a segmentation fault | `let z = ref 0` and `7 / !z` (or `7 mod !z`), `languages/ml/tests/run.sh 5` | `Segmentation fault`; on mini-9pi `suicide: sys: trap: fault read va=0x3fffffff`. On arm64 the quotient is 0 and the rest 7 (SDIV's: plan_ml.md says there is no `Division_by_zero`) | arm has no instruction to divide: the libc's routine is called, and of a zero it reads through a bad address | not fixed (found with the row above: its modulus was -1, a quotient of it 0, then a number modulo that) |
| mini-9pi's clock went slowly under a program that draws much | the image of `make ix-usb` and its card under QEMU: `date`, `tetris 'seed=1' &` (the playground's Tetris, a picture of 480 by 480 given to the draw device each frame), 30 seconds, `date` | 9 seconds had passed for the kernel; idle, 19 of 20. A game's pieces fell three times too slowly | a tick was counted each time the kernel looked at its timer and found it due (`Main.devices`: `incr Proc.ticks`, the timer set again from now): while it is in a long system call it does not look, and however many ticks were due, one was counted | fixed 2026-10-07: the ticks due are counted by the timer's own microseconds (`Machine.timer_now`: the Pi1's CLO, the Pi4's virtual count), 31 seconds of 30 |
| mini-9pi (the Pi1's): a process's floats were not kept through an interrupt | the playground's Tetris on mini-9pi (`make -C kernels/9pi check-tetris`, the session `tetris-bare` with 120 frames), under mini-qemu | one pixel of the 307,200 another colour than under QEMU and than the same frame on Linux (an edge's blend); which pixel, or none, by where the clock's interrupts fall | the trap frame had the integer registers and the PSR only (`lib_machine/pi1/start.s`'s `save_user`): d0-d7, which any function may change, were whatever the kernel or another process left in them when the interrupted one went on. No program of principia's computes with floats; every program of mini-ml's does | fixed 2026-10-07: d0-d7 and the FPSCR in the frame, saved at every trap from user mode and put back (`start.s`, `l.s`; `TF_WORDS` 34). **The Pi4's entry is to be looked at for the same** |
| mini-lex's lexers read a character past a token that nothing could lengthen | a lexer over `Lexing.from_function` giving a character at a time (mini-hoc's, built by ix: `printf 'read(x)\n42\nx\n' \| _mk/7/utilities/calc/hoc/mini-hoc`) | `4` then `2` for `1` then `42`: the newline's token was given only once the next line's first character was read, which read(x) then did not find; at a terminal, a line would have run when the next was typed. ocamllex's engine stops at a state with no transition | `Lexing.engine` asked for more input at the buffer's end whatever the state | fixed 2026-10-07: not from a state with no way out (+5 lines); `generators/tests/tokens.sh` as before |
| mini-ml: `tanh` of a large number is a NaN | `Printf.printf "%g\n" (tanh 1000.)` by mini-ml (`mini-hoc -e 'tanh(1e3)'` built by ix) | `nan` for 1 (and for -1 of -1000) | the runtime's `tanh` is its `sinh` over its `cosh` (goken's libc has none: bugs/goken.md, 25), two infinities past 710. Found by mini-hoc's fuzzer run on ix's build | fixed 2026-10-07: 1 and -1 past 21, as Plan 9's `tanh.c`. Left, and the C library's (Plan 9's own answers, not glibc's): `log10 0.` and `0. ** -1.` are NaNs, `sin` of pi is 0 |
| mini-ml: a format with a `*` is typed without the `*`'s argument | `Printf.sprintf "%.*f" 2 3.14159` by mini-ml (`utilities/text/awk/Cformat.ml`, the first program of ix's to write one) | "this function has type string but is used with type '_a -> '_b": the format's type had the float only, where OCaml's has an int before it for each `*`; lib_core's `Printf` already took them | `Typing.format` passed the `*` among the flags and added nothing | fixed 2026-10-07: an int for each `*` before the conversion's value (+5 lines) |
| mini-ml: `int_of_string "+5"` fails | `int_of_string "+05"` by mini-ml (an exponent's text, `e+05`, in mini-awk's `Cformat`) | `Failure "int_of_string"`; OCaml's takes a `+` | lib_core's `int_of_string` knows `-` only | fixed 2026-10-07: the runtime's `parse_int` passes a `+` (+2 lines) |
| mini-9pi under mini-qemu: a command run by awk's rc is not found | the card's image (`make -C kernels/9pi check-card`), under mini-qemu: `awk 'BEGIN { print "b\na" \| "sort"; close("sort"); print system("test -d /tmp") }'` (mini-awk gives the command to `/bin/rc -c`) | `sort: '/boot/sort' does not exist`, `test: '/boot/test' does not exist`: the rc that awk starts looks in /boot only. Under QEMU, the same image and the same line: `a`, `b`, `0`. A command that is rc's own (`"echo from rc" \| getline x`, `system("echo by system")`) is run under both | not known: the two machines differ by their timing only, so something read too soon (the environment's path, by an rc started from a program that is not rc?). Found 2026-10-07 by mini-awk's session on the card | not fixed: `tests/session-card-calc.cmds` has only rc's own commands under awk |
| mini-ld on arm: an ML function's `RET` after a tail call is another function's | `languages/ml/tests/run.sh 5 languages/ml/tests/modern/marshalled.ml` once Marshal was ML (2026-10-07): `Marshal.from_string` of any value, `42` | `Segmentation fault` at the return of `Marshal.item`, its value right. With `-nofollow`, or by GNU's as and ld (`GAS=1`), it runs | `Follow` (5l's xfol) followed a `B` to another function, mini-ml's tail call (`B f31_read_block<>(SB)`), and laid what was left of the caller after that function and those it reaches in turn: here after a C function's TEXT, which has a frame. arm's `RET` is rewritten by the frame of the TEXT before it (`Arm`'s autosize), so the ML function's became `MOVW.P 20(R13), R15`, popping 20 bytes it never pushed. 5c writes no such `B`; arm64's `RET` is one instruction whatever the frame. ix's own build links with `-nofollow` (mkprog): the tests' links only | fixed 2026-10-07: a `B` to a TEXT is not followed, it ends the flow (the 64 recorded executables the same, `golden.sh`) |
| mini-9pi on the Pi1: the processor's caches are never turned on | `kernels/lib_machine/pi1/start.s` (and `l.s`), read: the control register gets the MMU, ARMv6's format and the high vectors, nothing else | no emulator shows it (they have no cache to be without); a real Pi1 would run every instruction and every word from the memory, some thirty times slower than QEMU says. Found while asking why a game was slow, before the first boot on a board | never written: the boot was xv6 arm-pi1's, grown under emulators only | written 2026-10-08, **not run on a board**: `Machine.caches_on` (mini-9pi's `Main.caches`), and what the data cache asks of the kernel (`pi1/machine.c`'s comment: the translation tables and a program's pages written through, the framebuffer, the mailbox's request and the USB's DMA pages in memory that is not cached). The Pi4's start turns its caches on; whether its kernel does what they ask is not looked at |
| the kernel's `memmove` copies backwards, a word a turn, from one string to another | mini-qemu's profile of a game's frames (`kernels/9pi/tests/perf/steady.sh wolfenstein`): the samples inside `memmove`, against its disassembly | 11% of the kernel's and the game's instructions, in the loop that goes backwards; the loop forward had just been unrolled and nothing had changed | `if (dd < ss) forward else backward`: the destination after the source is "backward" also when the two do not overlap (an image's bytes to another image's) | fixed 2026-10-08 (`kernels/lib_machine/libc.c`): forward whenever they do not overlap, eight words a turn |
| the draw platform's loop sleeps a tick when it is late | a game whose frame takes more than a sixtieth of a second, on mini-9pi (`kernels/9pi/tests/perf/frames.sh wolfenstein`): the 40 frames' time against the sum of their parts | 10 ms a frame more than the update, the view and the showing | `Plan9_loop` asked its clock for 1 ms when the next tick was already due, and the kernel's sleep ends at its next tick, a hundredth of a second | fixed 2026-10-08: a sleep of 0 then (the processor given to who waits, and back) |
| `games/speed.sh`'s whole frame is one frame, and a collection more or less is a tenth of it | `games/speed.sh` after a change of mini-ml's that removes instructions: 105,085,138, then 84,293,420, then 104,757,478 | a number that goes up when the code got shorter; the plan's "not explained" of 2026-10-07 (a frame's change, 353,371 to 487,427) is the same | the frame is 2 frames less 1, and the collector, which copies all that is alive, runs in one or the other | not fixed in the script; measured as 6 frames less 1, by 5: 103,690,330 a frame (94,484,439 with `ML_HEAP=4194304`) |
| mini-9pi under QEMU: a key held in the emulator's window stays down after it is let go | a game played at QEMU's window some twenty seconds, the arrows held (the author, TinyCameltry: "typing nothing the screen is still rotating"); by a script, `kernels/9pi/tests/perf/held.py DIR cameltry 60 30` (the host's repeat, a press again thirty times a second; the game's flag `keys=on` says the keys of each `/dev/kbd` message) | with the fix off: 14 messages of 87 with two keys down where one at a time was held, and two keys down at the end | QEMU's USB keyboard keeps the keys' changes in a queue of 16, gives one a read, and drops what comes when it is full; `Usbdwc.epread` waited the endpoint's interval before each read, and usbd, which reads there, runs once or twice a frame beside a game: fewer reads than the 60 codes a second of a held arrow. A real keyboard says its whole state and has no such queue | fixed 2026-10-08: an interrupt endpoint that answered is read again without the wait (`Usbdwc.epread`), and the kernel's own reader asks again while it is answered, 16 times a tick at most (`Kusb.clock`); 0 of 82 and 0 of 83 with two keys, by usbd and by the kernel (`KIMG=kernel-pi1-ixk.img`), none down at the end |
| mini-9pi: the console does not echo after a program that asked for `rawon` | a game run at the console's prompt and quit (Ctrl-Q), then `echo hello` typed (the author: "when I quit one game, the echo of the key typed does not work anymore") | `hello` is printed, the line typed is not shown | `Devcons` turned raw off at `rawoff` only; a program that ends, or is killed, closes `consctl` without it (Plan 9's rule is the last close) | fixed 2026-10-08: `consctl`'s opens counted, raw off at the last close (`Devcons`) |
| the draw platform's frames a second are 4 for Tetris | `tetris` on mini-9pi, left alone (the author: "tetris still display 4 fps") | 4 where the two other games say 33 and 38 | the count was of the frames drawn, and a frame the same as the last is not drawn: Tetris's picture changes when its piece falls | fixed 2026-10-08: a frame made is counted, drawn or not (`Plan9_loop`; the meter, `stats=on`, has the drawn ones only): 60 |
| mini-9pi on a real Pi1: the SD card is not found | the card's image (`make -C kernels/9pi ix-usb card`) written to a card (to the whole device, `/dev/sda`, not its partition) and booted on the author's Pi1, 2026-10-08: the first boot of mini-9pi on a board | `sdmmc: card won't power up`, after the banner; no root, so no keyboard nor mouse | `Emmc` was written with the emulators only and gave the controller and the card no time: principia's `emmc.c` and `sdmmc.c`, which run on that board, wait a tenth of a second between two tries of the card's power-up (15 tries), 20 microseconds before each write of a register, 10 ms after the reset and around the change of clock; and the controller's clock was taken for QEMU's 50 MHz where the firmware is asked (the card's clock is that one divided: twice too fast if it is 100) | the waits by the timer, the clock asked of the firmware (`Machine.clock_rate`, the mailbox's property tags), a command's timeout a second by the timer (it was a million turns of a loop); the card still read under mini-qemu and QEMU; confirmed on the board the same day (the next boot went on to dossrv, read from the card) |
| mini-9pi on a real Pi1 (the first model B, "Raspberry Pi 2011.12"): no keyboard, no mouse | the same card, a USB keyboard and a mouse in the board's two ports | the prompt comes and nothing typed is seen; no `usb/hub... usb/kb...` after the banner, only `#u/usb/ep1.0: dwcotg: port 0X0 irq 9` | three things an emulator does not ask, each found by reading principia's `usbdwc.c`, which runs on that board. (1) The controller was never started: an emulator's is ready, a board's is to be powered (asked of the firmware), reset, told to be a host, its queues sized; its port said nothing was plugged. The first fix was put in `usb_init`, which only mini-xv6 calls: mini-9pi's start is `Usbdwc.init`, and a boot was lost to it. (2) A model B's two ports are an onboard high speed hub's (the LAN9512): a keyboard behind it is reached by split transactions, which the driver did not have. (3) A descriptor behind a hub was read in one transfer, and a split is one packet: 8 bytes of a keyboard's 34, no interface seen, nothing said | fixed 2026-10-08, the author: "it works !!!!": `usb.c`'s `controller` (called by `Usbdwc.init`: `usb_controller`), its split transactions in `usb_transfer` (none under QEMU, known by its controller's version, as principia), `Usbdwc.ctltrans` a packet at a time; a hub port's reset given 100 ms and a new address 10 (`Usbbus`), whose steps can be said (`Usbbus.verbose`). Under QEMU a keyboard and a mouse behind a `usb-hub` are found, `check-plug` and `held.py` as before |
| mini-9pi on a real Pi1: programs die at boot when the caches are on | the same card, once the SD card was found, `Main.caches` true (`card.img`) | `dossrv 30: suicide: sys: trap: fault read va=0x3ffffffe pc=0xfffffffc` then `mount: mount /mnt/fat: i/o on hungup channel`; another boot, `panic: boot process died: sys: trap: fault read va=0x30203032 pc=0x30203030` (a jump to text: "00 0"). With the caches off (`card-nocaches.img`) the boot is clean and the games run, at 5 frames a second | the card's blocks read wrong, not the caches themselves (the boots before the card was found had the caches on and reached the prompt). `Emmc.bio` waited for each block on Status's bit 11, a state, which is still there a moment after a block's last word; a processor thirty times faster with its caches is back before it falls, and reads a block that is not the card's. Principia's `emmc.c` moves the bytes by DMA and has no such loop | fixed 2026-10-08, the board booting clean with the caches on (the author: "it worked!"): each block waited on the Interrupt register's bit 5 (4 to write), written back before the block is moved (`Emmc.bio`); mini-qemu's controller says these two bits (`Sdhost`), QEMU's did. The caches' code (`machine.c`, written without a board) was right |
| mini-9pi on a real Pi1, the caches on: programs die when they start others | the card of 2026-10-08 (the afternoon's, the card's blocks read right), `rio` then a window, or `ls` at rc's prompt | `rio: suicide: sys: trap: fault read va=0x35 pc=0x103ee4` (the collector, `gc_full_major`), another boot `pc=0x10a0e0` (`ux_strings`, the runtime's, at an exec), `rc` at a plain `ls`: each given a value that is no pointer; the games alone ran, at 22 frames a second; nothing with the caches off | a page of code written by the kernel (a program's page read from its image, a page copied at a fork) was cleaned to memory and taken out of the instructions' cache a line at a time (`cache_sync_range`), with no wait for the write buffer: the instructions' cache reads the memory, and could take what the page was before. Principia's 9pi, which runs there, has only the whole instructions' cache emptied (`cacheiinv`), and both caches at each change of process; Linux waits, then empties all of it (`v6_coherent_kern_range`). Which of the three things changed was the one is not known | fixed 2026-10-08 (the author: "it works! and it's reasonably fast! under rio too!"): the lines cleaned, the write buffer waited for, all of the instructions' cache and the branch predictor emptied; the predictor at each change of process too; a clean waits (`start.s`, `l.s`). 9pi's way, both caches at each switch, is there when asked and was not needed (`Machine.caches_careful`, `Main.careful`) |
| mini-ml, for arm: a function of eight parameters is compiled, and the program does not link | `editors/drscheme/DrScheme.ml`'s `text_view ~x ~y ~rows ~top s color_of shades caret` (the playground's text), `mini-mk O=5 OS=plan9` there, 2026-10-08 | `mini-ld: undefined: ml_curry8_0`; a function of ten (`Bigbang.big_bang`) is refused with "10 parameters (at most 7: group some in a tuple)" | `Gen.func` refuses `fn.nparams > m.nregs` (8 on arm) while its message and the start object's curry functions (`Lower.curry_funcs (m.nregs - 1)`) stop at 7: a closure of eight has no `ml_curry8_0`. Not fixed in mini-ml (a function of eight that is only called by its name may link today); the two programs were rewritten: `text_view ~at`, `big_bang`'s handlers a record. Fixed 2026-10-22: the arguments past the registers on the value stack, in the callee's slots (Gen), and a function of more than seven its unit's own curry functions (Lower): no limit but an expression's depth |
| mini-drscheme (the playground's text, its TinyDrScheme): a line typed fast at the prompt is not run | on mini-9pi under mini-qemu, `kernels/9pi/tests/drscheme-bare.steps`: `(map sqr (list 1 2 3))` and Enter typed, a frame there longer than a key; on Linux, `DrScheme.exe -dump-frame 100 f.ppm -script 'Control:3-5,t:4,Escape:60,type((map sqr (list 1 2 3)):70,type()):71,Enter:71'` | the line is shown whole, the caret goes to the next line and no value comes; with the whole line and Enter in one frame, an empty line is run and the text lost | `update` asked whether the line was whole before the frame's typed text was in it: with the last parenthesis in Enter's frame it was not. Fixed here (Enter takes the frame's typed text first); the playground's `apps/devtools/TinyDrScheme.ml` has it still, where a frame is 16 ms and no key is that short |
| the playground's platforms on mini-9pi (`Plan9_loop`): an Enter typed after a line comes before the line's end | mini-drscheme in a window of mini-rio's of 880 by 750 under mini-qemu, `kernels/9pi/tests/drscheme-win.steps` at 1024 by 768, 2026-10-09: `(map sqr (list 1 2 3) )` and Enter typed at the prompt, 0.3 s a key (`make -C kernels/9pi run-drscheme-win-mini`) | the line is broken after `(list 1 2`, its end is on the next line, nothing is evaluated; under QEMU it is run. A trace of the loop's events (the characters typed, the kbd's messages): the kbd's messages of the whole line, `Shift,0,Enter` among them, then the characters ` 1 2 3) )` and the newline, one a read | a key's down and up are `/dev/kbd`'s messages and what is typed `/dev/cons`'s characters: two files, a process reading each, and the loop takes what each has when a frame ends. Nothing orders one against the other; where a frame is seconds and rio gives the window a character a read, the kbd is nine characters ahead. The fix of the row above (Enter takes the frame's typed text) held only within a frame | fixed 2026-10-09: the keys that edit a text (Enter, Backspace, Tab, Escape) are taken from the console's characters, where they are in their order, a key down from its character to the next tick, as without a kbd; the kbd's messages of them are left (`Plan9_loop.edits`). The arrows and the letters stay the kbd's: a game holds them. An arrow typed among characters can still be out of its place |
| tiny-kernel: a program of the image's end is wrong when the image passes 1 MB, nothing said | `tiny/TinyKernel/boot.img` with one more program (a traced tiny-windows of 150 KB after the nine others, the image 1,070,000 bytes), that program run, 2026-10-08 | `ml: 2: trap 2 at 132924, 327936: killed`, at another place each build: an instruction that is not the file's | the kernel's stack of values was at 1 MB (`runtime.c`'s `VSTACK`) and the image's files are in memory from the kernel's end: the last one's bytes past 1 MB were the stack's by the time it was read. The nine programs were 920,000 bytes: nothing checked | fixed 2026-10-08: the stack at 1.5 MB, and the Makefile refuses an image that reaches it |
| mini-ml's runtime: `float_of_string` refuses a number with underscores, which OCaml's passes, so mini-ml built by mini-ml refuses a float constant written with them | `echo 'let x = 1_000.0' > f.ml`, compiled by the mini-ml of ix built by ix (`_mk/7/languages/ml/mini-ml -m 7 -I lib_core/core -o f.7 f.ml`); `make test-fixpoint`, its second build, since `tiny/TinyMachine.ml`'s `let rate = 8_000_000.` (GitHub's test-all, 2026-10-08) | `f.ml: float_of_string`; the fixed point: `FAIL build 2: TinyMachine.ml: float_of_string` | `languages/ml/runtime/floats.c` gave the string to `strtod`, which stops at `_`; mini-ml reads a constant's text with it (`Gen`, `Lower`), and dune's mini-ml has OCaml's. Fixed 2026-10-09: the underscores are passed before `strtod`; `tests/modern/floats.ml` has such numbers |
| mini-office on mini-9pi: a click on a menu of its bar does not show the menu's items | `office 'fps=off'` on the bare screen under QEMU (`make -C kernels/9pi expected-office-bare`, with the steps of 2026-10-09: Document clicked, a line typed, the mouse on File at 197, 21 of 1024 by 768, the left button down a second and up), 2026-10-09 | File is drawn as the mouse over it, and no item under it, 4 seconds and more after the click; a click where Save would be then puts the caret in the page's text. The same clicks before it work (Document on the start screen, the page's text, its header). On Linux the menu opens, by a click of one frame and by a press of ten (`Office.exe -dump-frame 30 f.ppm -script 'at(-360;30):1-2,click:1,at(-410;472):3-30,click:10-20'`) | `Gui` (lib_playground/apis): its frame is opened by an update's first widget and closed by a view only, and a platform with a window gives several updates, the ticks due, before one view (`Plan9_loop`, the SDL platform: the playground's give one). The first update's mouse was all the updates': a click opened the menu and the next update closed it. On Linux too, in the window (the author, 2026-10-09: "the menu disappear almost immediately"). Fixed 2026-10-09: a frame is opened for each update, known by its time, and each tick has its own time; `office/tests/Unit_menu`. Not run again on mini-9pi |
| mini-9pi's keyboard: Control and an F key puts a control character on the console (Control-F9: a carriage return), as Plan 9's table | `turbopascal` in a window of mini-rio's under QEMU, Control-F9 (`kernels/9pi/tests/graphics.py`'s `('key', 'ctrl+f9')`), 2026-10-09 | the program ran (Control known from `#c/kbd`) and a line was broken at the cursor too: the text modified, a line more above | `Kbd.kbtabctrl` had Plan 9's control characters at the F keys' scan codes (0x3b to 0x44: 5, 6, 7, 4, 5, 6, 7, 0xc, 0xd, 0xe), and `/dev/kbd` and `/dev/cons` are two files nothing orders: the carriage return could not be told from Control-M's, before or after the message that says F9 is down. Fixed 2026-10-09: with Control an F key is its rune, as without (`Kbd`, after the table); `make -C kernels/9pi check-turbopascal`'s window session has Control-F9 and the cursor's line after it |
| `Redraw` (a frame drawn by what changed): mini-office's picture is not the one drawn whole | `_build/default/office/Office.exe -dump-frame 3 e.ppm -fixed-time 1000 -script 'at(-360;30):1-2,click:1,at(600;-600):3-20' seed=1 redraw=each`, and the same without `redraw=each`, 2026-10-09 | the two files differ from the third frame (the start screen left for a document); after a sheet dragged 190 frames, 779 pixels of a million, the first at 87, 20 and 198, 20: the menu bar's row. What a window shows (SDL, mini-9pi's platforms) is the first. The games', mini-drscheme's and the examples' sessions with `redraw=each` have the sums of those without (`frames.sh`) | fixed 2026-10-21. Not the boxes (a box cut from a drawing of the whole: the frames the same): `render_region` put the box's origin in the transform, `width/2 - x0` where `render` has `width/2`, and `p + 433` and `p + 512` round apart in their last bit, a rectangle's border at 21.0 at 20.99999 (its pixel 21, not 22), a letter's place at a quarter's boundary a pixel over. Now a framebuffer can be a part of a window (`Framebuffer.part`: its place and the window's size), `Fill`, `Line` and `Blit` bound what they compute by the window, `fill_span` and `get_rgb` alone move a pixel into the part; `Redraw` draws a box by `render` (`render_region` gone). The third and 190th frames the same both ways; frames.sh's sessions with `redraw=each` too. (It was so before `Redraw`'s shapes alike at both ends were left out.) |
| mini-turbopascal on mini-9pi (`hosts/draw/Window`): the whole screen made again and compared twenty times a second, a key or none | `turbopascal` on the bare screen (51 rows of 113), an arrow held, 2026-10-09 (the author: "under mini-9pi things are too slow right now; the arrow key is slow") | the cursor follows the key late | the loop painted `if !drawn != Some !model`: a `Some` made there is never the one kept, so every tick (0.05 s) was a view and a comparison of 5,763 cells, some 200 ms of them under QEMU: the program never waited. Fixed 2026-10-09: the model itself is compared (`m != !model`), the keys there already are taken before a screen is painted, the tick is an alarm asked again when it came; `turbopascal -time` says a painting's milliseconds |
| lib_core's `Filename.basename` and `dirname` were OCaml Light's, not OCaml 4.14's, for a name that ends with a slash | `Filename.basename "d/sub/"`: `sub` by OCaml, `""` by a program mini-ml built (and `dirname "d/sub/"`: `d`, against `d/sub`; of `""`: `.`, against `""`), 2026-10-09: mini-emacs's file names completed (`editors/emacs/tests/keys.sh`'s find-file-names said `sub/` by dune's build and `/` by mini-ml's) | a program's answer differs by who built it | `lib_core/system/Filename.ml` took the text after the last slash. Fixed 2026-10-09: the two as OCaml 4.14's `generic_basename` and `generic_dirname` |
| mini-5i has no `statx` (system call 397): a program for arm that lists a directory or asks what a file is gets nothing | `editors/emacs/tests/keys.sh -5` (mini-emacs-tty for arm under mini-5i, 2026-10-09), `C-x C-f =d Tab`: `mini-5i: unimplemented system call 397`, twice, and `[No match]` where the directory's names are completed | `Sys_plan9.dirstat` and `dirread` fail under mini-5i (mini-ls would too); on arm64, run as it is, they work | `machine/`: the system call is not among those passed to the host. Not fixed: keys.sh -5 leaves out the three sessions that complete a file's name and the emulator's lines |
| the playground's platforms on mini-9pi (`Plan9_loop`): an Enter (or Backspace, Tab, Escape) that comes with typed characters in one tick is lost by a program that takes what was typed or else the key (TinyOffice's text), and two of them in one tick are one | `office 'fps=off'`, Document clicked, `Typed on mini-9pi.` and Enter typed by `kernels/9pi/tests/graphics.py` under QEMU, 2026-10-09, after the page's layout was kept (a frame short enough for the tick to have both) | the line is not broken: `Typed on mini-9pi.TinyOffice`; the session recorded before had it broken | fixed: a key that edits is a tick's only key, the tick given before it when something was typed or edited since the last (`on_keys`); the SDL platform's loop is as it was |
| mini-office on mini-9pi: letters of the body's size miss strokes | `office 'fps=off'`, Document clicked, on the bare screen of 1024 by 768 under QEMU (`kernels/9pi/tests/office-bare.steps`, its step 3), 2026-10-09 | "the first of the five kinds. The sheet" reads as "lne li~st of the 'ive kirds. The sneet"; the title's bold letters are whole | fixed in the draw platform: a turned rectangle thinner than a pixel and a half is a line of the device's, an upright one of no pixel is one pixel wide (mini-drscheme's buttons had no left side, TinyWolfenstein's map half its rays, by the same). A letter is its strokes' segments, each a turned rectangle of the pen's width (`Stroke_text.glyph`: a sixteenth of the size, under a pixel there), which the draw platform gives the device as a polygon to fill: one thinner than a pixel fills nothing where no pixel's centre is in it. The software renderer (Linux) covers by samples and shows them grey |
| mini-emacs on mini-9pi showed its first screen and nothing after: no key seemed to do anything | `emacs` under mini-9pi, C-x C-f, Alt-x (the author, 2026-10-09: "the C-x C-f didn't seem to work, Alt-x neither") | the keys were taken, the screen not painted again | `lib_terminal/hosts/draw/Window_draw` paints when the model is another value than the one shown (`m != !model`, for mini-turbopascal, whose model is not changed in place); mini-emacs's model was its top window, one value changed in place: never another. Fixed 2026-10-09: `Top_window.program`'s model is a box made again after a key or a new size, the same after time alone (a unit test says so). Not seen under mini-9pi by the one who fixed it |
| mini-emacs on mini-9pi: an arrow held goes on after it is let go, and the next key comes seconds later | `emacs` under mini-9pi, the down arrow held "for a while", then the up arrow (the author, 2026-10-09: "If i Put the arrow key down for a while and then stop, it still continues to go down; and if I say up it will do it only after a few seconds"); on Linux, `mini-emacs-tty -nocache -keys '51x113 C-n C-n ...' tiny/TinyML.ml` (40 of them) for arm under mini-5i: 1,900 ms a key | every key honored, late | each key was the frame's rows made again from the text, twice (once to know whether the point is shown), and its colors; a key repeats thirty times a second. Fixed 2026-10-09: a frame keeps its rows and what they were made of (`Frame.cache`), a key that moves the point in what is shown costs the point's place and the status line, and the rows are taken from the screen they are on (`Curses.take`): 140 ms under mini-5i, 0.5 ms by mini-ml's code on arm64 (7.0 before), 0.2 by OCaml's (2.0); `-nocache` is the way before, the same screens (`tests/keys.sh`). A key that changes the text, or scrolls, is a screen made as before. Not seen under mini-9pi by the one who fixed it. `docs/notes/notes_keyboard.md`: this one among twelve |
| `Zlib.crc32` and `crc32_sub` are wrong where an int has 31 bits (arm, by mini-ml): the polynomial, `0xedb88320`, does not fit in one, and a shift right then brings down bits that were lost | mini-page for arm under mini-5i on a PNG file (`mini-mk O=5` in `apps/page`, then `mini-5i _mk/5/apps/page/pageview -t lib_graphics/pdf/tests/data/shapes-1.png`, 2026-10-09, with `Png` checking a chunk by `crc32_sub`) | `PNG: bad CRC in chunk IHDR, the file is corrupt`; arm64's and OCaml's read the file | `lib_compression/Zlib.ml`. **Fixed for a PNG**: `Zlib.crc32_halves` (the CRC as its two halves of 16 bits, computed by halves), which `Png` reads and writes with; the same file then reads on arm, its frame OCaml's to the byte. **Fixed whole 2026-10-10**: `crc32_sub` and `crc32` are gone, `crc32_halves` is the only CRC, and `version_control/Pack` writes a pack index's CRCs by it (`git verify-pack` and `fsck --strict` accept the index, `objects.sh`). **The same in `Zlib`'s Adler sum**, found reading it and not seen fail: `(b lsl 16) lor a` in an int, then `Int32.of_int` of it for a stream's last four bytes, loses the top bit on arm (a deflated stream's trailer wrong for another program whenever `b`'s two top bits differ); it is its two halves now, written and compared so. Checked on arm under mini-5i: mini-office's File > Export (a PDF's streams deflated) writes OCaml's 181,060 bytes, 8 min 38 s there. **Not checked: mini-git for arm.** It builds (`mini-mk O=5` in `version_control`) and does not run under mini-5i (`unimplemented system call 323` at `init`, `397` at `add`), and has other places that take an int for 32 bits or more, read and not run: `Pack`'s `1 lsl 31` and `0x80000000` (an offset past 2 GB), `Packer`'s hash (`0x5bd1e995`, `0xffffffff`), `Delta`'s table of 32-bit constants, `Query.probe`. `tiny/TinyLibHost/ocaml/Zlib.ml` has the old Adler lines, untouched |
| lib_core's `Hashtbl.replace` never grew the table: one filled by `replace` keeps the size it was created with, and each of its buckets becomes a long list | 90,000 keys put by `Hashtbl.replace t [| i; j |] ()` in a table created with 61, by a program mini-ml built (2026-10-09, mini-datalog's relations): 100 by 100 keys 0.07 s, 200 by 200 1.7 s, 300 by 300 10.2 s; the hashes are all different (counted). By OCaml's build, whose `Hashtbl` is OCaml's: no time | a program built by mini-ml is slow where dune's build of it is not, by the square of a table's size | `lib_core/collections/Hashtbl.ml`: `add` ends with `if bucket_too_long ... then resize`, `replace` with a `TODO` in a comment (`h.size <- succ h.size; if h.size > ... then resize`), the record having no `size`. Fixed 2026-10-10 (the author: "let's fix bugs in Hashtbl if there are"): a new key put by `replace` grows the table as `add` does. And `find`, `find_all` and `remove` compared a key by `=` where `mem` and `replace` (and OCaml's) do by `compare`: a nan put was never found nor removed; by `compare` now. `languages/ml/tests/modern/hashtables.ml` (100,000 keys by `replace`: 16 s before, no time after). Not changed: `length` counts every binding at each call (OCaml's keeps the number); the table's order of iteration is not OCaml's |
| mini-5i has no `gettimeofday` (system call 78): a program for arm that asks the time is ended | `mini-5i _mk/5/languages/prolog/mini-prolog -g true` (2026-10-09, when mini-prolog asked the time at its start) | `mini-5i: unimplemented system call 78`, then `Fatal error: uncaught exception Unix_error(25, "gettimeofday", "")` | `machine/`: the system call is not among those passed to the host. Not fixed: mini-prolog asks the time only when `statistics/2` does, and takes the error as no clock (0) |
| mini-9pi: a process that asks for a page when none is left stops the machine: the kernel panics, the screen and the mouse freeze | `./mini-pi -g -q mini-9pi`, then in mini-rio `page shapes.pdf` (the author, 2026-10-10: "the whole thing froze; even the mouse cursor does not move", "the kernel should handle that situation"); without a window, `make check-hog` in `kernels/9pi` on the kernel of before (six `hog 60` at once) | `panic: an exception in a fault: Error("virtual memory allocation failed")` | `kernels/9pi/init/Main.ml`'s `fault`: `Fault.fault` raises `Error enovmem` when `Mmu.kalloc` has no page, and only `eintr` was caught, the rest going to `guard`, whose answer to any exception is a panic. Fixed 2026-10-10: the process is ended by a note (`sys: trap: fault: virtual memory allocation failed va=...`), its pages given back; `make check-hog` (new, `tests/hog`, 10 s under QEMU): three of six ended, the shell answers after, `hello` runs; the same check on the kernel of before shows the panic. **Not fixed, not looked at**: why mini-page asks so much for a file of 12 KB (thought: a clip's mask, an array of floats each a block by mini-ml, and the collector's two halves; `plan_pdf.md`'s memory); no page left inside a system call (fork's copy: `Error` goes back to the caller, pages already copied not given back, read and not tried); the kernel's own heap; a swap (the author: "first we should add a swap", "the card could have a file or partition for the swap"): none, though the boot line, Plan 9's, says "1696M swap"; not run under mini-qemu nor on the Pi 1 |
| mini-9pi: mini-page on a PDF file of 12 KB is ended for want of a page, on the bare screen, before it has drawn anything | `page /lib/pdf/shapes.pdf` under `./mini-pi -g -q mini-9pi` (the author, 2026-10-10: "page shapes.pdf still fail on mini-pi", "I was running page outside rio"); a scripted screen session under QEMU shows it, the note within 8 s | `page 39: suicide: sys: trap: fault: virtual memory allocation failed va=0x6f9e000` (its heap past 110 MB) | two things, neither mini-page's drawing: the processes had 192 MB of the board's 512 (the kernel's own memory ended at 256 MB, never measured, and the pages stopped at 448); and `Plan9_loop.run_app` sets the collector's `space_overhead` to 700 for every Playground program on Plan 9 (a game's setting: the heap eight times what is alive), so a program with megabytes alive goes to its two halves of 64 MB at once; Linux's platforms do not set it, and no measure there showed it. Fixed 2026-10-10 by the first: the kernel's memory ends at 96 MB and the pages go to what the firmware gives the ARM (352 MB under QEMU, 400 on the board); the page is drawn, `q` leaves, the kernel has 30 MB taken after. **Not changed**: the collector's setting (a program that is not a game still takes 128 MB there); `Keyboard.held`'s and the clock's processes are forked before the program's init now (a fork copies what is touched), which changed nothing seen. **Not explained**: the 55 MB between mini-page's 134 and the 192 that were not enough. Not run on the Pi 1 |
| mini-qemu by js_of_ocaml (the page, node): a kernel with nothing to do runs its idle loop for all of the host's time | `node Boot_bench.bc.js -ips 6 -keys rio_ -idle 30 kernel-pi1-web.img card.img` against the same natively, 2026-10-11 (the author: "running rio is not really usable; even moving the mouse and the cursor is slow") | 5.8 million instructions for a second of the board's with rio waiting, 0.5 natively; in the page the status never went under 3.8 million a second | `Systimer.until_next`: the distance to a compare was `(c - lo) land 0xffffffff`, which under js_of_ocaml (an int is the 32 bits) masks nothing, so a compare behind the clock (the three no kernel sets: 0) is a negative int and `min` chose it: each wait for an interrupt skipped 1 microsecond where it could skip 10,000. Now `Bits.mask32` and `Bits.ult32`; `advance`'s test of a compare reached the same; the counter's high word read as the low one (`lsr 32` is `lsr 0` there): 0 now |
| mini-qemu's page: the board would stop after 35 minutes | read in `MiniQemuWeb.ml`, not waited for, 2026-10-11 | (not seen) | the frame's loop ran "until `Board.now` is `due`", an address of time: the board's microseconds are an int, 32 bits under js_of_ocaml, negative after 2^31 of them, and `due` then wraps before `now` does. Now a count of microseconds from the turn's first |
| mini-9pi: a process in a timed sleep is run at every tick of the clock, 100 times a second, to look at the time | `Boot_bench -prof` with rio waiting, 2026-10-11 | each sleeper is a switch of process a tick (the TLB and what an emulator decoded emptied each time); `Array.to_list` and `List.fold_right` a fifth of an idle kernel's instructions | `Proc.tsleep` slept on `Ticks`, which every tick wakes; `Proc.wakeup` made two lists of the 64 slots at each call. Now `Until t`, woken by `Proc.wakeup_ticks` when the ticks are t, and `wakeup` walks the slots |
| mini-9pi under an emulator: a mouse that moves takes nearly all of the machine | `Boot_bench -usb -ips 6 -idle 10 -move`, 2026-10-11 (the author: "even moving the mouse and the cursor is slow") | 5.2 of the 6 million instructions of a second, nothing else running; 60,000 instructions a move under rio | the software cursor: each move hides it and draws it again through memdraw (two images saved and put back); then the USB controller's registers and usbd's process. For a page: `Kweb` (the page's mouse and keys asked at each tick), the cursor the browser's (`Swcursor`'s `hosted`): 0.6 million |
| mini-9pi: a menu of mini-rio's is 20 million instructions | `Boot_bench -do "k rio_; s 40; p 300 200 4; s 20"`, 2026-10-11 | 3.5 seconds of the board's at 6 million a second for the menu to show, 3.9 to go | memdraw's general loop (`Memgeneral`, each pixel read, composed, written through lists and tuples): the menu's place saved from the screen of 16 bits to an image of another chan and put back, two draws that no faster path of `Memdraw` has. Not made faster in the kernel: for a page the emulator's host runs the same loop (`Hostdraw`), 1.9 million |
| mini-9pi's `make check-quick` fails at each session's first screen | `make -C kernels/9pi check-quick`, 2026-10-11 | `boot.ppm: FAILED`, `graphics.py: boot is not the screen expected: stopped`, the five sessions | the screens expected (`tests/*.md5`, recorded at 519fd9d) are from before the boot line's words changed (4436f60, abfdea7, f39ebca: "512M memory: 64M video, ..."). Not recorded again here; the kernel of 2026-10-10 15:43 (the assets' d288ee1) and the tree's of 2026-10-11 give the same 29 screens for menu, win-new, draw-wolf and kbd-bare under QEMU. Recorded again on 2026-10-20, stale again until 2026-12-29 since no suite ran them; make test-long runs check-quick now |
| mini-9pi under mini-qemu: keys typed at mini-drscheme in a window are lost or in capitals | `make -C kernels/9pi run-drscheme-win-mini`, step 9, 2026-12-29, make test running beside it for a part of the session | `(map sqr (list 1 2 3) )` typed, `(Map sqr (List 12 3)` shown: two capitals, a space and the last `)` lost, so the session waits for ever. Right under QEMU | not known; to be run again alone. mini-drscheme's drawing is slow there, and the keys are 0.3 s apart |
| mini-9pi under mini-qemu: Tetris in a window of mini-rio's takes 100 seconds for 400 frames | `make -C kernels/9pi run-tetris-win-mini`, 2026-12-29, alone | `step6 is not the screen expected: stopped`: graphics.py waits a minute. With a longer wait the 14 screens are the recorded ones; tetris-bare passes | not known, nor whether it was faster before |
| mini-9pi for the Pi 1 by ix's own tools does not link | `cd kernels/9pi && PATH=../../bin:$PATH mini-mk O=5`, 2026-10-11 | `mini-ld: ../../kernels/lib_machine/pi1/machine.c:0: undefined: kernel_heap_top` | `kernel_heap_top` and `kernel_heap_limit` are libc.c's (the kernels by ocaml-light and gcc), which the kernel by mini-ml does not link: asked by lib_machine's machine.c (`heap_top`) since 979188b, 2026-10-10. Not fixed here |
| `Boot_bench -move` measured a cursor that had stopped moving | `Boot_bench kernel-pi1-ixu.img card.img -usb -idle 30 -move`, 2026-10-11: the first ten seconds 20 million instructions a second, the next ones 8.7 | the cost of a USB mouse that moves read as 8.7 million instructions for a second of the board's where it is 22 | the mouse was sent one way only (`Rel_x 3; Rel_y 2`, 60 times a second): at the screen's corner after six seconds, clamped, and Swcursor draws nothing for a place that did not change. It goes there and back now (docs/plans/plan_mini_qemu_speed.md) |
| mini-9pi: the cursor drawn is 370,000 instructions a move | `Boot_bench -usb -idle 20 -move -prof`, `guest_profile.py`, 2026-10-11 (the author: "Moving the cursor right now feels sluggish and the cursor lags behind") | 22 of the board's 30 million instructions a second for a mouse that moves, three quarters in Memimage, Memgeneral and Memchan; mini-qemu's board at half of the host's clock | Swcursor draws `img1` through `mask1`, both of one bit a pixel, and `Memdraw.faster` had no path for it (the character's wants a source of one colour): the general loop, 256 pixels. A loop of its own now (`Memdraw.fast_bits`): 7 million |
| mini-qemu with a window: a board idle 70% of its time is late | `machine/raspberry/tests/window_lag.py`, 2026-10-11 | the board's time 0.7 s for a second of the host's, the cursor further behind each second | `Main.loop`'s `pace` gave up at once any time the board was behind (`base := !base -. ahead`), and a busy burst is always behind: the board's 30 instructions a microsecond are more than the interpreter runs. 30 ms may now be caught up while the kernel waits (`late`) |
| lib_crypto on arm: `Chacha20`, `Poly1305`, `Bignum` gave other bytes | `mini-mk O=5` in `lib_crypto/tests`, `mini-5i _mk/5/lib_crypto/tests/vectors`, 2026-10-11 | 11 of the 24 lines wrong (chacha20, poly1305, x25519, bignum, p256, ecdsa, rsa) | native ints taken to have 63 bits (a word of 32, a limb of 26, a product of 52) where mini-ml's have 31 on arm. Fixed: a limb of 14 bits there, `int32` words, Poly1305 by its definition over `Bignum` |
| `Clock.of_local` on arm: a certificate's dates wrong | read, 2026-10-11 (before a handshake reached it on mini-9pi) | a date's seconds since 1970 counted in an int: 1.7e9, past 2^30 | `float_of_int ((day * seconds_per_day) + ...)`. Fixed: the days' seconds in floats |
| lib_crypto's vectors by mini-ml did not start once Poly1305 used Bignum | `mini-mk O=7` in `lib_crypto/tests`, `_mk/7/lib_crypto/tests/vectors`, 2026-10-11 | nothing printed, the processor busy for ever | the mkfiles linked `Bignum` after `Poly1305`: `Bignum.base_bits` was still 0 when Poly1305's field was made at its start, a loop that ends on no bit. And the program's rule did not name its mkfile, so the new order was not linked. Fixed: the order (four mkfiles), the rule |
| mini-9pi's boot held by a time server that did not answer | `make -C kernels/9pi check-ix-net` with boot.rc's `timesync pool.ntp.org`, 2026-10-11 | no prompt, the session's time out | Plan 9's `Udp.ask` read with no limit (its `seconds` not used). Fixed: an alarm before the read (`Unix.setitimer`), as `Tcp.arrived`'s |
| mini-xd of a file with no end takes all the memory | `xd /dev/random` on mini-9pi, 2026-10-11 | `Fatal error: uncaught exception Failure("Buffer.add: cannot grow buffer")` | the file read whole before a line is printed. Not fixed |
| `Bignum.of_bytes` made two arrays a byte, and every root's key went through it | `valgrind --tool=callgrind bin/mini-curl https://example.com/`, 2026-10-11 | 720 million instructions for one fetch on Linux, half in `Bignum.add`, `shift_left` and `limb` under `X509.parse` of the system's 140 roots | `String.fold_left (fun acc c -> add (shift_left acc 8) ...)`, quadratic in a key's bytes; and `Tls_client.system_roots` parsed every root at each start. Fixed: the bits gathered a limb at a time; a root parsed when a chain names it (`X509.roots`): 373 million |
| tiny-ml: a record of more than ten fields is refused | `type r = { f1 : int; ... f11 : int }`, `let mk a = { f1 = a; ... }`, `tiny-ml`, 2026-10-11 (TinyKernelNetwork.ml's connection, 17 fields) | `f30_mk<>: an expression too deep (tiny-machine has 11 registers for it)` | every field's value is in a register before the record is made. Not fixed: a limit of the compiler, and the connection is three records (what it sends, what it receives, itself) |
| TinyKernelNetwork.ml: a packet's bytes were copied at each `^` of its header | `tiny-ml` of `ip_packet ip_il a b (il_message il_data 70 5000 5001 1001 data)`, data of 1,024 bytes, 200 times on tiny-cpu, 2026-10-11 | 4.0 s where reading the same packet 200 times is 1.9 s | `a ^ b ^ data` is `a ^ (b ^ data)`: `^` joins from the right, so a header of eight parts written before its data copies the data eight times. Fixed: the header joined first, the data once (`il_message`, `icmp_message`); a ping answers in 12.5 ms of the machine's time, 15.0 before |
| tiny-ml: a string's byte read is a call of C, and the Internet's checksum is some 170 instructions a byte (140 was written first, from a speed of tiny-cpu's that was guessed; a loop of 40 million instructions takes it 1.17 s) | `net_sum` of 1,062 bytes, 200 times on tiny-cpu, 2026-10-11; three ways to write the loop (a for and a ref, a recursion, a while) cost the same | 1.1 s; in tiny-kernel's `get` a message of 1,024 bytes is 43 ms of the machine's time, the program's read and write with it (`get il.txt` under `-net-trace`) | `s.[i]` is `ml_string_get`, a function of the runtime with its bound checked, called for each byte. Not fixed: it is the compiler's, and for a picture's rows it is the pace |
| tiny-ml's runtime on tiny-cpu: each string made was a division in software | `net16 i` (two bytes joined), 2,000 times on tiny-cpu, 2026-10-11 | 0.10 s, 0.08 after | `string_alloc`'s `len / W`: `W` is `sizeof(value)`, a type with no sign, so the division was unsigned, and tiny-cpu divides signed only: a call of `__udivmod`, a loop of 32 turns. Fixed: `len / (value)W` (`tiny/TinyMLRuntime/core.c`); TinyML_test.sh, 64 ok |
| IL as first written (an ack said what was received, il.c's way): a picture's rows sent 20 at once were dropped by a reader slower than the wire, and asked for again one at a time | `wiki mandelbrot` in tiny-kernel under `-net-trace`, 2026-10-11 | 11.2 s for 240 rows, 43 queries with nothing lost | the kernel takes a packet at its interrupt, before the program reads; the messages not read, 20 at most, were full and the next rows dropped. Fixed in `TinyKernelNetwork.ml`: an ack says what the program took (the window is then also the room), a state what was received, and only what was sent before a query is sent again; in `TinyKernel.ml` a waiting packet is left 20 ms when a program has messages to read. 6.9 s, no query |
| tiny-machine: a ^C of the terminal's was sometimes lost | `tiny/tests/TinyKernelNetwork_tests/linux.py` as first written, 2026-10-11: ^C typed while `httpd` runs, a newline right after it; never under strace, always without | the program is not killed, no prompt comes back | the signal's handler added the ^C to the console's queue itself; when it ran while `console_poll` was reading the terminal, the bytes read replaced the queue. Fixed: the handler sets a flag, `console_poll` types the ^C (`TinyMachine.ml`) |
| tiny-c's programs for tiny-kernel are 70 KB each, 64 KB of it zeros | `ls -l tiny/TinyKernel/_make/bin/` (cat: 70,665 bytes), 2026-10-11 | 14 programs in C: 900 KB of the image's 1.5 MB, which is the most the kernel's memory has for it (a program more, `web`, did not fit and was folded into `get`); the page fetches it | `tiny/TinyCRuntime/libc.c`'s `static char heap[65536]` is in the middle of each image, which has no part left to the loader to clear. Not fixed. 2026-10-13, a program more (`calc`) passing the 1.5 MB: the kernel's map moved instead, 2.5 MB for the image and its files, the heap's halves 1 MB where 1.5 (`TinyKernel/runtime.c`); the zeros are still in each program |
| mini-9pi under QEMU: a write to `/dev/audio` stops the machine | `tone > /dev/audio` (or `echo tone > /dev/audio`) in a kernel under `qemu-system-arm -M raspi1ap`, 2026-10-13 (the author: "freezing the whole window") | `mini-xv6: in the kernel, data abort, lr 80097454, far fe20c010`, then nothing | QEMU's raspi has no PWM: its registers are no memory at all, and the kernel's first write to one (`Devaudio.start`, the range) is a fault in the kernel, which halts. Fixed: `Machine.io_probe`, a register read with the data abort's entry told that a fault is the answer (`lib_machine/pi1`'s `start.s` and `machine.c`; not yet the kernel by ix's own tools, `l.s`), asked by `Devaudio.start`: the open fails with "no audio device (an emulator without the PWM)" and a game goes on without its sound. The fault's message said mini-xv6 (the machine's layer is shared): "kernel fault" now. mini-qemu has the PWM |
| TinyMissileCommand on arm: `List.nth`'s exception in the middle of a game | `missilecommand` on the Pi 1, played a minute (the author, 2026-10-13: "got a List.nth exception while playing") | `Invalid_argument "List.nth"`, the game ended | `roll`'s `((seed * 1103515245) + 12345) land 0x7fffffff`: with ints of 31 bits the mask is all of them, the sign's too, so `s /.. 65536 mod n` was negative half the time. Fixed: `(s lsr 16) mod n`, the same bits on both and the playground's numbers on 64 |
| the playground's programs in ix: the mouse's movement was never said | `missilecommand` on the Pi 1, the mouse moved (the author, 2026-10-13: "a crosshair in the middle, not moving, and then the regular cursor with the arrow that was moving correctly"); the same in SDL's window on Linux | a game that takes the mouse "when it moves" (`mdx`, `mdy`), the keys otherwise, never follows it | `Plan9_loop` and the SDL platform sent `EMouseMove` (where it is) and not `EMouseMoveBy` (how far), which the playground's own loop sends after it. Fixed in both |
| `Audio.play` rendered a sound's samples at each play | `mini-5i -s` on `tinymissilecommand -dump-frame n` for n of 35, 65 and 95, 2026-10-13 (the author, on the Pi 1: "the framerate is extremely slow") | 6.2 million instructions a frame from 35 to 65, 8.5 from 65 to 95 (the explosions); 1.9 after, where measured | `Mixer.play mixer (Synth.render_stereo s)`: all of the sound, in the tick that asks. Fixed: the last eight sounds' samples kept, by the sound's value (`==`) |
| mini-ml on arm: a function of eight parameters links to nothing | a function of eight parameters called through a closure, `mini-mk O=5` (2026-10-11, `lib_audio`'s `Vco.run` and `Voice_tr808`'s `sweep_drum`) | `mini-ld: undefined: ml_curry8_0`, at the link; arm64 builds | the runtime's curry functions for arm stop at seven (its registers for arguments). Not fixed: the compiler should refuse the function and say so; the two were given seven. Met a third time (2026-10-19, mini-netscape's first build for Plan 9, `mini-mk O=5 OS=plan9`): `Box_layout`'s `set_lines` and `add_word`, given seven (`~at`, a word and its width as a pair), as `layout_block` and `Js_builtins.install` (nine, refused, as the message says). Fixed 2026-10-22: the arguments past the registers on the value stack, in the callee's slots (Gen), and a function of more than seven its unit's own curry functions (Lower): no limit but an expression's depth |
| mini-9pi's console had no key to stop a program | `play /lib/sounds/tune.mod` on the console with no window system, then Control-C (the author, 2026-10-12: "does not seem to respond to Ctrl-C sent in the plan 9 console") | the program goes on to its end; nothing to type but a reset | `Devcons.input` knew backspace, ^U and ^D only: the note was mini-rio's to send (`Window`'s key), as Plan 9's rio. Fixed: Delete and Control-C post `interrupt` to the note group of the console's last reader; `mini-dossrv` and `mini-usbd` take a note group of their own |
| mini-rc: an interrupt ended a shell made interactive by `. -i` | the same session once the note was sent: mini-9pi's boot script ends by `. -i '#d/0'` | `panic: boot process died: 1` at the next line typed | `Eval.interrupt` went back to the prompt only under rc's own `-i` flag, and ended rc otherwise. Fixed: it counts the files read as a terminal (rc's `runq->iflag`) |
| mini-rc: the line typed after an interrupt was not run | the same session: `echo status $status` after the Control-C | the prompt again, nothing printed | the note sets a flag that the next command acts on, and the next command was the next line's. Fixed: the flag is dropped before each line of a terminal |
| mini-9pi: no USB on a Pi 1 with a newer firmware | the card with `kernels/firmware/pi1-pi2` (September 2026) in place of the files of 2015, the same kernel (2026-10-12) | `usb: ep1.0 port 1: i/o error`, no keyboard, no mouse; the first SETUP never ends (HCINT 0, the channel still enabled, the port enabled at high speed) | `kernels/lib_machine/usb.c`, whose steps were principia's 9pi's: with this firmware the controller takes 66 ms to be a host (25 were waited), its clock field (HCFG) read 1 and its frame 48000 clocks where 7500 are a high speed port's, and, the one that mattered last, GAHBCFG read 0x1e seconds after the kernel had set DMA (0x20) in it: something else had written the controller since, the firmware's own setup at the power's request by the look of GUSBCFG's bits. Fixed: the host mode waited for, the PHY's clock and the frame said (as Linux's dwc2), the firmware's answer waited for by the clock, and before the root port's reset the setup done again when DMA is off. Which of the last two it was is not known: both went on the same card. No emulator shows any of it; found by four lines the kernel prints when a transfer fails (`usbotg:`), read off the author's screen |
| mini-9pi on the Pi 2: the three other cores did not start on the board | the card of 2026-10-12 18:10 in the Pi 2 (the author: "it didn't detect the 4 cores"); QEMU's raspi2b said "(4 cores)" | the boot's line with no count, each core waiting for ever in the start | a core that starts has its caches off and read `core_go` in memory, where the first core's write was not: it was in the first core's cache. QEMU has no caches. Fixed: `cores_start` writes `core_go` and empties the caches (`cache_flush_all`) before it wakes the core; the author, with the next card: "it worked!". Each core now marks how far its start came (`core_stage`), said on the boot's line when one stops |
| mini-9pi's Pi 2 kernel under QEMU: a program that opens `/dev/audio` freezes the emulator | `echo x > /dev/audio` (or `tetris`) in the Pi 2's kernel under `qemu-system-arm -M raspi2b` (8.2.2), 2026-10-12 (the author: "running tetris under qemu froze mini-9pi") | nothing more, the emulator itself turning: its gdb port no longer answers | QEMU's raspi2b has no PWM, but its GB of RAM reaches under the devices: a register that is missing reads and keeps what is written, so `Machine.io_probe` (no fault) said the device was there, and a value written and read back too; the DMA QEMU does have then went round the ring of control blocks for ever. The Pi 1's RAM ends below its devices: the same read faults there. Fixed in `Devaudio.start`: under an emulator the PWM's status must say its queue is empty (EMPT1), which memory written 0 does not. Not asked of a board. `make check-audio` for both boards as before under mini-qemu, which has the PWM |
| lib_playground's draw platform: a row of pixels missing in a still shape after a shake | `breakout` on mini-9pi (QEMU's raspi2b, 2026-10-13): serve, break a brick (the screen shakes), look at the left wall near its bottom | a black line a pixel high across part of the grey wall, which stays | not looked into. The frames by the platform without a window are the playground's pixel for pixel (`games/tests/frames.sh`), so it is in what the draw platform repaints of a picture that was turned and moved (Redraw's rectangles, or the wall redrawn in two parts that do not meet). Open |
| Tetris on a board: a few frames a second while its theme is first played, and again at each level | `tetris` from the card on the Pi 2 (the author, 2026-10-12: "tetris now seems really slow, it was at 4fps, even alone"; "it used to be fast I think"); the same under mini-qemu as a machine of 200 million instructions a second (`-ips 200`): 3, 3, 5, 4 frames a second, then 58 once the tune has gone round; `tetris 'music=off'`: 53 to 59 from the start | 4 frames a second for the first quarter of a minute | not the cores, and no regression of the kernel's: the game has had its theme since f8115215 (2026-10-11), and a loop is rendered as it is played. mini-ml's floats are a block and a call each, a voice's sample some 1,500 instructions on arm, and the theme's two voices at 44,100 samples a second cost more than a second of such a machine a second of sound; the loop then writes twice the last frame's time of sound at each frame, so the dearer the sound, the longer the frame (the frames a second are what is left of the machine, divided by a frame's cost). Counted by mini-5i, 840 frames with the sound written: 6.37 thousand million instructions, 1.39 with music=off. Done (2026-10-13, the samples the same bytes): a voice rendered as far as the mixer reads (`Synth.voice_steps`), not whole at its first sample, and each different note of a tune once (`Audio.prepared`): 3.98 thousand million, the theme's first round half what it was; still a whole machine of 200 million a second, and the frames a second under mini-qemu are as before. Open: the sound's cost itself (floats without a block in mini-ml, plan_mini_toolchain_optimization.md's item J; or voices computed on integers; or the tune rendered before the game starts) |
| mini-rio: a program started in a new window opens its menu by itself and waits in it | rio, the right button's New, a window swept, the mouse not moved, `stats` (or `colors`) typed (a script under QEMU, 2026-10-13; on the board, the author: "some windows stopped to respond, including stats") | `exit` drawn in the window's corner, nothing more until a click in it | `Window.pointer`, the state a program's first read of the mouse is given, is the last one rio's own loop saw; the menu and the sweep read the mouse themselves, so it still said the right button of New. One window on one core does it: not the cores. Fixed: the first state has no button down |
| a thread of some program under mini-rio on the Pi 2's four cores: `Thread 5 killed on uncaught exception Invalid_argument("index out of bounds")` | cameltry, stats and breakout in three windows, on the board (the author, 2026-10-13); the messages seen on the console after rio was left | windows that no longer answer | not found: not seen again in half an hour of `kernels/9pi/tests/busy.py` on QEMU's four cores, before or after the fix above. Open. mini-ml's programs now print where an exception was raised (`raised at:` and addresses, `scripts/where.sh`): the next one says its function. **Later the same day: the row below has this message, with its cause**, found in another program; it is very likely this one (a thread of `Source`'s whose frames come faster than they are taken: three programs on four cores), though the three windows were not tried again |
| a program's thread that gives it what a source reads (lib_core's `Source`: the mouse, the keyboard, a network's packets) ended by `Thread 5 killed on uncaught exception Invalid_argument("index out of bounds")`, and nothing comes from that source any more | the playground's TinyTronscroll on mini-9pi under QEMU against the same game on Linux (`make -C kernels/9pi check-tron`, 2026-10-13): packets 60 times a second, taken by the game once a tick | the game goes on and plays no tick: the other one's keys never come (one run in two stopped near its tick 70) | lib_core's `Event.sync` (ocaml-light's) waited once on its condition and then read `bev.(!performed)`: a thread woken by another than the one that performs its event found `performed` still -1. `Source.wait` wakes a source's thread when a frame came for it (`Thread.wakeup`), and that thread may be in `Event.sync`, sending the frame before, when nobody has taken it yet: two frames between two takes. Fixed: `while !performed < 0 do Condition.wait ... done`, as OCaml's own `Event` has it. The mouse's and the keyboard's threads are as exposed when a program is late |
| mini-9pi took one Ethernet frame a tick, a hundred a second | the same game, the other end sending a hundred packets a second (the ppm platform's `pace=100`); a count by a program that speaks Lockstep's packets and reads their acks | the game got each packet later and later (what waits is in the emulator's queue), and played a tick every half second | `Etherusb.poll` asked the transfer it had just started only at the next tick. Fixed: asked again at once, an emulator's being done as soon as it is started: a tick takes all the frames that wait (64 at most) |
| a window swept under mini-rio follows the mouse seconds behind (and so each program by mini-ml that reads the mouse) | rio, New, the right button held and the mouse moved (the author, 2026-10-13, under mini-qemu: "already defining windows under rio takes time because of all the intermediate window size generating some redraw and lag"); `kernels/9pi/tests/perf/sweep.py`: 60 moves in 2 s | the red band redrawn until 7.7 s after the last move (6.0 s with the cores on domains) | mini-ml's `Source` (lib_core/concurrency): its process read `/dev/mouse` again at once and wrote each read to the pipe, which kept them all; the kernel's file gives the newest place to who reads late, and never saw a late reader. OCaml's `Source` does not: its thread reads again after its send. Fixed: the process produces again when the program has received (a byte on a pipe of the source's own): 1.2 s, the cost of a band's last steps. A timer's ticks are then a period after the last one was received, as OCaml's |
| mini-page wrote a `?` for a curved quote and for a dash, in a PDF file whose fonts are not in it | `mini-troff -T pdf docs/man/1/troff.md > troff.pdf; mini-page -ppm 1 troff.pdf out.ppm` (2026-10-13, plan_typesetting.md's stage 8: the first PDF file of ix's own typesetter shown by ix's own viewer) | "it?s name", "troff ? a document": every `’` and `–`, which a typesetter writes where a person types `'` and `-` | `lib_graphics/pdf/Pdf_render.ml`'s `hershey`, the pen's letters for a font that is only named: ASCII alone, anything else a `?`. Fixed: the curved quotes, the dashes, the bullet and the space that is not broken are drawn as their ASCII look-alikes; `apps/page/tests/frames.sh` and the library's tests as before |
| TinyC_fuzz.py: its first variable set from itself | `TinyC_fuzz.py --32 dir 150`, then `RECORD=1 TinyC_test.sh dir/*.c` against the host's cc (plan_tiny_self_hosting.md, step 1, 2026-10-19) | 42 of 150 differ: `x0 = x0;`, x0 never set, its garbage printed; 7c and tiny-c had agreed on it | each variable was set from `vs[:1]`, the first itself among them. Fixed: from those before it. The 23 left were tiny-c's promotion: a uchar or ushort widened to uint (Plan 9's, 7c's, a choice not a bug), now ANSI's int, as the host's cc |
| mini-netscape by mini-ml (mini-mk's, `_mk/7/browsers/netscape/netscape`) | `netscape -dump-frame 30 out.ppm -fixed-time 1000 profile=off helpers=off 'url=https://www.youtube.com/watch?v=x'` (2026-10-19, found by `helpers.sh`'s first version, whose helpers=off click followed the link) | a segmentation fault (exit 139); dune's build of the same files ends well | a stack too deep, not the scripts: `Css_syntax.components` made a call for each token of a style sheet (YouTube's inline one, past 62,000 deep: the machine stack's return addresses at the fault, read by ptrace, against the link's map); OCaml's frames fit its 8 MB, mini-ml's overflowed its value stack (32 MB), which nothing checks, over the statics after it (`stack_now`, `stack_roots`): the collector then took an integer for a C root's block (address 0x800). Fixed: `components` a loop along a level and a call for a bracket's inside, `rules_of_block` a loop too; the runtime's value stack has as much again of guard after it (gc.c's GUARD, pages not touched, no kernel's), and a collection that finds the top in it stops: "Fatal error: stack overflow (mini-ml's value stack)" (a recursion whose frames hold 8 values, 300,000 deep); an overflow past the guard before any collection still is not seen (a check at each call would be: not done) |
| tiny-ml: a closure of more than nine names is refused | tiny-db's `parse` by tiny-ml (plan_tiny_self_hosting.md, step 6, 2026-10-19): its local functions, `stages` and `stmt`, name ten of the others | `TinyDatabase.f287_parse: an expression too deep (tiny-machine has 11 registers for it)` | as row 135's records: each name's value in a register, then the code's two, before the block is made. Fixed for a closure (`TinyML.ml`'s `alloc_closure`): past eight names the block is made blank (`Blank`, each field `()`), kept in a slot of the frame, and filled one field at a time; `TinyML_tests/units/Main.ml`'s `wide`, ten names. A record, a tuple or a constructor of as many fields still is not |
| tiny-db wrote its header over a file of fewer than 16 bytes | `echo hello > f; tiny-db f < /dev/null` (2026-10-19, its port to tiny-kernel) | f became an empty database, exit 0 | `open_db` took any file under 16 bytes for a new one. Fixed: only an empty file is; a short one is "not a tiny-db file", exit 1 |
| tiny-kernel: a file in memory was made again at each write | tiny-db on tiny-kernel, 40 rows inserted one statement at a time (2026-10-19, under `tiny-machine -prof`, read by tiny-prof) | 302 million instructions, 67% of them the kernel's `ml_concat` and `ml_string_sub`: a second of the machine's time for a statement | a `Data` file was a string, and a write `String.sub old 0 at ^ written ^ rest`; and the new `seek` measured a file by its contents, a copy. Fixed: a file in memory is bytes that double and a size (`TinyKernel.ml`'s `data`), seek reads the size: 65 million (with db's `int_bytes` made direct: it shifted again from the start for each of its 8 bytes) |
| tiny-build on tiny-kernel: `-j 3` hangs when a recipe's pipeline cannot fork | a Buildfile `all: 1.out 2.out 3.out` and `%.out: %.in` whose recipe is `seq 300 \| grep $stem > $target`, `1.in 2.in 3.in` there, then `build -j 3` in rc on tiny-kernel (2026-10-19, step 6 of plan_tiny_self_hosting.md) | `tiny-shell: try again`, `tiny-build: 2.out failed`, then nothing: the machine turns until it is stopped | the 8 process slots run out (sh, rc, build, and three recipes of rc, seq and grep); rc alone recovers from the same failure (`seq 3000 \| cat \| ... \| wc -l`, past the slots, at its prompt), and recipes of one command at `-j 3` build. Fixed (2026-10-23, plan_tiny_multicore.md): tiny-build kept the pid -1 of a fork that failed as a recipe running, which `wait_any` never returns, so it waited for ever; now a recipe that cannot fork while others run is started again when one ends, and alone it fails (`no process to run it`). And tiny-kernel has 16 slots, not 8 |
| tiny-kernel's ld: out of its 32 MB, killed by an illegal instruction, not an error | tiny-kernel's self-build (plan_tiny_multicore.md, 2026-10-23), `ld -map -s -a 32 -o bin/ml ...` (the Buildfile's line, its objects the host's byte for byte) after TinyML.ml grew by 27 lines (bin/ml 573,658 bytes to 575,378) | `ml: 4: trap 2 at 33440640, 165004: killed`: a pc in the partition's last megabyte, the stack's; the same under the kernel, the machine and the ld of before that day, so not theirs; bin/ml the host's byte for byte with ld at 48 MB | ld was at the edge of its 32 MB (2026-10-20: 32 for office's link) and crossed it; the value stack's overflow is checked (`ml_vlimit`, the row above), so this is another limit reached without a word: the machine stack, or the heap's collection, not looked into. MEM_ld 48 in TinyKernel/Makefile. Open: what ran out, and a message for it |
| tiny-kernel's Makefile: a program not relinked when its `MEM_` size changes | `MEM_ld = -a 32` made 48 (2026-10-23), then `make`: bin/ld's header still asked 32 MB, and the four-core self-build (plan_tiny_multicore.md) died at bin/ml's link as before, after 109 minutes | `od -t x4 -N 12 _make/bin/ld`: `007a0ce5 0002e2cc 02000000` (32 MB) | Open: make does not see a variable change; worked around by removing bin/ld (`03000000` then). A stamp file per program's size, or the sizes in a file the links depend on |
| tiny-kernel's ld: its stack of values too small for the kernel | `make -C tiny/TinyKernel self` (make self's first night on GitHub, 2026-10-27, the same on the author's machine), the Buildfile's `ld -map -o kernel.img entry.o ... kernel.o lib/Stdlib.o ...` | `Fatal error: stack overflow`, four times, then `tiny-build: kernel.img failed` | the stack is a sixteenth of the program's memory (mlsys.c), 3 MB of ld's 48; its lists of the kernel's items (TinyLinker's `List.concat`, `@`) are deeper since the kernel grew (segments, cea3a134). `MEM_ld` 64: 4 MB; then self passes (3 h 29 min here, its image the host's) but for self.expected, the Buildfile's lines since tiny/'s programs are in parts (2026-10-26): taken again. make test's t-ix smoke test links a small program only; make self-quick now links the kernel in tiny-kernel (3 minutes: too slow for make test), and fails with ld at 48 |
| an ML program of tiny-kernel: its stack of values ran into its heap, unseen | `cc runtime.c` on tiny-kernel (tiny-c by tiny-ml, plan_tiny_self_hosting.md, step 7, 2026-10-19): `List.map fst` over core.c's 10,000 tokens, a frame a token | `Fatal error: uncaught exception Invalid_argument("Bytes.sub_string")`, or a loop: the heap's first blocks written over by the stack (64 KB at 0x60000, the heap from 0x70000) | core.c checked nothing. Fixed: mlsys.c says where the stack ends (`ml_vlimit`), ml_alloc says `Fatal error: stack overflow` past it, and a partition larger than 1 MB has a sixteenth of it for the stack (cc and ml, 16 MB: 1 MB) |
| tiny-ml: an interface's constructors and labels in its table's order | `tiny-ml -c` of one unit, by dune's tiny-ml and by tiny-kernel's `ml` (step 7) | the same lines in another order: OCaml's Hashtbl.iter and TinyLibCore's do not visit alike | Fixed: by name; a label's records in the order find_all gives, the latest first (what the reader's Hashtbl.add needs) |
| tiny-ml: a type's name is the program's, so `Buffer.t` is Sha1's `t` | `Buffer.length text` where `text` is a string, in a unit compiled after TinyLibCore (TinyML.ml's library loop, a debugging line of step 7, 2026-10-19) | accepted, and `Buffer.length` read the string's first word: 842707126 | Sha1's `type t = string` is an abbreviation named t, which every later `t` (Buffer's record, Hashtbl's) is unified through; OCaml checks the same files, so only code tiny-ml alone compiles can hit it. Open: a unit's types qualified by the unit (M.t), or TinyLibCore's abbreviations named apart (Sha1's digest), as Int64's int64 is |
| tiny-kernel: a name of more than 19 bytes in a directory hung it | `ls /sys/src` (the sources in the image, plan_tiny_self_hosting.md, step 8, 2026-10-20: TinyAppTemperature.mli has 22) | no answer, the machine running on, nothing printed; and such a name could not be made (`echo x > TinyAppTemperature.tmi`: cannot create, so the build could not write that unit's interface) | a directory read as a file has t6's entries, a name in 20 bytes: `String.make (20 - String.length name)` raised Invalid_argument in the call, which the kernel catches not (only Bad); creating checked < 20. Fixed: a name of 28 bytes, the disk's own (an entry 40 bytes: TinyKernel.ml, user.h's dirent, libml's entries, httpd); a name of 27 at most |
| tiny-kernel's ML programs: 15 arguments at most to a program they run, and after the 15th left out, unsaid | `ml -c` of TinyLibCore's Sha1 after its 13 interfaces, by tiny-build on tiny-kernel (step 8) | `ml: more than 15 arguments` (libml's exec refused them, the kernel took 16) | mlsys.c's u_exec also copied 15 at most into its argv and dropped the rest, unsaid. Fixed: 63, the kernel 64; more refused, by exec and by u_exec (-1) |
| tiny-kernel: exec wrote a program's arguments without their ending 0 | the partition no more zeroed at exec (plan_tiny_self_hosting.md, step 8, 2026-10-20: zeroing ml's 32 MB was a fifth of a small compile) | utils run as echo (a link) printed its usage: its argv[0] read on into the bytes after it | load_prog copied each string with k_blit and counted on the partition's zeros for its 0; nothing seen while it was zeroed whole. Fixed: the 0 written |
| tiny-build: a build killed lost every stamp | tiny-kernel's build of itself stopped after 5 hours (plan_tiny_self_hosting.md, step 8, 2026-10-20), then run again on the same disk | everything made again from the start, the targets there but their stamps not | .tiny-build was written at the end of a build only. Fixed: after each recipe that ends well (save); TinyBuildSystem_test.sh's "a build killed midway keeps what it made" |
| tiny-ml: the host's and tiny-kernel's interfaces differed in 3 of 40 | the system built on tiny-kernel against the host's (step 8): TinyLibGUI.tmi, TinyOffice.tmi, TinyEditorScreen.tmi | a string written as a block met before (0x04) by one, anew by the other | marshalled with sharing, and which of two equal label names is the same string depends on the order of a table's fold and of sort_uniq's equals, OCaml's or TinyLibCore's. Fixed: the interface marshalled with No_sharing (its types are expressions, nothing in it needs sharing), which TinyLibCore's Marshal and lib_core's now honour as OCaml's does |
| lib_core's Marshal: from_string of what No_sharing wrote | m-IX's tiny-ml reading an interface (step 8) | Invalid_argument "index out of bounds" | the reader numbered every block in a table the header sized, 0 blocks for No_sharing's. Fixed: numbered only when there is a table, as OCaml's intern; and to_string honours No_sharing (it left the flags) |
| Plan9_loop: the red frame of a late program kept itself, a still picture drawn at every frame | `netscape` on mini-9pi's bare screen, about:home at rest (plan_browser.md, stage 10, 2026-10-20; the author: "I dunno why netscape has so low fps"); `stats=on`: `update 0 ms, view 0 ms, show 250 ms` at each frame, under QEMU | the red frame on a page nobody touched, 4 frames a second | a frame drawn took 250 ms, so the next owed more than 8 ticks and had the red frame (4 rectangles more), another picture, drawn; one not late had none, another picture again. Fixed: the red frame only on a picture that changed (the program's list not the very one of the frame before); 45 frames a second, one drawn a second (the counter's number) |
| mini-pi: mini-9pi with no network, its card with no roots, boot.rc's clock from /boot alone | `./mini-pi -g -q mini-9pi`, then a page asked of the web in netscape (the author: "the network does not seem to work and I could not reach the web", 2026-10-20) | no /net/ether0: nothing reached | mini-pi gave no `-device usb-net` (only the Makefile's check-ix-net did); timesync on the card is /bin's; the card had no /lib/tls/ca.pem. Fixed: mini-pi's pi1 and pi2 an Ethernet (QEMU's user network), boot.rc's `ls /bin/timesync`, the card's /lib/tls/ca.pem (this machine's roots). Seen: curl http:// and https://example.com, netscape's http://example.com under QEMU |
| mini-ml: a thread's value stack (32,768 words) too small for mini-netscape's worker, and its end unchecked | news.ycombinator.com clicked on about:home, mini-netscape on mini-9pi (the author, 2026-10-20); the same page by mini-netscape for Linux, arm64 | `suicide: sys: trap: fault write va=0xcf3a000 pc=0x4fa86c` (String.trim called by List.map, the page laid out on the worker); on Linux a segmentation fault | the worker (Tab_worker, since dde77021) does what the program's first thread did, on lib_core's thread stacks: 128 KB of values on arm (47 KB of machine stack used then), past the end of the break. Fixed: Thread.create_large (mini-ml's), the program's value stack and a machine stack as large, mini-netscape's worker one (Worker_spawn: spawn/large_threads.ml); a guard after each thread's stacks, as large, checked by collect as vstack's ("stack overflow (a thread's value stack)"). The guards are seen only at a collection: a recursion that allocates little passes a small thread's (32,768 words), as the program's own can |
| Tls_client: a request on a kept connection read before it was written, 30 s each on Plan 9 | news.ycombinator.com in mini-netscape on mini-9pi (the author: "why it's taking a long time? It should not take a long time", 2026-10-20): the page in 7 s, then news.css, hn.js and each picture 32 s, three minutes in all under QEMU | each request after the first: no answer for Tcp.timeout, then a new connection and a handshake (10,000 of Bignum's redc_mul each; mini-qemu's profile: half the instructions in redc_mul, which was the effect and not the cause) | send queued the request and called step, which reads first: on Linux a read that does not wait, on Plan 9 Tcp.arrived waits; a kept connection's server says nothing until asked, so the read waited 30 s, failed, and Keep_alive took the connection as lost. Fixed: on a connection open, send writes the request at once (Tls_client.flush). Each request on the kept connection 0.3 s; the page and its five files in 23 s under QEMU |
| Plan 9's Page Up, Page Down, Home and End: not named for a playground program, and Home sent as the keypad's 7 | mini-netscape on mini-9pi under QEMU (2026-10-20, looking at the author's "scrolling on HN for instance is slow"): Page Down, Page Up, End, Home | nothing scrolled; after the names, Home still nothing | Plan9_loop's key_name knew the arrows only (Keyboard had no constant for 0xF00F, 0xF013, 0xF00D, 0xF018); and Hid's scancode got its 0xe0 when above 0x47, principia's kb.c's `hasesc1` (`> 0x47`): Home is 0x47, the keypad's 7 without the escape, which Kbd makes no Home. Fixed: Keyboard's page_up, page_down, home, end_ and their names; Hid from 0x47 (the keypad's 7 is Home now, as its 8 was Up already). principia's usb/kb has the same `> 0x47` |
| mini-netscape: a page zoomed and scrolled lost a band of lines at the window's top, wider as one scrolled | Hacker News at 250% (Ctrl and = six times), the wheel turned (the author: "some of the previous entries disappear as we scroll down", "I have zoomed in for the font"); `browsers/netscape/tests/pages/long.html`, frames.expected's zoom-scroll | at a scroll of 288, the page's lines from 115 to 288 missing (173 page pixels: scroll × (1 - 1/z)), the page's background there | the view was `P.scale z (P.move 0. scroll page)`, one shape whose move the playground does not scale (its transform: the move, then the scale): the page drawn scrolled by scroll / z, the lines kept by the view's filter those from scroll; at 100% the two are one. A wheel's notch moved 60 / z window pixels, clicks at zoom were off by as much. Fixed: the move scroll × z; frames.expected's zoom-scroll (its five zoom sessions did not scroll) |
| tiny-build on tiny-kernel: out of memory digesting boot.img, after the build of the image itself | `make self` (tiny/TinyKernel, plan_tiny_self_hosting.md step 8), 2026-10-20: the image built, then each build after it | `Fatal error: out of memory` after the image's recipe, and in every build after (the comment's, calc's, the up-to-date one): its stamp never saved, the image digested again each time | tiny-build (16 MB) read a file whole to digest it (TinyLibSystem.read_file: its 4 KB pieces, then String.concat): boot.img's 8 MB twice over in a half of a copying collector's heap. Fixed: Sha1.reads, the digest of the pieces as they are read (TinyLibCore's in C, ml_sha1_init, update, final; lib_crypto's on the host), tiny-build reading 4 KB at a time. Checked: digests.ml's strings in pieces against sha1sum's, lib_crypto's on a million "a" |
| mini-netscape under OCaml 5: no helper program ever run | `browsers/netscape/tests/helpers.sh` on the 5.5.1 build (make build-docker-ocaml5, GitHub's docker job, 2026-10-20; the author: "make test-lite (and make build-docker) is failing currently") | mpv, mini-page, show and gv never given anything: 4 of its 5 checks fail; 4.14's and mini-ml's builds pass | OCaml 5's Unix.fork fails (`Failure "Unix.fork may not be called after any domain has been spawned"`) once Worker_spawn's domain exists (spawn/domains.ml), and Procs.spawn forks. Fixed: Procs.create_process, by Unix.create_process (posix_spawn, no fork), for Browser_helpers.run; lib_core's Unix.create_process for mini-ml (a fork: its threads are cooperative). Procs.spawn kept for the others (no domain; its 127 when the program cannot run). Checked: helpers.sh on 5.5.1's build, failing before |
| tests/lite.sh: ix built by ix, a program's libraries never made under _mk/lite | `make test-lite` on an arm64-running machine, after the mkfiles' libraries (74dae2c, a868f66, 1f46dfe), 2026-10-21 | `mini-ar: .../_mk/lite/7/lib_crypto/lib.a: No such file or directory` in lib_crypto/tests, networking, troff, the browsers, games | mkfiles/mklibs asked a library's mkfile `mini-mk O=$O OS=$OS lib` without B: its mkconfig's B is _mk/$O, where the library was up to date. Fixed: B given on when absolute (games/mkfile's way); lite.sh makes the libraries first, one after the other, as the top mkfile's FIRST, the browsers' too (two programs side by side would make one archive at once) |
| mini-9pi not built: lib_core for Plan 9 without Unix.create_process | `./mini-pi -g -q mini-9pi`, 2026-10-21, after e0f6762 (Procs.create_process for mini-netscape under OCaml 5) | `commons/Procs.ml:65: unbound value Unix.create_process`, mini-9pi not built | e0f6762 gave lib_core/system/Unix.ml its create_process, not the Plan 9 Unix, and make test-lite builds no Plan 9 program. Fixed: plan9/Unix.ml's create_process, a fork then exec of the program in /bin when it has no '/', 127 when none runs |
| mini-netscape on mini-9pi: the cursor stays the arrow over a link | `./mini-pi -g -q mini-9pi`, mini-netscape, the mouse over a link (the author, 2026-10-21: "the cursor is not changing under mini-9pi when hovering a link (should be a hand)") | the arrow everywhere; on Linux the hand, the I-beam | `Playground_platform.set_cursor` was `()` on both of mini-9pi's platforms (draw/, software/: "not yet"). Fixed: Plan9_loop.set_cursor writes /dev/cursor (Cursor.set; mini-rio's per window) with a hand, an I-beam, a cross and a hidden one drawn there, the arrow again when the program ends. Checked: dune build, mini-mk O=5 OS=plan9 in browsers/netscape. Not run: under mini-9pi |
| mini-netscape on mini-9pi: "Fatal error: out of memory" after a few pages | the author, 2026-10-21, on mini-9pi ("I quickly got Fatal error: out of memory"); measured on Linux with the same runtime: `qemu-arm _mk/5/browsers/netscape/mini-netscape -dump-frame 30 ... url=FILE` on Hacker News's front page saved (35 KB) | peak memory: about:blank 68 MB, HN scripts=off 89 MB, HN 161 MB (OCaml's 64-bit build: a heap of 2.6 M words in all) | not fixed. mini-ml's heap on Plan 9 is two halves of 16 M words (64 MB) at most (runtime/gc.c, MAXHEAP), and the runtime stops when what is alive passes one. A page's script engine (Browser_script.create_with: the window's, the document's objects, the preludes) is most of a page's memory, and Tab's history keeps up to three pages each way whole, engine and all (Tab.trimmed). mini-netscape is run with the games' collector setting there (Plan9_loop: space_overhead 700, no heap=modest), the halves at their largest soon. What is alive not measured yet: mini-ml has no Gc.stat. 2026-10-21: measured (Gc.stat, a88e2725): the page that stopped it was Hacker News's comments (1.3 MB): 57.6 MB alive by mini-ml once whole, after the two rows below (a stack overflow, then a Hashtbl doubled without end, whose arrays of megabytes were likely the out of memory) |
| mini-9pi on the Pi 2: the screen frozen after quitting a game under mini-rio (open) | the author, 2026-10-21, on the board, today's card: TinyCameltry played a while in a window of mini-rio, then quit: "I also got the whole screen to freeze; no mouse cursor at all even when I move the mouse"; nothing on the screen, no serial cable | not known yet. Nothing showed because a kernel's fault and the runtime's fatal errors went to the UART only, and a core stuck with the kernel's lock says nothing. Since then, last words (lib_machine's machine.c: on the screen too) and a watchdog (runtime.c: a core that waits 10 s for the lock says who holds it and what each core does; Swcursor: a cursor undrawn 10 s): the next freeze should say. Tried under QEMU: `echo hang > /sys/reboot` makes the watchdog speak; the freeze itself not reproduced |
| mini-ml: the right of `&&` and `\|\|` not a tail call | `let rec go i = i = n \|\| (p i && go (i + 1))` over a string of a million (String.for_all; Charset.is_utf_8's `ok`), compiled by mini-ml: `languages/ml/tests/tiny/tail_andor.ml` | a frame a character: mini-netscape on Hacker News's comments (1.3 MB) "Fatal error: stack overflow (a thread's value stack)", a page of 250,000 words a segfault (`qemu-arm _mk/5/browsers/engine/tests/boxes page.html`) | `simple/Lower.ml`'s `app` made `%sequand` and `%sequor` an if computed as a value, never in tail position (OCaml says the right operand is). Fixed 2026-10-21: in tail position, the if lowered as a tail one. Found by the overflow's message now saying the return addresses most on the stack (exceptions.c's `overflowed`, 367,227 times Charset's `ok`), and gdb-multiarch on qemu-arm's `-g` for the segfault (65,536 frames of String's `go` in a MB of stack). mini-mk does not rebuild an object when the compiler changes: the trees under `_mk` built before keep the old code until their objects are removed |
| mini-ml's `Hashtbl.hash` and lib_core's `Hashtbl`: an array doubled without end | `qemu-arm _mk/5/browsers/engine/tests/boxes item.html` on Hacker News's comments page (368 comments, 1.3 MB), after the fix above | `Fatal error: uncaught exception Invalid_argument("index out of bounds")` in `Hashtbl.resize` from Cascade's and Computed's tables of elements; on mini-9pi, "out of memory" first | two things. The runtime's hash walked depth first from a block's last field (ocaml-light's): an element was hashed by its last descendants', and the page's rows, alike at their end, put 13,852 of its 27,841 elements in one bucket (868 by OCaml's walk, breadth first). And lib_core's Hashtbl (ocaml-light's) resized whenever a bucket was longer than `max_len`, then doubled it: about 13 doublings for that bucket, 1, 2, 4 million words, then past the most a block holds on 32 bits. Fixed 2026-10-21: the hash breadth first, as OCaml's (4.00 on); the table grown by its number of entries, as OCaml's, never past `Sys.max_array_length` (`languages/ml/tests/modern/hashtables.ml`: 4,000 keys of one hash). The page then whole under qemu-arm: 57.6 MB alive, 411 s |
| mini-netscape on mini-9pi: the progress bar empty, then the page whole at once | the author, 2026-10-21 ("the progress bar didn't seem to really work; it was empty and then suddently the new page (HN) appeared fully rendered"); under QEMU, Hacker News's comments, a screen every 30 s: "Loading ..." and an empty bar for 3.5 minutes, then "Loading pictures: 1 left" | the bar empty while the page is fetched, read, its sheets fetched and laid out | two things. Tab's first piece did all of that (the bar 0 of 1 throughout); and on mini-ml's threads a piece runs whole in the update's yield, and the window gave the worker the next piece at each update, a late frame owing several: the pieces ran before a frame was drawn. Fixed: the page's pieces Page (fetched), Read, Sheet each, Styled (Tab), and beside a worker that is a thread, not a domain, the next piece only once the window has drawn (Netscape, as with worker=off). The recorded sessions' frame numbers moved by the pieces each page now takes, and their last frames the same as recorded; `loading`, mid-way, recorded again (the bar's fill) |
| mini-mk on mini-9pi: jobs at once read each other's $stem and $target | the whole build on the card, the Pi 2 under QEMU with four cores (plan_self_hosting.md, 2026-10-21; NPROC=4: one core before, and it built) | every directory failed: `cannot open core/Seq.ml` in lib_core (Seq is collections/'s: core's rule's recipe with Seq's stem) | mini-mk forks a job (CapUnix.fork) then execve's it with its environment; Plan 9's execve writes that environment into /env, and Plan 9's fork (lib_core's: RFPROC, RFFDG, no RFENVG, on purpose: rc and its children share /env) gave the four jobs one /env, each writing its variables over the others' before the shell read them. Fixed: Recipe.spawn forks as Plan 9's mk does, Sys_plan9.rfork with RFENVG (a copy of the environment of its own; on Linux a fork). Tried first and undone: execve taking a clean group (RFCENVG) itself; then `ed`'s `w /env/t` was no longer the shell's (check-ix's session-ix) |
| mini-9pi on a Pi 1/2: the clock stops for 71 minutes | the whole build on the card, the Pi 2 under QEMU, one core (plan_self_hosting.md, 2026-10-21) | after about 73 minutes every `time` says 0.00r: Proc.ticks no longer moves (no tick: no preemption, a sleep never ends) | pi1/machine.c's timer_arm read the counter (CLO) and wrote the compare (C3) 10 ms past it; the match is on equality, so a compare the counter is already past when written rings only when the counter comes round, 2^32 µs (71.6 minutes) later, and the 30-bit tick count then sees one tick (2^32 is four turns of 2^30): the 71 minutes lost. Under QEMU a vCPU held up between the read and the write (the timer's MMIO takes the BQL, which the main loop can hold through the card's I/O) does it. Not the wrap of the counter itself: a QEMU with `-icount shift=0,sleep=off` slept 4,400 s past 2^32 µs, the clock fine. Fixed: timer_arm writes the compare again until it is ahead of the counter or has rung (pi4's generic timer counts down a relative value: not concerned). Checked: the Pi 2 and Pi 1 kernels built, `time sleep 3` 3.28 s on the Pi 2's |
| mini-9pi: the kernel stuck after 20 minutes of a build | the whole build on the card, the Pi 2 under QEMU, with ab01afe9's Kfs (a cache of 32 MB) | at lib_playground/platforms, the vCPU at 100%, nothing more written to the card; the same directory alone built in 61 s | Kfs kept its 4 KB pieces as strings of the kernel's OCaml heap, and the kernel's malloc never takes back what it gave (libc.c's free does nothing): /dev/swap's kernel malloc went from 15 MB to 72 MB on reading /bin once, toward its limit of 96, which a build's reads and writes reached (the kernel's out of memory). Fixed: each piece in a page of the processes' memory (Mmu.kalloc, given back with kfree when the cache is forgotten), the table only their addresses; the same reads leave the heap at 17 MB. Also a count of the pieces, ocaml-light's Hashtbl.length looking at every bucket |
| mini-mkdir -p: a parent made meanwhile by another is an error | the whole build on the card, games (its mkfile building four directories in parallel, each with `mkdir -p ../../_mk/5-plan9/games/<dir>`); on Linux, eight `mkdir -p race/x/y/z$i` in parallel, 30 times | `mkdir: can't create ../../_mk/5-plan9/games: permission denied`, games failed (both builds of 2026-10-21); on Linux, one in 30 rounds: `race/x already exists` | between `exists` saying no and its create, another made the directory; makedir looked a second time too. Fixed: with -p, makedir does not look again, and a create that fails is fine when the directory is now there (as GNU's mkdir -p); 200 rounds, no error |
| mini-cc built by mini-ml: 5 of libc's objects not the bytes of mini-cc built by OCaml | the whole build on the card against the same sources' on Linux (plan_self_hosting.md, 2026-10-22): `libc/ix/fmt.5`, `vlrt.5`, `os/plan9/convD2M.5`, `convM2D.5`, `runtime.5` (and so `libc.a`); the same with mini-cc for arm32 Linux under `qemu-arm` | the same listings (`-S`), objects 10 to 242 bytes apart | Asm.save marshalled with sharing kept: a pair met twice was one block in memory for mini-cc built by OCaml, two for mini-cc built by mini-ml, so a back reference in one file and the pair again in the other. Fixed: Asm.save and Link.member_of with No_sharing, an object's bytes its value's alone (5% more); the 72 C files of lib_core and 5 units of mini-ml, arm32 against native: the same |
| mini-netscape: the address in argv not loaded | the author, 2026-10-21: `./bin/mini-netscape https://aryx.github.io/ocaml-elm-playground/games/#first-person` | about:home shown | only `url=address` was read; a bare word with `:`, `/` or `.` is now the address (its `=` put back: `item?id=5`) |
| mini-netscape: `repeat(auto-fill, ...)` columns ignored, pictures far too big | the author, 2026-10-21, the games page above ("in chrome, the images looks small on the same page"): `grid-template-columns: repeat(auto-fill, minmax(160px, 1fr))`, `.card img { width: 100% }` | one column the page's width, each picture about 970 px | Css_grid read `repeat` with a count only. Fixed: auto-fill and auto-fit give as many tracks as fit in the width with the gaps, one at least (Css_grid.repetitions; auto-fit's empty tracks not collapsed); five columns of about 180 px there. Unit_grid_layout: the case |
| tiny-kernel: a tracer never woken after its process's wait ended | `rc`, then `{ for(i in 1 2 3) { sleep 1; echo $i } } &` and `trace $apid` (plan_tiny_debugger.md, 2026-10-21) | the trace stopped after the third `fork() = ...`, the machine idle until the timeout: the loop's last wait never said | runnable: a Waiting process whose call ended and that its tracer asked to stop after it (waited) is stopped and its `ret` line kept for the tracer, then the scan went on with the processes after it; the tracer, waiting in `ready` before it in the list, was already passed over, and idle retries nothing but at a key, the mouse, the network or an alarm. Fixed: the scan starts again from the first after such a stop. make check's session 26 attaches trace and debug to that loop |
| dune: `The package "ix" is defined more than once` | `make -C kernels/9pi self` (tests/self.sh, 2026-10-22), then `dune build` | dune read build/self/src, the card's /src copied out, the repository with its dune-project | kernels/9pi/dune: `(dirs :standard \ build)` |
| draw platform: cameltry's turned walls not drawn on mini-9pi | the author, 2026-10-22, a card built while stage B was being written (notes_opti_inventory.md, O30): "lots of the background rectangles were not drawn" | the maze's walls missing once it turned; the kernel never sent their polygons ('P' messages printed by Devdraw) | a culling check (`shown_points`) wrapped the thin-line branch of `rectangle` in an `if` without `begin ... end`: the `else polygon` that followed became that `if`'s, both branches unit, no compiler said. Fixed with `begin ... end`; seen fixed under QEMU |
| Redraw on mini-9pi: a word typed in mini-office, 4 s a frame | `kernels/9pi/tests/perf/redraw.sh office`, 2026-10-22, Redraw comparing inside groups (O30) | a frame now and then took 3.6 s: a paragraph reflowed, 1,500 words moved, compared through `only_in`'s table (mini-ml's hash, 10 values deep, likely reaches no word's place: one bucket) | past 64 shapes left to compare, the whole picture (`Redraw.many`), 90 ms; the hash not changed |
| mini-9pi on the Pi 2: TinyCameltry slows from 50 frames a second to 33 after a while | `cameltry 'stats=on'` outside rio on the author's Pi 2 (a 2B v1.2, Cortex-A53), 2026-10-21 and 22, today's card and 2026-10-12's alike: "it also drops after some time at around 33fps"; a reboot fast again for a while | 50, then 33; nothing of it under QEMU (flat for 11 minutes), the kernel's memory steady (14 to 17 MB), the game's logic flat on Linux over 128,000 frames | not the kernel: the board's clock. The firmware lets the ARM fall to its least, 600 MHz, after a while when no system asks for more, and mini-9pi does not ask; 50 x 600/900 = 33. Found by the firmware's readings (`board_sense`, 923d2f0d): after the game `/dev/cputype` said 600 ("I think it was 900 before"), 42 degrees, `/dev/cputhrottle` none: neither heat nor power. config.txt's `force_turbo=1` was in the Pi 1's section alone. Fixed 2026-10-22 (78fe7630): `force_turbo=1` under `[pi2]`, no over_voltage; on the board 49 or 41 by where in the maze, 900 after, 60 standing still. Not done, on purpose (the author: "it's fine it depends on config.txt"): the kernel asking for its full speed, as Linux does |
| dune: two modules of one name in a program, linked without a word | mini-doom's Play split into World, Collide, Specials, Play (2026-10-22); lib_physics has a Collide, linked through lib_playground; both libraries `(wrapped false)` | `-dump-frame 200 -script up:1-100` a segmentation fault, 2-frame views another picture; dune build said nothing | one of the two Collide's code called with the other's values (no type check across the link). Fixed by the name: mini-doom's is Collision. Any new unit of a `(wrapped false)` library: its name looked for in the whole tree first (`find . -name X.ml`) |
| mini-ml -O3 (ssa's immediates): a constant past 31 bits judged by the host's int | GitHub's test-all, fixpoint-arm (`mkfiles/fixpoint.sh 5`), 2026-10-22, after 2f68061d made -O3 the mkfiles' MLOPT (the author: "GHA CI seems to be failing") | the first and second builds' Cff, Type1, TinyLibSystem, TinyMachine, TinyMachineCPU objects and so 12 tiny programs differ; with MLOPT=-O0 none | ssa/Emit.ml's `small` (a constant an instruction's operand) read Const's host value: mini-ml on OCaml's 63 bits saw `0x80000000` as 2147483648 (not small), mini-ml on arm's 31 bits as 0 (small): the same program, other code. Worse, `2 * n + 1 < 256` wraps on 31 bits: 946684800 (TinyLibSystem's 2000-01-01) taken as small by mini-ml on arm, `SUB $-254114048` for 1893369600, bit 31 lost: a wrong value. Fixed: the constant as the target's word holds it (`tagged`, shifted back), and `n < 128`. Checked in the CI image: fixpoint.sh 5 and 7 the same files, make test-ml |
| mini-9pi: an exec argument past 1 KB refused, 25 directories not built on the card | the whole build on the card, the Pi 2 under QEMU (`make -C kernels/9pi self`, 2026-10-22), after 112d2442 (mkfiles/libs.rc) | `echo: bad arg in system call`, then `mklib:24: syntax error; bad include program status` in lib_graphics, and every library and program after it that needs it (lib_playground, the games, the browsers, office, page, troff, man) | libs.rc gives mk its variables by one echo of each, `LOCAL=` with a library's files in one argument (lib_graphics's 93 files: 1.6 KB); the kernel's exec read each argument with Usermem.user_string's bound maxpath, 1,024 bytes (Plan 9's sysexec bounds only the arguments' total, by the stack). Fixed: an argument may take what the stack allows (Exec.maxargs, 256 KB), user_string faulting in a page at a time, as it reaches it. Seen on Linux by no test: Linux's limit is 128 KB an argument |
| mini-9pi on QEMU's Pi 4: a kernel fault at the end of the boot | `make BOARD=pi4 COMPILER=ix ix` in kernels/9pi, the image under QEMU 11.1's raspi4b (plan_pi4.md, 2026-10-23) | `kernel fault: in the kernel, esr 0000000096000050, elr ffffff8000082dc8, far ffffff80fe104000` after the memory's line: a bus error (DFSC 0x10), writing in io_set32 | Rng.start (70b6b2bf, 2026-10-11: /dev/random by the board's generator) writes the RNG200's control; QEMU's raspi4b has no generator (raspi4b.c takes it out of the device tree, bcm2838's peripherals map nothing at 0xFE104000), and an access to nothing is a bus error. mini-qemu's Pi 4 has one, so its runs said nothing, and the Pi 4 under QEMU was not booted since. Fixed: Machine.io_probe on the Pi 4 (the kernel's exception entry answers a probe: pi4/l.s and start.s, as the Pi 1's start.s), Rng probes first. On the way, mini-cc dropped io_probe's `(void)*p`: as 7c (goken's says "result of operation not used"), a load whose value is not used goes, volatile or not; the value is kept in a global |
| mini-ld -map: a 64-bit address printed without its top bit | `mini-ld -m 7 -map -T 0xffffff8000080000 ...`, mini-9pi4's `kernel8.img.map` (2026-10-23) | `7fffff8000080000 vectors` for 0xffffff8000080000 | the address is an OCaml int (63 bits) printed by `%08x`. Open: `Int64.of_int` would give it back on a 64-bit host, not with mini-ld built for arm (ints of 31 bits); meanwhile a map's address reads with its top bit set |
| mini-ml for arm: shifts and min_int computed with the host's 63 bits | `languages/ml/tests/run.sh 5 W tiny/arith.ml tiny/strings.ml` at a75924a0 (2026-10-23, seen while checking libc's assembly memmove: the same with port's C memmove) | arith: `-1 lsr 60` prints 7 (arm's 31 bits: 0), `max_int min_int ...` 4611686018427387903 -4611686018427387904 for 1073741823 -1073741824; strings: `-1234504611686018427387903` | open, not looked into: the values are 63 bits' (`(2^63 - 1) lsr 60` is 7), as if a shift of constants were folded on the host's ints (Pervasives' `min_int` is `1 lsl ...`, `max_int` is `min_int - 1`); the row of 2026-10-22 above (ssa's immediates) is of the same family. arm64 passes the same 22 programs |

## lib_audio's louder and a recording (2026-10-23, mini-quake's game)

| program | input | what it does | where, why |
|---|---|---|---|
| lib_playground's Audio (and the playground's) | `Audio.wav bytes \|> Audio.louder 0.1`, played | as loud as `Audio.wav bytes`: mini-doom's and mini-quake's sounds were as loud far as near (their distance's attenuation did nothing, only the pan) | Synth.louder is map_voices's, which leaves Samples as they are; fixed in ix (the samples times k), the playground's still has it. Found by mini-quake's master volume changing no sample of a recorded session |

## mini-ml's runtime: a block past the largest (2026-10-23, mini-doom's music)

| program | input | what it does | where, why |
|---|---|---|---|
| mini-ml's runtime (arm) | `Array.make 8_219_262 0.` (mini-doom's first song rendered whole by `Audio.midi`, `Music.render_score`: 186 s of samples) | a block whose header says another size (8,219,262 words in the 22 bits of a 32-bit header's size); with the young generation the collector then walks garbage, a fault in `copy` at mini-doom's start under qemu-arm and on the card; before, the same header, unnoticed | OCaml raises `Invalid_argument "Array.make"` past `Max_wosize` (4M words on 32 bits); mini-ml's `make_vect` checked only n < 0. Fixed: `make_vect` and `create_string` raise as OCaml's, `ml_alloc` refuses any other (a fatal error); `tests/runtime/too_large.ml`. And mini-doom's music is `Audio.play_midi`, a block at a time (`Music.play_score`), as `play_ogg` and `play_module` are. Found by a check written for it: before each minor collection, every old field pointing to a young block must be remembered (not kept) |

## mini-ld (arm64): a register index dropped (2026-10-26, plan_ml_speed.md's stage 2)

| program | input | what it does | where, why |
|---|---|---|---|
| mini-asm and mini-ld, arm64 | `MOVBU (R1)(R2), R3` and `MOVB R3, (R1)(R2)` (7a's register offset), tried for a byte at an untagged index | assembled and linked without a word: `ldrb w3, [x1]` and `strb w3, [x1]`, the index gone | mini-asm parses the index (Parser_asm's `index`), Arm64.aclass classifies a memory operand by its base and offset alone (7l's register-offset loads and stores are not there). Nothing in the tree used the form (Emit adds the index into a register first). Now an error, `a register index: not on arm64`; the encodings themselves (LDRB/STRB register, 0x38606800 and 0x38206800) not added |

## mini-ml -boxed-floats (arm): float_array never ends (2026-10-26, plan_ml_speed.md)

| program | input | what it does | where, why |
|---|---|---|---|
| mini-ml -O3 -boxed-floats, arm | `ML_FLAGS='-O3 -boxed-floats' languages/ml/tests/run.sh 5 W languages/ml/tests/runtime/float_array.ml` | the program runs until the test's timeout; arm64 passes, and arm without `-boxed-floats` | open, not looked into. Not stages 1 and 2's: HEAD before them does the same, and with `-tagged-ints`. `-boxed-floats` (Unbox off) is a switch to debug Unbox with, no build uses it |

## mini-ml's summaries: not the same bytes by both compilers (2026-10-27, make self's first night)

| program | input | what it does | where, why |
|---|---|---|---|
| mini-ml -O3's summaries (X.inline) | `make -C kernels/9pi self-quick` (the card's mini-ml, built by mini-ml, against Linux's, built by OCaml) | the objects the same, 13 summaries not (lib_core's, Hello.inline) | three causes, each found when the one before was fixed: Typing.places's spans and Typing.min_max_globals's names came out of a Hashtbl.fold, in the order of the table's hash, OCaml's runtime's or lib_core's (now sorted); and Summary.to_string marshalled with sharing, which blocks are one depending on the compiler that built mini-ml (now No_sharing, as Asm.save's objects: 18% larger, 25 KB for self-quick's). Since the summaries came (88b5dda9, 2026-10-26); make test's smoke test compares objects and programs only |

## CI red since 2026-10-23: what passed here only (2026-10-27)

docker.yml's make test on GitHub (x86-64, four cores, OCaml 4.14.2 and
5.5.1) against make test here (arm64, 64 cores, OCaml 4.14).

| program | input | what it does | where, why |
|---|---|---|---|
| tiny-ml built by OCaml 5 | `TinyML.exe -c -nostdlib -o Stdlib.tm tiny/TinyLibCore/Stdlib.ml`, by `_build` and by `_build5` (make test's "t-ix built in tiny-kernel" on 5.5.1) | `Stdlib.tmi` one byte apart (byte 24: 0x23, 0x20), so the host's library is not the one tiny-kernel builds | OCaml 5's Marshal writes a block of 8 fields or more with two bits of its header set (its color), 4.14's and TinyLibCore's do not (checked: a tuple of 8, an array of 9); the interface record had 8. Its name, globals and curry functions in one triple: 6 fields. make test's OCaml 5 job now compiles TinyLibCore by both tiny-mls and compares (m-ix's same() skips its comparison under OCaml 5 for the same reason) |
| mini-page | `apps/page/tests/frames.sh` on x86 (picture-turned: a PNG turned a quarter) | another frame than both recorded (OCaml's on arm64, mini-ml's) | the picture turned by Affine.rotate (cos (pi/2) is 6e-17, not 0), its products summed by Affine.compose, invert, apply: fused (fmadd) by OCaml on arm64, not on x86 nor by mini-ml, a pixel at an edge on either side. Affine.rotate_degrees: a quarter turn exactly 0 and 1, each product exact; the arm64 frame is then mini-ml's, the line one sum |
| tiny-ml's test tail_andor | `tiny/tests/TinyML_test.sh languages/ml/tests/tiny/tail_andor.ml` under make test on four cores | exit 124: over its 60 s | ten million calls, 34 s a run under tiny-cpu here; a million (3.5 s) is still deeper than both stacks |
| tiny-kernel's network test | make test with two long emulations running (load 18 to 27) | linux.py's `GET /bin/ping` (60 KB over the emulated wire): a timeout, `(0, '', 59)` (59: the exception's text) | its 60 s, near the edge under load; alone it passes. make test then started its 135 jobs at once: on four cores (`taskset -c 0-3 make test`) six jobs went over their timeouts (tiny-ml's loops and tail_andor, TinyLibCore, tiny-browser, mini-ed's list.ed, two boots). Now as many jobs at once as the cores (a pipe of tokens): the timeouts as they were, but the two boots' wait, 30 s (5 times mini-xv6's 5.3 s and the step's 6.2; 15 was over on four cores). This test still fails under load: GET /bin/ takes 25.6 s of its 60 alone (the others 0 to 1.3 s), the listing likely rebuilt at each read of an entry |
| mini-ml -O's Unbox | `make test-fixpoint-arm` (test-all on GitHub, and here): mini-doom, mini-quake, mini-virtuaracing; `make test-fixpoint`: gui7crud, gui7flight | the programs of mini-ml built by OCaml and by ix not the same: two doubles' slots swapped (quake's Alias.ml, `-S`: `24(R13)` and `32(R13)`), the same instructions | b0d4877c's sinking of a double's box walked its reads with Hashtbl.iter: a block's boxes in the order of the hash of the stdlib that built mini-ml (OCaml's, lib_core's). The values sorted first: both fixed points pass. make test has no fixed point (5 minutes each), so it let it through |
| mini-9pi's /env | make self-mix's games on the card (GitHub, and here at 6020ad2f): doom, quake, virtua, and their -soft builds; by hand, on the built card: `mk -f t` with `<mkfile` and a recipe `echo $#LOCAL` in games/racing/virtua | ml's usage, `-o …/Mesh.5` and no file: the recipe's `$LOCAL` empty (`$#LOCAL` 0), the line mk printed complete | mk passes its variables to a recipe by the environment, written to /env at exec; Devenv's maxenvsize, Plan 9's 16300, refused LOCAL (the games' own files and every library's sources, 18 to 20 KB since LIBSRC joined it), and execve dropped the error without a word. maxenvsize 1 MB; execve says a variable it could not pass. Checked: on that card with the new kernel `$#LOCAL` is 499 and virtua builds, the Linux build's program byte for byte. Linux's environment has no such limit: only the card saw it |
| tiny-kernel's read of a directory | tiny-kernel's network test (linux.py's `GET /bin/`, httpd reading /bin an entry at a time) | 25.6 s of its 60 alone, over it under load (make test on 64 cores, load 20) | each read made the whole listing (contents) again for its 80 bytes: /bin's 55 entries, 55 listings. The open file keeps it, made at the read from offset 0: 0.6 s, the test 30 s to 5. Found besides, not this change's: tiny-kernel's make check's tetris.wav, another sum at HEAD already; tiny-machine's cores test, its percentages another under load (passes alone) |
| mini-9pi's fork, mini-rc's | make self-mix's games on the card (here at f586eed1: doom-soft's `sound/Sound.ml:6: unbound module Audio`, a silent `exit(1)`; on GitHub: ml's usage, no file); by hand, on the built card: 60 `sleep 40 &`, then `` x=`{ {for(d in $L) cat $d/dirs} \| awk '!seen[$0]++'} `` | the 60th fork: `Unix_error(23, "fork")` uncaught, the console's rc ended, the kernel's panic (boot process died); in a build, a backquote's list cut at a line (doom-soft's LIBI after lib_networking: no Audio), no word said | the process table's 64 slots full (seven games' mk at once, each with its rc, walk, awk, cat): sysrfork failed, "no free processes", where Plan 9's newproc waits (resrcwait("no procs")); mini-rc's fork raised Unix_error, in a child (a pipe's command) caught by Process.fork's `with _ -> 1`: the pipe's writer gone, its reader's list short. Now the fork waits for a slot (tsleep 300), and mini-rc says a failed fork (`rc: fork: …`, Plan 9's Xerror): the test's backquote 104 words with the table full |
| mini-9pi's dup | reading Kchan.fdalloc_at; then on the card (the self card under QEMU raspi2b): `echo hi >[1=1] \| wc` (rc's `>[1=1]` is `dup(1, 1)`) | wc waits for ever, the shell with it (`echo hi \| wc` answers) | sysdup's incref not undone: the chan's cref one too many, the pipe's writer never closed. fdalloc_at closed the old chan only when it was another (`o != c`); Plan 9's dup closes it whatever it is. Fixed 2026-10-28: closed whatever it is; `1 1 3` and the shell back; the line in tests/session-card-misc (check-card) |
| tiny-kernel's tetris.wav | make check in tiny/TinyKernel (test-long, test-all's "long" on GitHub) | `3343299661 148332` recorded (89ff0724); `334294783 148312` at HEAD, the same from a clone (f586eed1, twice; since f8cc6e5a); `2233946262 148372` from 89ff0724 to f8cc6e5a~1 | the recorded sum not made again even at its own commit: likely made from a tree with changes not committed. Re-recorded 2026-10-27, `334294783 148312` (cdaece28, the author's "let's commit the tetris.wav sum"): wrong too, test-all failed again at a78fd610. That sum came from `make _make/check/tetris.wav.sum` alone, and check's `-date 820540800 -seed 1` is given to MACHINE only under check (its target-specific override); with them, HEAD's tools in a clean copy make `2673562068 148312`, twice. Re-recorded 2026-10-28, `2673562068 148312`; moved again the same day (`2253350543 148312` at 284a1bd4: other sessions' commits changed the image). The sum dropped (the author: "do we need those checksum test?"): tetris's music checked heard, its length and its samples not silent; korobeiniki.wav's sum keeps the sound's bytes |
| mini-9pi's pprint | make self-mix's games at 7f7ce094, on GitHub and here; here traced (a kernel printing each exit's status): `ml 705` and `ml 713` ended with `sys: trap: fault: virtual memory allocation failed va=0x4780000 pc=0x1b486c` | the log has no `ml 705: suicide: ...` line: mk says `exit status=exit(1)`, nothing else | Sysproc.pprint wrote at the chan's offset and left it there; Plan 9's pprint moves it (`c->offset += n`). The build's processes share the log's chan (`>/tmp/self.log >[2=1]`): the next write went over the line. Fixed 2026-10-28: the offset moved past it. Not checked on the card yet that the line now stays |
| mini-rc's child | reading Process.fork, while looking for the silent exit(1) above (not the cause there) | an exception other than rc's Error in a forked child (a pipe's open, Sys_error) ends it with status 1 and no word | Process.fork's `try f () with _ -> 1`. Fixed 2026-10-28: the child says `rc: ` and the exception, then 1 |
| tiny-machine's -net-forward | docker.yml's build (4.14.2) at 085464be (amd64), make test's "tiny-kernel: its network"; passed at a78fd610, the same code. Here: a tiny-machine-socket beside a copy of tiny-machine whose `listen` sleeps 2 s from its fourth start, then `linux.py` with that tiny-machine | `GET /bin/ping`: `(0, '', 59)`, the 59 bytes `URLError(ConnectionRefusedError(111, 'Connection refused'))`; `/nothing` refused; httpd's log stops at /hi.txt; the capture 96 packets of 100. The same four failures here with the slow helper; 16 runs at once and 12 on two cores pass without it | each `tiny-machine-socket listen` takes one connection and closes its socket; the next helper is started when tiny-machine's poll sees the first's, and until it has bound the port a client's connect is refused. linux.py asks the next page at once: a slow start of the helper (a loaded runner) and the page is refused. Row 297's "a timeout" was likely this too. Fixed 2026-10-28: listen keeps its socket for the run (connections wait in its queue), each connection relayed by a child of its own on two named pipes, whose names tiny-machine reads, a line; lib_core's Unix got mkfifo (mini-ml compiles the helper) |
| games/mkfile on the card | make self-mix's games (7f7ce094, 343d7140); here `cd /src/games; mk` on the built card, which directories fail changes from run to run (arcade's link; doom, quake, virtua) | ml killed: `sys: trap: fault: virtual memory allocation failed` (the pprint row above) | the seven directories' mk at once, each with NPROC jobs: under QEMU NPROC is 1, seven compiles of the games at once (doom's, quake's, virtua's) past the 864 MB the card's processes have; arcade alone builds. Fixed 2026-10-28: NPROC directories at once, each mk NPROC divided among the seven (at least 1): on the card one after the other, all 54 of arcade's and virtua's files made; Linux with NPROC 32 the seven at once, 4 jobs each. Not done: a fault that waits for a page (Plan 9's newpage, then killbig with no swap: the build would still lose a compile), a swap |
| four directories' units made in any order | make self-mix's last failure (a78fd610 on GitHub; here at f586eed1): 27 files the card made not Linux's, all of apps/music/play, browsers/netscape, kernels/9pi/buses/user/usbd, languages/smalltalk/hosts/draw. Here, in the self build's source tree: `NPROC=4 mini-mk O=5 OS=plan9` in usbd, then `NPROC=1` | usbd's Usbbus.5 by NPROC 4: 4113 items, `Hid.idle` called; by NPROC 1 (and the card's, NPROC 1 under QEMU): 4173, its body inlined (60 instructions more, every later branch's target moved). `ml -S` on both machines the same listing, the inlined one, once both builds were over. NPROC 1 on Linux made the card's bytes in all four directories | not the card's compiler: the summaries (`.inline`) a unit reads are its directory's, beside its object, and a unit compiled before another's summary is written inlines nothing from it. These mkfiles, hand-written, have one `$D/%.$O` rule and no `.depend` (mkfiles/depend.rc, which mkprog and mklib include): with NPROC 4 Hid and Usbbus compiled at once. The Linux build is the wrong one, and a build changes with its NPROC. Fixed 2026-10-28: each of the four a depend target and its .depend (mkfiles/depend.rc, as mkprog's; the top's mini-mk depend finds them): each directory made from nothing with NPROC 1 and 8, the same bytes (145 files) |
| lib_crypto's Sha1 on arm | make self-mix's last failure (run 40705054318 on GitHub, 2026-10-28): one file of 27 left, lib_crypto/Sha1.inline; here, Sha1.string "abc" compiled by mini-ml for arm (languages/ml/tests/run.sh 5, under qemu-arm) | `ed24db5f…`, not `a9993e36…`: every hash wrong on arm (mini-git's objects, tiny-vcs'); the card's Sha1.inline other bytes than Linux's, Sha1.5 the same | its five words in ints, masked by 0xffffffff, its constants 0xefcdab89 and others past 31 bits: an int is 31 bits on arm. The host's mini-ml, compiling for arm, kept them whole in the summary (`03 00 00 00 00 ef cd ab 89`), the card's wrapped: mini-ml -m 5 on a 64-bit host does not reduce an int literal to the target's width (not fixed). Fixed 2026-10-28: Sha1 in Int32, as Sha256 (twice as slow on the host, 64 MB in 2.1 s); "abc" right under qemu-arm. Chacha20 and Poly1305 have their 63-bit path only where Sys.int_size is 63; Gcm's counter (inc32) still 32 bits in an int, right while its top byte is 0 (a 12-byte IV's) |
| mkfiles/depend.rc on the card | make self-mix at 648a28c5 (run 40738642489 on GitHub, 2026-10-28): 18 minutes on the card, not the hours of a build | every directory failed at its first step: `dirname: '/boot/dirname' does not exist`, then `can't open: '../_mk/5-plan9/lib_core/.depend'`, `mk: ../mkfiles/mkdepend:12: syntax error; bad include program status`; no hello from C or OCaml | d1903220 put .depend beside the objects and made its directory by `` `{dirname $file} ``: Linux has dirname, Plan 9 has not (its basename -d, which Linux's has not); the directory never made, the file not written, each mkfile's include failed. make test builds on Linux only, so it passed. Fixed: the directory by sed (`s,/[^/]*$,,`), on both; the top mkfile's depend target the same |
| mini-ml -m 5's literals | make self-mix at beb2ab15 (run 40770577135 on GitHub, 2026-10-29): lib_crypto/Chacha20.inline the card's another; here, lib_crypto built for arm by the host's mini-ml and by fixpoint-arm's arm-built one (31-bit ints, as the card's) | the summaries not the same, the objects the same; test-fixpoint-arm said "6 not the first's" and passed (its comment: C objects) | Fold wrapped what it computes to the target's bits (31 for arm), not a literal: Chacha20's `let mask = 0xffffffff`, a toplevel constant since b769d818 in the summary, kept whole by the host, -1 on the card (the runtime's int_of_string keeps the low bits); Sha1's the same, before its Int32. The code is the same as each keeps 32 bits of it. Fixed 2026-10-29: Fold wraps a literal as the target reads it; the host's lib_crypto the arm-built one's, every file; test-fixpoint-arm 0 not the first's |
| kernels/9pi/tests/self.sh's .depend | the same run: 14 .depend files not Linux's | `differ: ./5-plan9/lib_networking/.depend` and 13 others, the card's build otherwise the same | since 2243c6f2 a .depend names other libraries' summaries by their absolute path (`/src/_mk/5-plan9/lib_crypto/Bignum.inline` on the card, BUILD/src/_mk/... on Linux), as the libraries' dirs files, which self.sh leaves out. Fixed: a .depend compared with Linux's tree path as the card's /src |
| browsers/netscape on the card | the same run: 95 minutes on the card (55 at 14:21 the day before, every directory built) | `Fatal error: out of memory` from ml and from ld in browsers/netscape; fixpoint-arm's build of it under qemu-arm passes | not found. Likely 2a011cf9 (in the run, not in the one before): a large block of no pointers in memory of its own, which Plan 9's sbrk never gives back, a dead one kept for the next it fits: the card's 864 MB fragmented by a big compile or link. Open |

## tiny-ml: two toplevel definitions of one name (2026-10-27, tiny-www's search)

| program | input | what it does | where, why |
|---|---|---|---|
| tiny-ml | TinyBrowserPage.ml with `let refresh attrs = ...` (a `<meta>`'s parser, `(string * string) list -> string`) and later `let refresh p = p.page_refresh` (`page -> string`, the one its .mli gives); TinyBrowser.ml calls `refresh sc.sc_page`; `tiny/TinyKernel`'s www.events session (`make O=... check/www.sum`) | www is killed at the end of each page: `trap 3 at 11368, 21954532` (in mlsys, the runtime); OCaml's build (`tiny/sdl`'s tiny-www, Host.exe) is right | under OCaml the later definition shadows the earlier one, and that is what the unit exports; tiny-ml seems to export the first one (the list parser, called on the page record). The parser was renamed `meta_refresh`. Cause (2026-10-28): a unit compiled apart (`tiny-ml -c`) wrote both names in its interface, the later first (compile_unit's defs, the latest first), and read_interface's Hashtbl.replace kept the last read: the earlier definition, with the later's type (the .mli's or inferred). Compiled whole, `export` reverses the list, so the same two units printed OCaml's 30, which hid it. Reproduction: `let f x = x + 1` then `let f x = x * 10` in Twice.ml, `print_int (Twice.f 3)` in another unit, each by `tiny-ml -c`: 4, not 30. Fixed: write_interface keeps a name's first entry, the later definition; TinyML_test.sh's "a name defined twice" |

## mini-ml's toolchain: found by plan_ml_speed.md's 4d (2026-10-28)

| program | input | what it does | where, why |
|---|---|---|---|
| mini-ld (arm), 5l | a CASE (mini-cc's switch, mini-ml's jump table) when the literal pool's reach runs out inside its table | the pool and a B around it laid among the BCASEs: the table's words moved, the jumps wrong, silently | linker/Arm.ml's layout checked the pool after each instruction, as Plan 9's 5l (linkers/5lk/span.c's checkpool); fixed: never inside a table, and before a CASE as at its end (Go's 5l's casesz) |
| mini-asm (Parser_asm) | any unit, mini-ml's own output most | each branch to a label looked up by List.assoc in the list of all: quadratic in a unit's branches (2% of mini-ml compiling its Lower, Typing, Ssa_build) | fixed: an array by the fixup's number |
| mini-ld (arm64) | any large link (mini-ml's: 8.1 s by OCaml's build of mini-ld) | each constant of the literal pool searched by List.assoc_opt in all those pending, flushed only past 1 MB: quadratic, 70% of the link | fixed: a Hashtbl beside the list (plan_ml_speed.md) |
| networking/tests/tls.sh | every `make test` (it runs tls.sh twice) | an `openssl s_server` left running after each run, for good: 272 on this machine after 2.7 days, 1.9 GB, each on a port of its own | the third server (AES-128-GCM, ECDSA) was never killed, its `$pid` taken by the next one's and the exit trap killing only the last; fixed: its kill and wait |
| mkfiles/depend.rc, under another session's scratch copy | that session's builds in its copy (`c2/lib_core`, f2ff6372's -depend), 2026-10-28 | an endless chain of `rc`, each starting `rc ../mkfiles/depend.rc` with its parent's arguments: 46,880 processes and 171 GB in ten minutes, then again (22,903) after the copy was deleted; the machine unusable | found 2026-10-28 (here: a scope of 30 tasks, `systemd-run --user --scope -p TasksMax=30`, `mini-rc -c 'mini-rc s.rc'`, s.rc an echo: forks to the limit, no echo): mini-rc's -c set the variable cflag, which rc exports like any; a child rc run on a file imported it, and rcmain's `if(! ~ $#cflag 0) eval $cflag` ran the parent's command again, not its file: that one started the same child, without end. The new depend.rc was the first file run from an `<|` include (mk runs it by `rc -c`; recipes go on rc's input). Fixed: cflag set at each start, empty without -c; the same test prints the line once. The depend.rc change was not the cause; it waits, tested so before any build |
| languages/ml/tests/run.sh, GAS=1 | `GAS=1 run.sh 5 w runtime/apply.ml` (any program) | `FAIL apply: gcc: ... undefined reference to USED` | the runtime by gcc (runtime.c's `overflowed`, `ml_raise_trace`) uses Plan 9's USED, which only lib_core/libc's u.h defines; since 53bd4d21 or before. Not fixed |
| shell/tests/differential.sh | a run where `mktemp -d` fails (`TMPDIR=/nonexistent differential.sh check corpus/globbing.rc`); found 2026-10-28 looking for where the checkout's top got `a.c b.c .hidden d1/x.c d2/y.c` (empty, 15:23), the files its run_case makes | the case run in the current directory, then `rm -rf` of that directory: run from the checkout's top, the checkout deleted | `dir=$(cd "$(mktemp -d)" && pwd -P)`: mktemp's empty output made `cd ""`, which succeeds and stays (bash and dash), so dir was the current directory, and the case's cleanup `rm -rf "$dir"` removes it. The checkout was intact, so the stray files came another way (likely the line run by hand), not found. Fixed: mktemp's result checked, the case failed without it; the same run says FAIL and makes and removes nothing |
| tiny/mkfile, mini-ml's summaries | `make test-fixpoint` or `test-fixpoint-arm` (GitHub's test-all, red at 17:29, 18:22, 18:46 on 2026-10-28; green between); by hand: `mini-ml -m 7 -O3 -I TinyBrowser ... TinyBrowser/TinyBrowserHttp.ml` once with `TinyBrowserText.inline` in its `-I` and once without, 57,006 bytes and 54,797 | one build's `TinyBrowserHttp` and `tiny-machine` not the next one's | TinyBrowserHttp opens TinyBrowserText and inlines its functions when its summary is there (88b5dda9); the .depend had no line for TinyBrowser's units (DEPDIRS left them out, as tiny-ml's: since 5a0d5c15 and c1c443bd three are tiny-machine's) and the mkfile's own line named TinyBrowserText.ml, the source: the two compiled side by side, by NPROC. Fixed: DEPDIRS and DEPUNITS name them (TinyMachinePeer, Fetch and Web had the same race on TinyBrowserHttp). make test builds once: not seen there |
| lib_core, version_control, typesetting/troff, browsers/javascript mkfiles | `tests/depend_edges.sh` (new, 2026-10-28) on e79f1cb3 | `std_exit.7 names Pervasives.7`, `Diffmain.7` and `Merge3main.7 name Difftool.7`, troff's `Main.7 names CLI.7`, javascript's `CLI.7 names Js_eval.7, Js_value.7`: no edge, compiled side by side, as TinyBrowserHttp above | the .depend covers a library's UNITS or a program's SRC, not the other mains a mkfile compiles beside them: fixed, DEPMORE (mkprog's and mklib's, mklib's DEPDIRS with .), and std_exit in lib_core's DEPUNITS |
| mkfiles/depend.rc | a change to mkfiles/mklib or mkprog's DEPDIRS or DEPUNITS (DEPMORE's, 2026-10-28) | the directory's .depend not written again: older than its mkfile and its sources only, so the old edges kept until `mini-mk depend` | not fixed: a build from nothing (make test's, CI's) makes it anew; the main checkout's _mk keeps the old one |
| linker/tests/libc.sh, languages/c/tests/listing.sh, version_control/tests/build_plan9_diff.sh | `make test-goken` (test-all's goken, red since bff90213, 2026-10-21; seen 2026-10-29); by hand: `MKSHELL=mini-rc mk -a -n objtype=arm cputype=arm GOOS=linux` in ~/goken/lib_core/libc, 112 of 135 C files | `5l-FAIL alarm: unknown type 57`, `MINILD-FAIL args: undefined: exits`, then build_plan9_diff.sh's diff `undefined: exits`, the suite stopped | ix's Makefile exports MKSHELL=mini-rc (its recipes are rc); goken's mk ran its mkfile's backquotes with it ("mini-rc: No such file or directory") and listed libc without their files. Fixed: the three unset MKSHELL beside their goken PATH. Checked: `make test-goken` ok, 84 s |
| languages/ml/tests/corpus.sh, ocaml-light's tests | `make test-ocaml` (test-all's ocaml, red since 2086bc40 and a8b5fc5c, 2026-10-08) | `FAIL .../Lex/scan_aux.ml:21: unbound value String.create`, cmcaml.ml and io.ml the same, intext.ml's `output_value` | ix's stdlib gave them up that day (bytes as OCaml 4.06's; Marshal.to_channel), and four ocaml-light tests named them. Fixed in ~/ocaml-light, not skipped (the author: "we could also extend ocaml-light to support more functions (instead of skipping)"): the four with Bytes and Marshal's to_channel, from_channel, from_bytes (ocaml-light's Marshal given to_bytes and from_bytes, its bytes strings), so both compilers take them. Checked: corpus.sh 141 ok, 7 outside the subset, 0 failures (137 and 4 before); ocaml-light's test/ (its make, a clone built) ok, intext and io their Results |
| mini-ml's runtime on Plan 9, its large blocks (2a011cf9) | self-mix, every run since 2a011cf9 (2026-10-28; 40770577135, 40828897120); by hand: `mini-5i -y _mk/5-plan9/linker/mini-ld` with mini-netscape's link line (browsers/netscape, `mini-mk -n -a O=5 OS=plan9`), its brk calls | on the card `Fatal error: out of memory` in mini-netscape's link recipe (mk names it by its first command, `ml -start`), its three files missing; under mini-5i the break at 527 MB and rising | a block of no pointers of 2 MB or more taken from sbrk, kept when dead (Plan 9 gives nothing back), reused only by one it holds: a doubling buffer takes new memory each time. On Plan 9 the halves (192 MB each since 2fe7e116) and the value stack are 460 MB of bss, a mini-9pi process has 512 MB of addresses, its stack at the top: 44 MB for those. Fixed: no LARGE on Plan 9, the blocks in the halves as before (LARGE was for mini-5i on Linux, a block past a half). Checked: that link under mini-5i, no brk at all, its executable and map dune's mini-ld's, byte for byte; Netscape.ml's compile one brk, before and after |
| mini-5i (Memory), a Plan 9 program | `mini-5i ~/principia/ROOT/arch/arm/bin/tar cf a.tar f1` (2026-10-29, mini-tar's differential test) | `segmentation fault at 0x130e0`, a.tar empty: the pwrite of tar's buffer of 10 KB | mini-5i maps a Plan 9 program's heap as a segment of its own, from the page after the bss (Plan9's brk), and Memory's read_string and write_string took a range in one segment only: a buffer across the two faulted, where Plan 9's one segment holds both. Fixed: a range split at a segment's end, each part read or written in its own (the fast path as before); a hole between still faults |
| kernels/lib_machine/kernel.mk, `$(B)/bin/ld` | `make test-pi` (test-all's pi) in a new checkout: the Pi 4's kernels (BOARD=pi4) by ocaml-light, whose -output-obj runs "ld -r" with `$(B)/bin` first in PATH | the suite hung, a /bin/sh at 97% of a core for 24 minutes, test-all never ending | the wrapper was `exec $(KLD) "$@"`, and the Pi 4's KLD is ld (this machine's own): the script ran itself, for ever (the Pi 1's, arm-linux-gnueabihf-ld, was another name). Made once per B, so an old build directory hid it. Fixed: the wrapper given the linker's path, `command -v $(KLD)`. Checked: mini-xv6 for the Pi 4 in a new B, its wrapper `exec /usr/bin/ld`, linked; make test (the mini-9pi job's kernel, a new B) |
| kernels/steps step1-3 on the Pi 4, libc's arm64 memmove and memset (7001c4be) | `mini-mk check` in kernels/steps/step1 (test-ix's kernels' steps, where ~/work/TOOLCHAINS/qemu is; failing since 7001c4be, 2026-10-23); by hand: QEMU with `-d int,guest_errors` | "ok under mini-qemu", QEMU's console empty: a Data Abort, ESR 0x96000021 (an alignment fault), FAR 0xb68e9, in memmove's LDP | 9front's memmove and memset copy 16 bytes a turn by LDP and STP at any address ("arm64 loads and stores a word at any address"): true with the MMU on (normal memory), not with it off, as these steps run (device memory). mini-qemu checks no alignment. Fixed: the three steps link port's C memmove and memset before libc.a; libc keeps 9front's. Checked: steps 1-3 under mini-qemu and QEMU, in a copy built from nothing |
| mini-9pi for the Pi 1 by mini-mk (`mini-mk O=5` in kernels/9pi: mini-ml's OCaml, mini-cc's C), not run by make test then (its kernels ocaml-light's, or arm64's; tests/kernels_ix.sh is test-all's) | 2026-10-29: `_mk/5/kernels/9pi/kernel.img`, made in the main checkout's _mk, under mini-qemu with principia's card | no "Plan 9 from Bell Labs": `k` printed for ever (an abort while printing the last words, after the bss cleared). Its C by compat's code (`COPT=`) booted; `rt.5` alone by -O3 did not: the runtime's `scan_copies`, found by a listing made of compat's functions and -O3's, bisected (mini-asm assembles both), allocated R9 and R10, as 977e730c lets mini-cc -O3 do, where mini-ml's code keeps its value stack's top in R10. Not a miscompile: since d4263bba mini-ml's code takes R10 back from ml_vsp after a call of C, and ix built from nothing at HEAD boots (a copy: libs and the kernel by mini-mk, rc's prompt). The checkout's _mk had lib_core's objects made before d4263bba, linked with a runtime made after 977e730c: mk remakes an object when its sources change, not when the compiler's contract does. Found on the way: the mini-ld of before ae3358bf links the same objects into the same image (the table's change not it); the libc stand-in malloc's 64 MB `heap` is in the kernel's bss (kernels/lib_machine/libc.c's allocator is the Makefile's only). Now make test's "mini-9pi for the Pi 1 built by ix, booted to rc" (tests/lite.sh: from nothing, mini-qemu, rc's prompt), which a window like 977e730c's without d4263bba fails. Not fixed: _mk not remade when mini-ml or mini-cc change their conventions (a clean _mk, as make test's, is the remedy) |
| mini-ld's line table, an object with no history (debuggers/tests/walk.sh, plan_debugger.md's stage 3) | make test after the other session's 21658bd5, 2026-10-29: walk.sh's ML case, linked from the main checkout's `_mk/5-plan9` | `... < main < _main Pervasives.ml:17`: libc's assembly (rt0, vlop, memmove) given lines of lib_core's Pervasives.ml (`mini-where deepml 0x16d74`: `_main Pervasives.ml:9`) | Two causes. libc's assembly objects were from 2026-10-27, before mini-asm wrote a history (ae3358bf), and mk did not make them again (it rebuilds when a source changes, not its tool: as the Pi 1 kernel's R10 above). And a history-less object's own line numbers were in the table, read in the history before them (libmach, ours, takes the last one met), a file not theirs; walk.sh's "_main, no line" was these stale objects', passing by luck of which history came before. Fixed: mini-ld puts a history-less object's lines at 0, no line rather than a wrong one (Link.add_object); the 14 stale objects of `_mk/5` and `_mk/5-plan9` made again; walk.sh expects `_main rt0.s:17`, a build from nothing's |
| mini-5i: principia's acid with a float | `echo 'print(3.5)' \| mini-5i ~/principia/ROOT/arch/arm/bin/acid -l /dev/null` (2026-10-29, plan_debugger.md's stage 8, acid as mini-acid's reference) | `mini-5i: unimplemented instruction ee013190 at 19864` | a VFP move between a core register and a single (VMOV S, R: 5c's float code for acid's fval) that mini-5i's Plan 9 personality has not; open |
| mini-5i: principia's acid stops at its first error | `printf 'x\nprint(1)\n' \| mini-5i ~/principia/ROOT/arch/arm/bin/acid -l /dev/null` | `<stdin>:2: (error) x used but not set` and nothing after: print(1) is not run, where acid at a terminal goes on (main.c: setjmp, then yyparse again) | not looked into (acid's longjmp under mini-5i, or its Biobuf of /fd/0 after it); mini-acid's tests give each error its own script; open |
| mini-9pi for the Pi 2 by mini-ml (`COMPILER=ix`, the Pi 2's default from 9f9e8389) | `make self-quick-mix` (the build of ix on the card, under QEMU's raspi2b with its four cores), 2026-10-29 21:52, `_mk` made from nothing at 21:41 | after `rc kernels/9pi/tests/self.rc` started, the console a run of `k` to the end of the 50 minutes; no "hello from C" nor "hello from OCaml"; boot and session-c had passed (one core's work, little) | the same letters as the Pi 1's stale objects of the afternoon (R10), but no stale object here; not looked into then (four cores? the collector under load?), and the Pi 2 went back to ocaml-light. Not four cores: that kernel had one, l2.s parking the others. Not met again: on 2026-11-18 the same build passed with the kernel by mini-ml, one core, twice, and on 2026-11-19 the whole `make self` with it on four cores (a4e8b5de's port), where ocaml-light's kernel ran out of memory. The Pi 2 by ix's tools again; closed as not reproduced |

## Linux's dirreadall hid entries (2026-10-31, mini-files, fixed)

`lib_core/libc/os/linux/stat.c` made each entry a `Dir` by opening it, and
left out what it could not open: mini-ml's `Sys.readdir` (and what stands on
it) did not list a file of mode 000 or a link to nothing, and waited for ever
on a named pipe; dune's OCaml listed them all. Found by mini-files, built by
mini-ml, moving a folder holding `chmod 000 inner.txt`: the copy "succeeded"
without it, and the removal of the source stopped at `ENOTEMPTY`. Reproduced by
`apps/files/tests/changes.sh $build/apps` (the sessions on a move failing
halfway, and on a pipe and a link to nothing). Fixed: `O_PATH`, then
`O_NOFOLLOW` for the link to nothing. Not fixed: Plan 9's devices.
`Sys_plan9.is_device` is false there, so mini-files selecting `/dev/mouse`
would wait in its read of the first bytes.

## mini-9pi: a file cut short on a full disk, nothing said (2026-10-31, mini-maps)

Not fixed. The card's file system has 5.3 MB free (`CARD_FS_MB = 95`; 91,941 of
97,280 blocks used). On the card, `curl http://host/big.txt > /tmp/big` with 7 MB
ended with no message, and `/tmp/big` shorter, ending in a line cut and padding:
6,488,064 bytes that time; mini-maps's temporary file of a 7 MB extract failed
to parse at 5,447,679, which is the free space. Found by a route over a real
extract ("unexpected '?' at 5447679"). `Routing` now keeps the answer's length in
its file's header, so it is not fooled; whether `Kfs`'s write or the program
drops the error is not looked at.

## mini-9pi's Tcp: a constant where Linux's has a ref (2026-10-31, mini-maps, fixed)

`lib_networking/tcp/Tcp.mli` says `timeout : float ref`, made so for Overpass's
silence of 37 to 46 s; `tcp/plan9/Tcp.ml` still said `let timeout = 30.`, and
the build took it, with `Tcp.timeout := 90.` and `!Tcp.timeout` in `Routing`. So
on mini-9pi a silence of 30 s failed ("Http: no status line"). Reproduced by
`SILENT=30 apps/maps/tests/route_9pi.sh DIR`. Fixed: a `ref`. Not looked at: why
mini-ml's build does not refuse an implementation unlike the interface here.

## mini-9pi: a shared-pages table in one bucket, a kernel stack overrun (2026-10-31, mini-rio, fixed)

`Fault.holders`, the count of holders of each page shared by a fork, was
`Hashtbl.create 1024`. Its keys are pages' addresses, multiples of 4096, and an
integer hashes to itself: all of them were in bucket 0 until the table grew at
2,048. `Hashtbl.remove` goes down a bucket by a call per binding, 16 bytes a
frame: about 1,000 shared pages took all of a process's kernel stack (`KSTACK`,
16 KB) and went on into the next process's, and that process's return, at its
next `k_swtch`, jumped anywhere. The machine then printed `k` forever: `kfault`'s
"kernel fault: ..." stopped at its first letter (why is not looked at).

Seen only when enough was running: `rio -i` with a program, a held window and rc,
then about ten programs run in rc, then Exit, so the crash looked like Exit's.
`kernels/9pi/tests/win-script.steps` reproduced it each time, under QEMU; the same
minus one line (`ls /dev/wsys; cat /dev/wsys/2/label`) did not, which is only how
near to the limit it was. Found with gdb on QEMU's stub: a hardware breakpoint on
`kfault`, cpsr set to SVC to see that mode's stack, its words looked up in
`kernel.img.map`: a hundred frames of `remove_bucket`.

Fixed: 1021 buckets, so the pages spread. Not fixed: `Hashtbl.remove` and
`replace` are still recursive in a bucket's length, so a kernel table of many
keys of one hash would do the same; `Fault.set`'s comment says the same of
ocaml-light's `replace`, where the same overrun was met before. `s.pages` has the
same keys but its 16 buckets grow at 32.

## mini-9pi: a read waiting on a mount went down its kernel stack (2026-10-31, mini-rio, fixed)

`Devmnt.rpc`'s `wait` called itself in the handler of a `try`. In OCaml that is a
tail call; mini-ml compiles a `try` as a function of its own, so here it was not,
and each wake of a process waiting for its reply cost 48 bytes. All the processes
waiting on a connection are woken by each reply on it, and rio's connection is
all its windows': a program waiting on `/dev/mouse` or `/dev/cons` died after
about 330 replies to the others, taking the next process's stack as above.

Reproduced at once by `desktop` (mini-stats and mini-files, both talking to rio)
under QEMU; gdb as above gave `wait` and its `try` a thousand times. Fixed by no
call in the handler. Not fixed: mini-ml's tail calls in a handler; any such loop
in a program is the same, only with a larger stack to fill.

## mini-analyze's facts missed two kinds of call (2026-10-31)

Found by `mini-analyze -dead`, which flagged live functions. In `Closure_facts`,
`f @@ x` and `x |> f` (`%apply`, `%revapply`) moved nothing and called nothing, so
a function used only that way looked uncalled, to `calls.dl`'s `unreached` too. In
`Facts`, a call of `table[0]()`, folded to `table` or `*table`, went through the
array and not its element, so no function in the table was reached. Fixed, each in
`analyzers/tests/dead/`: `Lib.through_apply` and `through_rev`, `intable`.

## mini-ml's runtime: close_in writes what was left to read (2026-10-31, not fixed)

Found writing mini-ml -dotnet's runtime unit (lib_core/dotnet/Runtime.ml),
whose channels are io.c's. `caml_close_channel` calls `flush_chan`, which
writes `c->len` bytes, but on an input channel `len` is what is left to read:
a channel opened with `open_in` and closed before its end writes its unread
bytes to a descriptor opened to read. The write fails, silently, so nothing
shows; `offset` grows by them too, harmless as the channel is closed. .NET's
FileStream throws instead ("Stream does not support writing"), which is how it
was seen. Reproduction: `let ic = open_in "f" in ignore (input_char ic);
close_in ic` on a file of two bytes or more, under strace: a write(fd, ..., n-1)
returning EBADF. The runtime unit flushes only a channel written to (a field
`written`); io.c could do the same.

## make self-quick-mix stops at languages/dotnet (2026-10-31)

On clean copies of 529ce2ea and c7a5deb2: `mk: don't know how to make
'../../_mk/5-plan9/assembler/Asm.5' in .../languages/dotnet`, from kernels/9pi's
`ix` target (`mini-mk O=5 OS=plan9` in each of `IXDIRS`): that mkfile's LIBOBJS
need assembler's objects for that O and OS, and nothing there has made them.
Reproduce: `git archive HEAD | tar -x -C copy; cd copy; make self-quick-mix`. Not
fixed: found while checking another change. Not looked at: since when.
Fixed 2026-11-04: IXDIRS listed languages/dotnet (f7696b07) before
assembler, one directory after the other, and since 09a5132e (the JIT)
its mkfile takes assembler's objects; here _mk/5-plan9 had assembler's objects
from an earlier build. make self-mix on GitHub, a fresh tree, stopped
there every night from 2026-10-31. Now after assembler and linker;
kernels/9pi/tests/ixdirs.sh, in make test, checks each directory comes
after those whose objects its mkfile takes (static, a quarter second).

## lib_core's string_of_float: no point after a whole number (2026-10-31, not fixed)

Found writing mini-ml -dotnet's test of lib_core (languages/ml/dotnet/tests/
library.ml), against what OCaml prints. Pervasives.string_of_float is
`format_float "%.12g" f`, so `string_of_float 100.` is `100`, where OCaml's
(`valid_float_lexem` of the same) says `100.`: a float printed reads back as an
int. The same natively and on .NET (the ML is lib_core's). Reproduction:
`print_string (string_of_float 100.)`, ocaml prints `100.`, mini-ml's program
`100`. The test prints 1e20 instead.

## mini-ld's arm64 encoder: a small offset not of the access's size refused (2026-11-01, fixed)

Found by mini-dotnet's JIT running mini-ml -dotnet's sha benchmark
(languages/ml/dotnet/tests/speed.sh): "odd offset: 21", the JIT dead. Arm64.ml
encoded a load's or store's positive offset only in its scaled form, a multiple
of the access's size; 21 for an 8-byte access was refused, where arm64 has the
unscaled form (ldur, stur: -256 to 255, any), which 7l uses for its 9-bit
classes and Arm64.ml did for negative offsets only. Reproduction: mini-ml
-dotnet -L lib_core languages/ml/tests/bench/sha.ml, then _mk/7's mini-dotnet
-jit sha.dll. Now the unscaled form below 256; what encoded before encodes the
same.

## mini-dotnet: 10,000 frames, less than a List.map of 10,000 (2026-11-01, fixed)

Found by mini-ml -dotnet's maps benchmark: "Stack overflow." where Microsoft's
dotnet runs it (List.map recurses once per element). Frame.max_depth was
10,000; the interpreter's own OCaml stack (8 MB) holds about 45,000 frames
(dune's build, a recursion of 40,000 runs, 50,000 dies without a word), so the
limit is now 30,000, mini-ml's build tried at 29,000. Reproduction: let rec f
n = if n = 0 then 0 else 1 + f (n - 1), f 20000, by mini-ml -dotnet, run by
mini-dotnet.

## mini-ml -dotnet: = of arrays by their places (2026-11-02, fixed)

`[||] = [||]` and `[| 1; 2 |] = [| 1; 2 |]` were false: = of an array was
ceq, the references. Found by mini-analyze's .NET road, whose entry tested
`queries <> [||]` and so never printed its report. Now the assembly's
helper Stdlib.Ml::array_equal<T>, each pair of elements by
Object.Equals (mini-dotnet's library given the static Object.Equals).
An array inside a record, or of arrays, still compared as a place.
Reproduction: equality.ml's last case.

## mini-ml -dotnet: a constant constructor made anew, == false of two (2026-11-02, fixed)

`None == None`, `Empty == Empty` were false: each use of a constant
constructor was a newobj of its class, where OCaml's is one immediate
word. Found when Hashtbl.replace was made one pass, its bucket's end
compared by == (lib_core's single-pass replace never found a key absent
on .NET, so every key was "replaced": Prolog's operator table empty,
"an operator or the clause's end is expected, not :-"). Now each such
class has a static field Instance, made by its .cctor, generic classes
per instance (Il_types.constant). Reproduction: `type t = E | C of int`,
`print_string (if E == E then "same" else "different")`, by mini-ml
-dotnet; languages/ml/dotnet/tests/equality.ml has it.

## mini-dotnet: div.un and rem.un of int64 signed (2026-11-02, fixed)

Found by mini-cc -dotnet's fuzz differential (languages/c/dotnet/tests/run.sh
-fuzz 300): 9 of TinyC_fuzz.py's programs printed what Microsoft's dotnet did
not, an unsigned long long's `%` or `/`. The interpreter's Arith took `Div_un`
and `Rem_un` with `Div` and `Rem` for int64 (Int64.div), where int32's were
unsigned; now Int64.unsigned_div and unsigned_rem. The JIT's were right (UDIV).
Reproduction: `uvlong a = (long)-5, b = 7; print("%lld", (vlong)(a % b))`, 4 by
Microsoft's, -5 by mini-dotnet.

## Helpers.run under mini-rio: the program started twice (2026-11-01, the author, fixed)

The author: "running emacs from it seems to run it externally, which is good, in
a new window, but it also seems to take over the files window". In `Helpers.run`,
`if ... then (...) else a; match ...` makes the `else` the line `a` alone, so the
`match` that starts a process beside the caller also ran after the new window was
asked of rio: two emacs, one in the caller's window. It came with mini-files, whose
plan says it was "not yet run under mini-rio on mini-9pi". Reproduced under QEMU: rio
-i with files on /usr/pad, a click on readme, Enter. Fixed by `begin`. Checks on
Linux could not see it (`on_plan9` is false there).

## mini-9pi built by ix's tools: a program's first sound halted it under QEMU (2026-11-02, fixed)

QEMU's raspi has no PWM, its registers no memory: the sound driver asks first
(machine.c's io_probe), a data abort that start.s's kernel_data takes as the
answer. l.s, the same file for ix's own assembler (COMPILER=ix), had no such
entry: the probe's fault was a kernel's fault, the console saying k forever.
Found by plan_desktop.md's shakedown, startmenu -try opening Tetris and
ReBirth on a card and kernel built by ix's tools; a kernel by ocaml-light and
gcc (start.s, mini-pi's choice when ~/ocaml-light is there) did not show it.
Fixed: l.s's kernel_data as start.s's. Not done: the Pi 4's l.s, which has no
probe either (the Pi 4 has no PWM sound here).

## mini-datalog overflows the stack reading a large file of facts (2026-11-02, fixed)

`mini-datalog rules.dl facts.dl` on mini-cc's facts (343,456 lines, by
`mini-analyze -facts`): `Fatal error: exception Stack overflow`, in 0.15 s, before
any rule runs; with `ulimit -s unlimited` it reads them and runs (217 s). Every line
is a plain fact, the longest 101 characters, so it is the reading's own recursion,
in `Datalog.load` or Prolog's reader, over the clauses. mini-analyze gives the facts
as values and does not meet it. Reproduce: `mini-analyze -facts` of mini-cc's units
(`analyzers/datalog/tests/mk_units.sh`'s `program_args languages/c/mkfile`) into a
file, then `mini-datalog analyzers/datalog/points_to/instructions.dl` and that file.
Not fixed: found while measuring another thing.

Fixed: not the reader but `Datalog.questions`, which looks for a line ended by `?`
in each line of the text, by `List.map`, a stack frame a line (382,356 by then).
`List.rev_map` and `List.rev`; the file now read in a second.

## mini-oberon and mini-singularity for the Pi 1 not built: undefined label RAM_MB (2026-11-02, fixed)

`cd kernels/oberon && MKSHELL=mini-rc mini-mk O=5` (singularity the same):
`machine/pi1/l.s:96: undefined label RAM_MB`. Since e6849abd (2026-10-12, the
Pi 2's kernel by ix's tools) lib_machine's pi1/l.s is included by l1.s or l2.s,
which define IO_MB, RAM_MB, UNC_L1 and BOARD_START first; mini-9pi's build
(mkkernel's LS) assembles l1.s, but oberon's and singularity's machine/pi1/
link l.s and assemble it alone. Their Pi 4 builds (O=7) are fine. Found while
checking mini-asm -data's kernels byte for byte. Fixed: a link to l1.s in
each machine/pi1/, their mkfiles' l rule assembling it on the Pi 1 (LS, as
mkkernel's); their sessions (mini-mk O=5 check) pass under mini-qemu and
QEMU.

## mini-awk: nextfile in END, an uncaught exception (2026-11-02, fixed)

`echo x | mini-awk 'END { nextfile }'`: `Fatal error: exception
Run.Next_file`, exit 2. Run.run's END handler caught Exit_program and
the jumps Plan 9 refuses there (break, continue, next), not Next_file;
the parser refuses nextfile only in a function. Plan 9's awk (run.c's
program) checks only those three, so nextfile ends the action: now the
same (tests/corpus/nextfile_in_end, recorded from principia's awk).
Found by mini-analyze -exn (plan_dotnet_languages.md, stage 9), whose
report also said Break_loop and Continue_loop: false, the parser refuses
them outside a loop.

## mini-mkfs: a full file system, a String.blit error (2026-11-02)

`make card` with 95.7 MB of files for the card's 95 MB partition
(mini-analyze's .NET road added to it): `Fatal error: exception
Invalid_argument("String.blit / Bytes.blit_string")` in Xv6fs.balloc,
where its `look` says "file system full" when no block is free. A block
past the image's end was taken: what `t.blocks` counts and what the
image holds do not agree at the end. Not fixed: the card made larger
(256 MB) instead; found while making it.

## mini-asm: a constant divided by zero, an uncaught exception (2026-11-04, fixed)

`MOVW $(1/0), R1` (or `%0`) in a .s file: `Fatal error: exception
Division_by_zero`, exit 2, from Parser_asm.binary's Int64.div. Now
"file.s:2: division by zero", exit 1, as its other errors. Found by
mini-analyze -exn (analyzers/datalog/tests/exn_ix.txt's assembler line,
then mini-ml's, which links the same parser for its own output).

## mini-5i: a signal may be lost while one is delivered, in OCaml's build (2026-11-04)

Found by `mini-analyze -bugs`' `race` (plan_bug_analyses.md, A8), not
reproduced. machine/process/Linux.ml: the host's handler (Host.ml's
`Signal_handle (fun _ -> Linux.raise_signal n)`) appends to `pending`,
and `deliver` and `deliver64` take one out by
`pending := List.filter (( <> ) sg) !pending`. Under ix's runtime a
handler runs only at a system call, none between that read and that
write. Under OCaml 4.14 a signal is also handled at an allocation, and
`List.filter` allocates: a signal arriving there is added to the list
the write then replaces. The cure is TinyMachine's (11c5d5f0): the
handler only notes the signal, the loop moves it to `pending`. Not
fixed.

## CI red since 2026-10-30: what passed here only (2026-11-04)

docker.yml on GitHub (x86-64, the C locale, a fresh tree) against make
test here (en_US, a tree built before).

| program | input | what it does | where, why |
|---|---|---|---|
| mini-ld (arm) | test-all's ix-arm: mini-chidb for arm (`mini-mk O=5` in database/), `CREATE TABLE t (a INTEGER PRIMARY KEY, b TEXT);` under qemu-arm | `Invalid_argument("index out of bounds")` in Record.types (`ML_TRACE=1`, the addresses against mini-chidb.map): every record's header wrong, its types' last byte 0 | Record.put_varint32's `at 3 0 false`, inlined: ssa's Emit writes `SRL $0, R1, R5`, x lsr k with k the constant 0, and Arm.ml encoded the amount's bits as they are, 0: ARM reads LSR #0 (and ASR #0) as a shift by 32, ROR #0 as RRX (objdump: `lsr r5, r1, #32`). 5l does the same; 5c never shifts by 0. Fixed: an amount of 0 is encoded LSL #0, the register itself (Arm.shift_kind), in a shift and a shifted operand; mini-chidb's 7 cases against dune's pass. make test ran mini-ml's code only for arm64 (run.sh 7): now its runtime tests on arm too, under qemu-arm, 27 s, with tests/runtime/shift_zero.ml |
| caps_types.sh | `analyzers/datalog/tests/caps_types.sh` in CI's C locale | `Planted.lacks_closure` after `Planted.lacks`, expected.out the other order | the lines `sort`ed: en_US ignores the space and the underscore, C does not; recorded here under en_US. The script says LC_ALL=C, recorded again; tests/lite.sh exports LC_ALL=C and TZ=UTC, as CI's docker build, so a recording that depends on them fails here first |
| mini-files' frames | `apps/files/tests/frames.sh` on GitHub (every frame since the job's first run), here with `TMPDIR=/dev/shm/...` (tmpfs): 23 of 23 | another frame than the recorded one, here and in docker passed | the scratch tree's days given in `find . -depth`'s order, the directory's: on ext4 by a hash seeded per file system, so the runner's disk gave each file another day. Now in the names' order; and Folder's By_size kept folders by their st_size, not shown and the file system's (4096 on ext4, tmpfs's by its entries): folders now stay by name. Re-recorded; ext4 and tmpfs the same |
| mini-play's AVI frame | `apps/media/tests/film.sh`'s avi-later on GitHub's x86-64; here in an x86-64 container (qemu-user, Ubuntu's OCaml 4.14.1) the same | the frame recorded on arm64 not x86's | ocamlopt on arm64 fuses a *. b +. c (fmadd, one rounding), x86 and mini-ml do not: Jpeg's upsampling and YCbCr to RGB, Dct's idct_1d (MPEG-1's passed by luck). Each product a let, which ocamlopt (4.14 and 5.5) does not fuse: no fmadd left in Jpeg's and Dct's objects; re-recorded, the same sum on x86-64 |
| mini-ml -dotnet's test | make test in docker from a fresh tree (`git archive HEAD`, `make build-docker`): "mini-ml -dotnet built by ix, its assemblies run by dune's mini-dotnet" | `skipped: mini-cc to .NET (_mk/7/languages/c's Parser.ml not built)`, which the job's noskip counts as a failure | languages/ml/dotnet/tests/run.sh's front_end (3af9407f, 2026-11-01) and pipeline took mini-cc's and mini-datalog's generated parsers from _mk/7, there from earlier builds here; make test's ix builds into its own directory. Now MK (default _mk/7), which tests/lite.sh gives as its build. Not in docker.yml's log: on x86-64 the jobs on ix's programs are skipped (arm64's do not run there); only make build-docker on arm64 runs them |

## mini-office's Unit_store: a temporary directory taken, now and then (2026-11-04, fixed)

make test's "mini-office: unit tests", once: `Unix.Unix_error(Unix.EEXIST,
"mkdir", "/tmp/ix-store-1620184-89809344")` in Unit_store.fresh; run
again, it passed. The directory's name was the pid and `Random.bits ()`,
never seeded: 89809344 in every run. Each run leaves its directory (10
were in /tmp), so a run given a pid seen before found its name taken.
Not reproduced by hand (the pid a run gets is not known before):
`mkdir /tmp/ix-store-<pid>-89809344` for it would. Now the pid and a
number, the next one tried while the name is taken (Unit_store.made).

## mini-ld: a file that is not an object, an uncaught exception (2026-11-04, fixed)

`echo 'not an object' > junk.7; mini-ld -m 7 -o a.out junk.7`: `Fatal
error: exception Invalid_argument("Marshal.from_bytes")`, exit 2, from
Asm.load's Marshal.from_string (seen 2026-11-03 while reading -exn's
reports). Now "mini-ld: junk.7: not an object", exit 1, as its other
errors: Asm.marshalled checks the header (the magic number, by
Marshal.total_size, and the size against the file's) first, the same
under OCaml's Marshal and lib_core's. A file with the magic number and
too short a size says so too.

## tiny-c: an unclosed parameter list, a segmentation fault (2026-11-06, fixed)

`printf 'int f( {\n' > bad.c; tiny-c bad.c` (or `int f(`, the file's
end): a segmentation fault, exit 139, where `int f() {` says
"bad.c: line 1: expected an expression", exit 1 (seen comparing
tiny-c's messages before and after its main returned an Exit.t: the
same crash in both). TinyCParser's `params`, in `declarator`, calls
itself until it reads `)` or `...`: on `{` or at the end, base_type and
declarator take no token, and the recursion never ends. Fixed the
same day: after a parameter, a , or the ) must come, else "expected )"
(`int f(int a b)`, which the optional comma took, is refused too);
TinyC_test.sh's errors have both cases, `int f( {` and a file ending
in `int g(int a`. The analysis that would find it, and its like in
ix's other readers: plan_bug_analyses.md's A13 (proposed).

## mini-analyze -dead: a global read at its own toplevel said dead (2026-11-25, fixed)

`printf 'let a = 1 + 2\nlet () = if a = 0 then exit 1\n' > G.ml;
mini-analyze -dead -L lib_core G.ml`: "G.ml: dead global: G.a, nothing
live names it" (seen on analyzers/tests/callers' CallersA.a and
CallersB.b, run as programs). dead.dl's used_global counts a global's
mention in a reached function but the one of its definition, its
unit's init, so as not to take the definition for a use; a read in
that same init is told apart only by another fact (copy, an argument),
and the argument of a primitive that moves no value (=, lsl, *) gives
none. Fixed the same day: Closure_facts says each global read, by the
function reading it (read_global), and dead.dl counts it when that
function is reached; a global read only by dead code is still dead.
analyzers/tests/dead/toplevel has both. Gone from dead_all_ix.txt:
Mmu32.tlb_bits, Mmu64.tlb_bits (1 lsl tlb_bits), Tone.pairs (4 *
pairs), all read at their toplevel.

## oberon's and squeak's kernels, and mini-singml, no longer linked by mini-mk (2026-11-25, fixed)

`cd kernels/oberon && mini-mk`: "mini-ld: machine/pi4/machine.c:1875:
undefined: kernel_stamp" (squeak's the same); `cd
kernels/singularity/singml && mini-mk`: "undefined:
Annotations.tailcalls" (in languages/ml/Parser.ml). Seen when
analyzers/datalog/tests/ix_check.sh read ix's build by its manifests
(mini-ld -map) instead of the mkfiles: the mkfile route read these
programs' sources without building them, so nothing saw that they no
longer linked. The kernel's stamp came into the kernels' shared
machine.c with 1aade157, made by mini-9pi's mkkernel and kernel.mk
alone; mini-ml's Parser came to name Annotations, which singml's mkfile
did not link (mini-emacs's mkfiles had the same break, ad93e2ae). Fixed
the same day: oberon's and squeak's mkfiles make the stamp as mkkernel
does; singml's links languages/ml's Annotations. Checked: the three
built by ix; mini-singml's tests/check.sh. Not run: the two kernels'
sessions under mini-qemu. Singularity's kernel (kernels/singularity's mkfile) had the
same missing stamp, found when its application manifest was renamed
Main.app (2026-11-25): fixed the same way, its kernel and 13 programs'
images built by ix.

## mini-9pi: make self loses directories for want of a page (2026-11-27)

make self-mix, then tests/self.sh again on the same card, at fcea9212,
on the Linux box (an Ampere Altra, quiet), four whole builds: two
passed, two lost three and four directories (languages/smalltalk,
apps/music/rebirth, games, apps/media/play):

    ld 7752: suicide: sys: trap: fault: virtual memory allocation failed va=0x803b000 pc=0x154cc
    rc 7862: suicide: sys: trap: fault: virtual memory allocation failed va=0x1c97b000 pc=0x8ae08

/dev/waits said page 469,121 ms in one and 469,446 in the other, 0 in
the first pass. Fault.page waits for a page while anyone gives pages
back and refuses it after a minute with none given back; a link is
157 MB of pages zeroed (plan_9pi_self_speed.md, 2026-11-27), and
several at once fill the 846 MB the processes have. Thought, not
checked: on a host 3.5 times slower a minute of the guest's clock is
less of the build, so the processes that would give pages back do not
within it. Not fixed; not reproduced on the Mac. A fix could be a wait
that counts the others' progress rather than the clock, or fewer
links at once on the card.

## mini-singularity: p_init.img not the same from nothing and again (2026-11-28, fixed)

Found comparing the kernels' images before and after their runtime's
rt.c (plan_simpler_builds.md, step 4): a build of kernels/singularity
from nothing made a p_init.img of 676,080 bytes, a build again (its
mkfile touched) one of 676,056, and the kernel, which has the programs
inside, 137,794 bytes different; the 12 other programs the same. Each
program's Given (mini-singml -given) is compiled by mini-ml -O3, which
reads Sip's summary, Sip.inline, when it is there; the rule asked
lib/Sip.mli alone, not Sip's object, so from nothing g_init's, the
first, was compiled before it and called Sip.given where the others
inline it. Reproduce: rm -rf _mk/7/kernels/singularity; mini-mk;
cp p_init.img a; touch mkfile; mini-mk; cmp a p_init.img. Fixed: the
rule after $D/Sip.$O; from nothing, all 13 images the bytes of a build
again.

## TinyLibCore's Int64.of_string_opt: "_1" a number (2026-12-02, fixed)

Found reading the parser before tiny-as's numbers move to it (the
author: "fix the Int64 bug first in its own commit"). OCaml reads an
underscore in a number only after a digit: `Int64.of_string_opt "_1"`,
`"_"`, `"-_1"` and `"0x_1"` are None. TinyLibCore's skipped an
underscore anywhere, so on tiny-machine `"_"` was 0 and `"_1"` 1, where
the same program built by OCaml said None: an assembler reading its
operands so would take a label `_1` for the number 1 on the machine
only. Reproduce: in tests/TinyLibCore_tests/std.ml, Int64.of_string_opt
of "_1", run by TinyLibCore_test.sh (tiny-ml) and by ocaml. Fixed: a
digit first, after the sign and the base; std.ml has the six cases.

Not fixed, seen then: TinyLibCore's int_of_string reads no underscore
at all (`"1_0"` is None, OCaml's 10).

## tiny-ml: a {|...|} in a comment not skipped (2026-12-02, fixed by less)

Found writing TinyAssembler.unescape's examples, `{|say \"hi\"|}` in
its comment: dune built it, tiny-ml said "TinyAssembler.ml:
unterminated comment" (make test's "t-IX built by its own tools").
OCaml's lexer skips a string in a comment, "..." and {|...|} alike, so
that a comment's end or a quote in it ends nothing; tiny-ml's skipped
"..." only, and the quote inside the {|...|} started a string that ran
to the file's end. Reproduce: a comment (* {|a " b|} *) before any
code, compiled by tiny-ml. Fixed by reading less (the author: "I
think it's worth rewriting the few places using *) instead a
string"): TinyML/Lexer's comment ends at its first closing pair,
nesting counted, whatever is in it, strings no longer skipped (18
lines fewer; TinyML.mli's "Left out" says so). Two comments had the
pair inside a string: languages/ml/tests/tiny/strings.ml's (the case
of the rule dropped) and TinyLibRegex_tests/Cases.ml's, rewritten; a
scan of the 301 files tiny-ml reads, by both rules, finds no other.

## mini-ml built by ix: every -dotnet compile jumps into data, after an edit of Pp.ml (2026-12-03, fixed: mini-ld)

Found adding `[@@deriving show { with_path = false }]` to mlpp (the
author: "yes let's extend mini-ml"). make test's "mini-ml -dotnet built
by ix" failed on all its programs: the mini-ml that mini-ml compiles
(B=..., from nothing) died by SIGSEGV, SEGV_ACCERR at 0xafb040, in its
RW segment (0x743000 up): a jump into data, a value called as code.
Even `let () = print_endline "hi"` with -dotnet, at -O0 too; native
compiles and -pp (derive.ml included) worked; dune's mini-ml worked.
Bisected: HEAD's Pp.ml with the new Derive.ml passes; this Pp.ml
crashes, though -dotnet never runs the code it changes:

    let deriving (a : Ast.attribute) =
      if a.aname <> "deriving" then []
      else
        let with_path, names =
          match a.aargs with
          | "show" :: opts when String.concat "" opts = "{with_path=false}" -> false, [ "show" ]
          | names -> true, names
        in
        List.map (fun name -> ... (if with_path then ... else "") ...) names

The same logic as `let with_path = String.concat "" a.aargs <>
"show{with_path=false}"` and `let names = if with_path then a.aargs
else [ "show" ]` (what was committed) passes. So a miscompile of the
first shape (a guarded list pattern returning a tuple, bound by a
tuple pattern, the bound names captured by the closure List.map
takes), or a layout that moves another bug into view. Reproduce: put
the first shape in languages/ml/pp/Pp.ml's deriving, mini-mk in
languages/ml (_mk/7/languages/ml/mini-ml), then
`_mk/7/languages/ml/mini-ml -L lib_core -dotnet -o h.dll h.ml`.

The cause, found the same day, is mini-ld's, not the compiler's: Pp.ml
only moved the code. gdb (on bash, which execs mini-ml: gdb on the ELF
itself refuses it) stopped at the fault: x17 = 0xafb040 came from a
jump table, `adr x1` at 0x6fa6ac and entry 25, and 0x6fa6ac + 25 * 4 is
a literal pool word (0x400994, ml_curry3_0, an address taken for a
data address). The table, in Writer.max_stack()'s match on an Il.op,
had one entry, then the pool's B over itself, then the pool: the
layout flushed the pool between two BCASEs, as 7l's checkpool does
(goken.md, 4b), when the pool's reach of 1 MB ran out there. Arm's
layout already never flushed inside a table and counted the table
before a CASE (Go's 5l's casesz); Arm64's now does the same. Relinked
by the fixed mini-ld, the crashing variant passes the -dotnet tests,
and HEAD's mini-ml links to the same bytes. linker/tests/pool_case.sh
places the pool's deadline in a 64-entry table: HEAD's mini-ld put a B
among its entries, the fixed one flushes before the CASE.

## mini-analyze: a module that opens itself, a stack overflow (2026-12-03)

Found moving lib_core's String_ into Common (0e72c6b4): a text search
for `String_.` matched a comment of TinyLibCore's Common.mli, and an
`open Common` was added at its top. make test's four t-IX analyses
then failed, "not all read", on the programs that link TinyLibCore's
Common (rc, troff, utils, vcs, www): mini-analyze died of a stack
overflow, its trace cut at Ml_front.program's read, with no file or
module named. OCaml refuses the file at once (Unbound module Common:
a unit is not in scope in its own interface); the analyzer recurses
without end (ulimit -s of 1 GB, the same), resolving the unit's open
by loading the unit again. Found only by bisection: HEAD's analyzer
on the same files, the changed files copied in one group at a time.
Reproduce, from ix's root, in a new directory d:

    mkdir d
    printf 'open Common\nval x : int\n' > d/Common.mli
    printf 'let x = 1\n' > d/Common.ml
    printf 'open Common\nlet () = print_int x\n' > d/Main.ml
    _build/default/analyzers/Main.exe -caps d/Common.ml d/Main.ml

Not fixed: the stray open was removed. The fix would be the analyzer
refusing, as OCaml does, a unit named in its own interface or
implementation, or a load already under way (a cycle), with the file
and the module in the message.

## mini-ld: a store to a function's address goes into the data (2026-12-06)

Found writing machine/tests/plan9/text.c, a check that a store into
the text is a trap on mini-9pi: `*(ulong*)seven = x`, seven a
function, stored at 0x70f0 where seven is at 0x10f0, so the store
faulted on a page that was not the text, and the old kernel passed
the check too. mini-cc folds the cast address into the store,
`MOVW R3,seven+0(SB)`, and mini-ld encodes it relative to R12, the
data's static base, as for a data symbol: STR R3,[R12,#0x24].
Reproduce, from ix's root:

    printf 'int seven(int x) { return x + 7; }\nint g;\nvoid main(void) { *(int*)seven = 9; g = 1; }\n' > t.c
    _build/default/languages/c/Main.exe -m 5 -o t.5 t.c
    _build/default/linker/Main.exe -m 5 -H2 -map -E main -o t t.5
    od -A x -t x4 -j 0x30 -N 16 t

seven is 0x1020 (t.map); the store is e58c3024, R12 + 0x24, R12 being
0x3000 (g at 0x2004 is e50c4ffc, R12 - 0xffc): 0x3024. Not fixed,
not yet compared with Plan 9's 5l (a text symbol's address in a load
or store would need the literal pool, as `MOVW $seven(SB)` gets).
text.c takes the address through a function's argument instead.

## tiny-cc: a local's first byte read as all of it, and no \x (2026-12-06, fixed)

Found building CompCert's benchmarks with tiny-cc
(languages/c/tests/speed.sh): sha1.c said "Cannot determine
endianness", aes.c failed its six tests, on tiny-cpu as translated.

- sha1.c tests the byte order by `int u = 0x12345678; switch (*(unsigned
  char *) &u)`. The parser makes the cast read a Deref (Addr u) of a
  uchar, which Lower.variables took for a plain read of u, so u stayed
  in a register, and the read of its first byte gave all 32 bits.
  Fixed: a variable read under two types (Lower.same) is in memory.
- aes.c writes its keys `"\x00\x01..."`: tiny-cc's escapes were n, t,
  r and octal, and `\x41` was the three characters x41. Fixed: Lexer's
  escape reads \x and its hexadecimal digits.

Reproduce: tiny/tests/TinyC_tests/escapes.c prints `1 10 255 126`
(the old tiny-cc: `120 48 49 120`); TinyC_test.sh's "a local's first
byte" prints `78` (the old: `12345678`).

## mini-cc -O: a local array's elements past the first in registers (2026-12-06, fixed)

Found adding CompCert's fftw.c to languages/c/tests/speed.sh: mini-cc
-O3 printed zeros. fftw's main initializes `INT s[8] = { 0,1,...,7 }`
and passes s to the transform. The initializer stores each element by
its place (StoreAt s-12(SP), s-8(SP)...), and only s-12, the array's
start, is ever a Lea (its use). Opti.variables (the regs pass) and
Ssa_build.variables each ruled out the one place a Lea names, so the
elements past the first were variables in registers, and a read
through the pointer saw memory never written. Fixed: a Lea rules out
every offset of its name. Reproduce, from ix's root (W: a libc.sh
workdir, `MINICC=1 linker/tests/libc.sh 7 W`):

    printf '#include <u.h>\n#include <libc.h>\nvoid show(long *p) { print("%%ld %%ld %%ld\\n", p[0], p[1], p[2]); }\nvoid main(void) { long s[3] = { 5, 6, 7 }; show(s); exits(nil); }\n' > z.c
    G=$HOME/goken/include
    _build/default/languages/c/Main.exe -m 7 -O3 -I$G -I$G/ALL -I$G/arch/arm64 -o z.7 z.c
    _build/default/linker/Main.exe -m 7 -H7 -o z z.7 W/t/libc.a && ./z

prints `5 6 7` (before: `5 0 0`; -simple -Oplaces -Oregs alone too).
No test in make test: mini-cc -O's runs are simple.sh's (goken's), on
TinyC_tests, whose tiny-cc has no local array initializer.

Seen then, fixed after: mini-cc -dotnet got local array initializers
wrong too. `int a[4] = { 1, 2, 3, 4 }` passed to a function read as
0s: each element's store, a name at a's offset plus 4k, was a
variable of its own (dotnet/Lower_cil.variables, now an Elem of the
array). `int b[3] = { 5 }` stopped on an IndexOutOfRangeException
under mini-dotnet: Declare.contig clears a partial array by a pointer
kept in its first word (5c's dcl.c), which a managed array cannot
hold; -dotnet's arrays start zeroed (newarr), so Declare.zeroed_autos
now skips the loop there. Test: languages/c/dotnet/tests/c/autoarray.c
(make test's mini-cc -dotnet jobs).

## tiny-kernel: a write at a far offset stops the machine, or is taken past the file's last block (2026-12-06)

Found by mini-analyze -bugs's kernel rules (K1,
docs/plans/done/plan_kernel_analyses.md): KFS.fs_write_in compares
`off + len`, both the user's. Read by hand, then run. Not fixed.

- `sys_seek` takes any offset >= 0, and nothing bounds a file's size.
  An offset near 2^30 makes `off + d` negative in the 31-bit ints, so
  the block `(off + d) / fs_bsize` is negative, and `fs_slot`'s
  `4 + i` a word before the inode's buffer: `fs_set` writes a block
  number into the kernel's memory. The machine then reads disk block
  16843009 and stops ("out of the image or the memory"): any program
  stops the whole system.
- `fs_slot` has no case past the double indirect block (266 + 65,536
  blocks of 1 KB): at 68 MB the index under it is past 255, a pointer
  read and written beyond its block. The write returns 32, and `ls`
  says a file of 68 MB on a disk of 64 MB.

Reproduce: docs/plans/bugs/tiny_kernel_far.sh (seek 0x3ffffff0, write
32 bytes: "seek: 1073741808", then the machine's stop) and
`tiny_kernel_far.sh 0x4100000` ("write: 32", /far of 68157472 bytes).
A fix would refuse, in sys_seek or fs_write_in, an offset past the
largest file fs_slot can hold, and in KFS a block past it.

## mini-9pi: the clock's interrupt may sleep, answering an ARP request over USB (2026-12-06)

Found by mini-analyze -bugs's kernel rules (K4,
docs/plans/done/plan_kernel_analyses.md): a sleep the interrupt reaches.
Read by hand; not run, not fixed.

- `Main.devices`, the clock's interrupt, calls `Devether.input`, which
  gives each frame Etherusb polled to the receivers. Ip's `arpinput`
  answers a request at once: `Devether.transmit`, `Etherusb.send`,
  `Usbdwc.epwrite` on the bulk endpoint, `eptrans`, `chanio`; a NAK
  (the adapter's buffer full) is `Proc.tsleep 1`. The process the
  interrupt came in on is put to sleep for it, and the rest of
  `devices` (the mouse, the sound, the alarms) waits a tick. TCP's
  retransmissions, `Tcp.tick` from the same function, send the same
  way.
- Only with a USB Ethernet adapter, the Pi 1's and Pi 2's own
  (smsc95xx); QEMU's raspi boards have none. In Plan 9 the interrupt
  only queues the frame (devether.c's `etheriq`); the IP stack's kernel
  process reads it and answers, its frame queued again (`etheroq`).

Reproduce: not done; `mini-analyze -bugs
_mk/5/kernels/9pi-pi1-ocaml-ix/kernel.img.manifest` says
`Usbdwc.ml:156: asleep`. A fix would queue the frame in the interrupt
and let a kernel process (as Kusb's "usb") send it.

## mini-9pi: the card's lock held while a mounted program's channel is closed (2026-12-06)

Found by mini-analyze -bugs's kernel rules (K5,
docs/plans/done/plan_kernel_analyses.md): a device's function called with a
qlock held. Read by hand; not run, not fixed.

- Kfs's calls run under `Emmc.storage` (Devsd.serialized). A read that
  misses Kfs's cache asks for a page (`Mmu.kalloc`). When no page is
  left, `Mmu.on_empty` runs Fault's `unkeep_all`. That lets go of the
  kept program texts, and `Fault.release` closes each one's image
  channel (`Kchan.close`). For a program run from a 9P mount, the close
  is Devmnt's `clunk`: an RPC whose reply it waits for (`Proc.sleep`,
  or a read of the connection's pipe), the card's lock held.
- Meanwhile every process that reads or writes the card waits. If the
  file server needs the card itself (its files on Kfs, read through
  the kernel), it waits for the lock its client holds: a deadlock.
- Only with the memory full and a program from a mounted server's file
  kept. Plan 9's `putimage` (segment.c) does not close the channel:
  it keeps it in `imagealloc.freechan`, "defer freeing channel till
  we're out of spin lock's", closed later.

Reproduce: not done; `mini-analyze -bugs
_mk/5/kernels/9pi-pi1-ocaml-ix/kernel.img.manifest` says
`Kchan.ml:187: locked: in Kchan.close, a device of the table's called,
Emmc.storage held`. A fix would leave the channels to close for later,
out of the lock (a list Fault empties at the next system call).

## mini-9pi: a channel left when open, exec or pipe fail half way (2026-12-06)

Found by mini-analyze -bugs's pairs.dl given mini-9pi's pairs (K6,
docs/plans/done/plan_kernel_analyses.md): a channel taken, given back on
one path, not when a call after it raises. Read by hand; not run, not
fixed.

- `Sysfile.sysopen`: the channel `namec` walked to is closed only when
  `fdalloc` fails. When `Kchan.permitted` refuses (70eac651's check)
  or the device's open raises, it is never clunked: on a 9P mount, the
  fid the walk made stays at the server, one per refused open.
- `Exec.resolve`: the same for a failed open, and the opened channel
  is not closed when the header is not a program's (`ebadexec`) or its
  read raises: one open file left per failed exec.
- `Sysfile.syspipe`: when the second end's open raises, the first end,
  opened, is not closed: its pipe is never freed (Devpipe frees a pipe
  at both ends' last close). Rare: a new pipe's open does not fail.
- Plan 9 has each of these under a `waserror()` that `cclose`s
  (namec's for an open, sysexec's, syspipe's).

Reproduce: not done; `mini-analyze -bugs
_mk/5/kernels/9pi-pi1-ocaml-ix/kernel.img.manifest` says `leak:` at
Sysfile.ml:14, 121, 124, 125 and Exec.ml:43. A fix would put the calls
after namec under a handler that clunks (or closes, once opened) and
raises again, as sysstat does.

## mini-9pi: a process ended while a device's close fails stops the machine (2026-12-07)

Found by mini-analyze -exn's kernel rules (K7,
docs/plans/done/plan_kernel_analyses.md): the kernel's error, out of a
function run under `Main.guard`, whose handler panics. Read by hand; not
run, not fixed.

- A process is ended by a note (`Syscall.notify`, after every system
  call, interrupt and fault; `Syscall.trap`, a fault it cannot take):
  `Sysproc.exits`, which closes its files (`Kchan.fgrp_close`). A
  channel's last close is its device's (`Kchan.close`: `(Dev.find
  c.dev).Dev.close c`), with no handler. Devip's close of a TCP
  conversation sends its FIN: `Ip.send`, `Devether.transmit`,
  `Etherusb.send`, `Usbdwc.epwrite`, which raises `eio` when the USB
  channel fails, and `eintr` when the process, sleeping on a NAK, has
  a note. Out of `notify`, out of the trap, to guard: a panic.
- The clock's interrupt the same: `Main.devices` gives the frames in to
  ARP and IP, whose answers are sent the same way, and `Tcp.tick`'s
  retransmissions too; a failed USB transfer there panics.
- Only with a USB Ethernet adapter (the Pi 1's and Pi 2's smsc95xx). In
  Plan 9, `cclose` (chan.c's closeproc, drawterm's cclose) runs the
  device's close under `if(!waserror())`: its error is dropped, the
  channel freed anyway.

Reproduce: not done; `mini-analyze -exn
_mk/7/kernels/9pi/kernel8.img.manifest` says `escape:` at Syscall.ml:225,
226 and Main.ml:98, 100, 129, 146, 147, 149 (Main.ml:124 and 125 are not:
`Mmu.lookup`'s walk does not allocate, which the analysis does not
follow). A fix would catch the device's error in `Kchan.close`, as
Plan 9, and the interrupt's sends' in `Devether.transmit`.

## mini-9pi: rfork(RFNOMNT) is not honored (2026-12-07, fixed)

Found by OCaml's warnings over the kernel (plan_kernel_caps.md's C1:
`unused value rfnomnt`); mini-analyze -dead had said it too
(dead_ix.txt: "dead global: Sysproc.rfnomnt"), unread.

Fixed the same day: Types.pgrp's `noattach`, set by rfork's RFNOMNT,
kept by RFNAMEG's copy and RFCNAMEG's clean one, tested by Kchan's walk
(chan.c's list) and Sysfile.sysmount(); mini-rc's rfork builtin now
calls rfork (nNeEsfFm, as Plan 9's rc). machine/tests/plan9/nomnt.c,
run by kernels/9pi/tests/seg.sh in make test, checks it.

- `Sysproc.ml` declares `rfnomnt = 16384` beside the other rfork flags
  and never tests it, and mini-9pi has no `noattach`. In Plan 9 the
  flag sets the process group's `noattach` (sysproc.c), and `namec`
  then refuses a `#` path but `#|`, `#d`, `#e`, `#c`, `#p` (chan.c's
  "noattach is sandboxing"): a parent forbids its child to reach a
  device it has not mounted for it.
- So a program that sandboxes a child this way (an untrusted
  conversion, a guest's shell) gets no error and no sandbox: the child
  may still attach any device.

Reproduce: machine/tests/plan9/nomnt.c (rfork(RFNOMNT), then `#S`
opened all the same).

## mini-9pi: the Pi 4's kernel no longer builds with ocaml-light (2026-12-07, by-passed)

Found building that kernel (`make -C kernels/9pi BOARD=pi4`, whose
compiler is still ocaml-light) to check C1's changes. Not fixed.

- `Dev.ml:129` (7fbb885d, 2026-12-06): `match ... with d -> ... |
  exception Error _ -> None`, which ocaml-light does not parse
  ("Syntax error").
- `Xv6fs.ml:61` (b722e43a, 2026-11-23): `Hashtbl.reset`, which
  ocaml-light's library has not ("Unbound value").
- mini-ml (the Pi 1's and Pi 2's kernels) and OCaml accept both, and no
  check builds the Pi 4's ocaml-light kernel, so neither was seen.
  With the two lines rewritten in the build's copy (a `try`, and
  `Hashtbl.clear`), every other unit compiled.

Reproduce: `make -C kernels/9pi BOARD=pi4 COMPILER=light`.

By-passed the same day: the Pi 4 is built by mini-ml as the Pi 1 and
the Pi 2 (kernels/9pi/Makefile's COMPILER ?= ix; the author: "Pi 4
should also be compiled by mini-ml"), which takes both lines; its
check-ix passes under mini-qemu and QEMU. COMPILER=light stays broken,
not fixed: the code is not shrunk to ocaml-light's subset.

## mini-analyze -comments: a unit of several names taken by readdir's order (2026-12-07, fixed)

CI failed since b8cae5c8 (2026-12-05), here it passed:
`languages/ml/Exhaustive.mli:6: comment: Types.check_cases() is not in
tiny/TinyC/Types.mli`. The comment means tiny-ml's Types (TinyML), one
of three units named Types, none beside Exhaustive.mli.

- Comment_facts' lookup kept one file per name: the first of the
  search path's directories, in the build's order, else the first the
  tree's walk met, in readdir's order, which is not the same on CI's
  machine (ext4 on x86-64) as here.
- Fixed: beside the comment's file first, as before; else every
  candidate, sorted, and comments.dl's wrong_ref and not_function only
  when none of them has the name. analyzers/tests/comments/twins/c
  checks it: Dup.f() and Dup.g() each one Dup's, from a directory of
  neither.

## mini-ml's runtime: a channel's write error lost, no Sys_error (2026-12-07, open)

Found by mini-analyze -dead's never_raised (an exception caught that
nothing live raises): on m-ix, `editors/ed/Command.ml:154: never
raised: Sys_error, caught in Command.write`, and the same in dc's and
bc's CLI and in profilers/misc/Stats.ml.

- languages/ml/runtime/io.c's flush_chan calls write() and drops its
  result; caml_flush, caml_output and caml_close_channel cannot fail,
  so Stdlib's flush, output_string and close_out (no [@@raise
  Sys_error], rightly for this runtime) never raise. OCaml's raise
  Sys_error.
- So ed's `w` on a full disk, or a pipe closed by the reader, says it
  wrote: its `with Sys_error _ -> error ()` cannot run, nor dc's, bc's,
  Stats's.

Reproduce (expected, not run): mini-ed built by mini-ml on the host,
`w /dev/full`: no `?`, where OCaml's build says `?`. The reading of
io.c is what was checked.

Not fixed (the analyses' work does not fix what they find): the fix is
flush_chan raising Sys_error on a short write, then [@@raise Sys_error]
on flush, the outputs and close_out, so -exn sees it.

## mini-analyze -bugs: mini-9pi's user values lost after its caps (2026-12-08, fixed)

C2 of plan_kernel_caps.md (6b154225) gave Systab.call a first
parameter, the caps: `call caps p c a words`. kernels/9pi/kernel.dl
named the system call's words, where K2's user values start, as
Systab.call's third stage (`user_array('Systab.call\'\'')`), which was
`a` and became `c`. Nothing said so: -bugs runs in test-long, and its
user checks simply found no user value. Two reports of
analyzers/datalog/tests/bugs_ix.txt went silent, Fault's validaddr's
"overflow: in go, addr + len compared, both the user's".

Found while adding C5's rules: mini-9pi's -bugs reports, line numbers
aside, against bugs_ix.txt's. Reproduce: 6b154225's kernel.dl and the
kernel built (mini-mk O=5 B=dir in kernels/9pi), mini-analyze -bugs on
its manifest: no overflow line.

Fixed: user_array names the fourth stage. A name of a curried stage
in a table moves with each parameter added before it; a check that a
table's names exist (each user_array a function of the facts) would
have said it.

## t-IX: make self out of memory linking ml.texe (2026-12-21, fixed)

make self failed in CI from 2026-12-15 (68b8bcc8) on, every day since
(issue #4): inside tiny-kernel, tiny-lk linking ml.texe (tiny-ml, the
largest program) stopped at "Fatal error: out of memory", and with it
the rest of /src's build ("self: not \"comment: compiled 1 linked 0\"").
make self-quick does not link ml.texe, and passed.

The cause: 6506b306 (2026-12-13, tiny-ml's runtime: big strings out of
the copied heap) gives a heap of 4 MB or more a third of it for its big
strings, after the halves, so each half went from a half of the heap
to a third. lk.texe, linked with -a 64, had halves of 32 MB and then
21; ml.texe's link needs more than 21. The last runs that passed were
at e83fbd25 (2026-12-10). Not bisected: the halves given back their
32 MB alone make it pass.

Reproduce: make -C tiny/tests/TinyKernel_tests self at 6506b306 or
later (9.6 minutes with tiny-machine-jit on the Linux arm64 machine,
MACHINE="_mk/5/tiny/tiny-machine-jit -jit" SELF_CORES= SELF_J=1).

Fixed: lk.texe linked with -a 96, halves of 32 MB again (the Buildfile
says why); make self passes ("self ok, its image the host's"). A
partition of 96 MB in tiny-kernel's 223 MB makes an exec wait for room
under -j 4 at worst (KMemory's No_room), not fail. Alternative, not
taken: the area of big strings taken from the halves only as it fills.

## tiny-machine's JIT: a block's counted code made from other words (2026-12-21, fixed)

make self run by tiny-machine-jit -jit failed, in the same place each
time: in t-IX, the third build of /src read its Buildfile as garbage
("tiny-build: Buildfile:15: not a rule nor a variable"), though the
file on the disk was the host's, byte for byte. The same session by
tiny-machine passed (60 minutes on one core); by tiny-machine-jit, it
failed in 9, with the JIT of before 2026-12-21's registers too. It
needed the whole session's history: a shorter session on the failed
run's disks passed.

The cause: a block's code is shared by every place with its words
(TinyMachineJitArm's by_words), and its prologue compares the memory's
words with the copy it was translated from. short, which makes the
counted code of a block met with a budget shorter than it, decoded the
instructions at the block's place in memory, not its copy. When a
program of the same block length had replaced the words there, the
counted code was the new words' code behind the old words' check: a
place later holding the old words, with a short budget, ran the other
program's instructions. Not confirmed by a count of such blocks: the
fix alone makes the failing session pass.

Reproduce: the Buildfile of 0b88d281 with two lines of comment more
(26,498 bytes), make -C tiny self-jit; the run before those two lines
passed, as the failure depends on where programs and their blocks
land.

Fixed: short decodes the block's copy (copied); make self-jit passes,
jit_test.sh's grep and toolchain consoles are the interpreter's.

## mini-usbd: no keyboard nor mouse since opens check permissions (2026-12-21, fixed)

A kernel with mini-usbd (make ix-usb's image) built from 2026-12-06
(7fbb885d, "an open checked against the file's permissions") on has no
USB keyboard or mouse: at boot both of usbd's processes die with
"Unix_error('#Ι/kbin' permission denied" and "('#m/mousein' permission
denied". usbd opened them read and write (FS.open_rw_fd), and they are
0200. No check saw it for two weeks: the rio sessions of
kernels/9pi's make check-rio and the like ran with images built
before, and make test has none. Found by make check-card-tiny-window,
the first check to build kernel-pi1-ixu.img again.

Fixed: usbd opens them written only (FS.open_device_fd), as Plan 9's
usb/kb does. The kernel's own USB (Kusb, make check-windows-kernel)
writes to the queues directly and was not affected.

## mini-ml: the card's compiler chooses other registers than Linux's (2026-12-21, fixed)

make self-mix has failed in CI since 2026-12-19 (self.yml's mix job:
"FAIL self: 27 files not Linux's"): mini-ml, mini-asm, emacs,
mini-dotnet, mini-man and troff's objects, compiled by the card's
mini-ml (arm, 31-bit ints), were not those Linux's mini-ml (64 bits)
made. Alloc's density, a value's weight times 1024 over the points it
is live at, passes 2^30 for a value used a few times in a deep loop
(2^18 a use at depth 6): it wrapped around on arm and not on Linux,
and the registers went to other values. The product was there since
2026-10-29 (75b2ba30); 91585914 (2026-12-18, a value live across a
call may keep a register) gave such heavy values a register to win,
and the first files differed. The arm64 machine's make self-mix
passed, its card's compiler being 64 bits too.

Reproduce: mini-mk O=5 languages/ml.dir, then a file's compile line
from it run by the host's mini-ml and by qemu-arm
_mk/5/languages/ml/mini-ml: Il_exprs.5 differ; with -by-uses or
-no-split they do not.

Fixed: a weight of 2^19 or more is divided first, its density at
most 2^29, the same on every machine (Il_exprs, Lexer_asm and
Latex_table are then the same by both). make self-mix in CI is the
whole check.

## mini-cc -O3: a pointer moved by *p++ forgotten across a call (2026-12-22, fixed)

The author's Pi 2, on the NESTED card, after cameltry or at t-IX's
prompt: the screen filled with k on red, the kernel's last words, and
nothing else to read. Under QEMU, a kernel's fault had always shown
the same: an endless k, "kfault's first letter" (memory note).

The k was not a fault coming back. puts_'s loop, while (*s) {
lastwords_putc(*s); uart_putc(Val_long(*s++)); }, was compiled by
Ssa_gen's post-index access: the load of *s and s + 1 became one
MOVB.P 1(R1),R2, and the ADD was skipped. With the ADD went its put:
s, live across the calls, was not stored to its slot again, and the
next turn read the old s from the slot. lastwords had the same loop.
Four lines reproduce it (a loop calling a then b(V(*s++))).

Fixed: Ssa_gen's post stores the moved register as the ADD did (put w
ra), for the fused loads and stores. Every C file of the kernels'
lib_machine, the runtime and libc compiled again: those two functions
were the only ones changed. kfault also guards against a fault while
it speaks (said once more on the screen alone, then it stops), and
l.s's fault entry sets R12 before calling it.

The Pi 2's crash itself is still to be read on the board.

## make self-mix: tiny/.depend's lines in the locale's order (2026-12-23, fixed 2027-01-01)

make self-mix on the author's Linux machine (LANG=en_US.UTF-8), HEAD
55882cca: every file the same as Linux's but one, _mk/5-plan9/
tiny/.depend. Its 186 lines are the same in both, in another order.
tiny/mkfile's DEPUNITS is an ls of several directories, and ls sorts
its arguments by the locale: in en_US, TinyMachine/host/... comes
before TinyMachine/TinyMachineCPU.ml (case ignored); on the card, and
under LANG=C or C.UTF-8 (CI's), byte order puts T before h. The
lowercase folders came on 2026-12-20 (d008ed8f, each host's front end
in a folder of its own); before, every directory began with a capital.

Fixed on 2027-01-01, after the same difference on the author's Mac:
tiny/mkfile's ls runs with LC_ALL=C; the order then is the card's.

## mini-9pi: an exec with 1,024 arguments, a kernel fault (2026-12-24, fixed)

Measuring the walk's cost (plan_9pi_self_speed.md), an ls -l of 1,024
relative names on the card, an rc list doubled eight times: "kernel
fault: in the kernel, prefetch abort, lr 00000006, far 000b0000", the
four cores then busy for good. With 64 names it ran.

Exec's /proc/n/args line (Exec.exec) made each argument a string with
List.map, then cut the first 128 bytes. lib_core's List.map is not
tail recursive: a frame for each argument, and 1,024 of them overran
the kernel's 16 KB stack (as the memory note on the kernel's stack
says, the fault then shows in a return elsewhere). make self's longest
command lines (a link's objects, a hundred or so) stayed below it.

Fixed: only the arguments the 128 bytes need, by List.iter into a
Buffer. The 1,024 names then listed in 0.91 s. Other List.map over a
process's data in the kernel are to be looked at.

## lib_core's List.init: a segmentation fault for a long list (2026-12-25, open)

Found while writing languages/ml/tests/runtime/marshal_c.ml. Built by
mini-ml, `List.init 300000 (fun i -> i * 3)` alone dies by a
segmentation fault on arm64 Linux, before anything else in the
program runs; on Plan 9 (arm, under mini-5i) `List.init 200000` does
(a fault at 0x7feffff0, the stack's end). OCaml's own List.init
switches to a tail-recursive loop past 10,000 elements; lib_core's
init_aux makes one frame for each element, as List.map does (the exec
fault just above). tests/modern/marshalled.ml makes 200,000 and so
passes on Linux only. The new test builds its list with a loop
instead.

## u-IX's collector and the empty arrays (2026-12-26, open)

Found while writing the chapter on `micro/kernel/image/Heap.ml` for
`micro/docs/literate/uIX.nw`. `Array.make 0 x` allocates a block of no
field, a header alone. Both bugs were reproduced on 0fe3f406 with a
program compiled by `micro-ml -L micro/lib -L micro/kernel`; nothing in
u-IX is known to meet either.

1. **An empty array whose header is the last word of the half is never
   copied.** Its address is then `from_hi` itself, and `copy_range()`
   tests `w < hi`. The pointer to it stays as it was, and the header is
   written over once that half is full again:

       let e : int array ref = ref (Array.make 1 0)
       let fill (left : int) (x : int) : int array =
         Array.make (((Mem.hl () - Mem.hp () - left) / 4) - 1) x
       let () =
         ignore (fill 4 0);
         e := Array.make 0 0;
         ignore (Array.make 1000 0);
         ignore (fill 0 1048576);
         ignore (Array.make 1000 0);
         ignore (fill 0 1048576);
         print_int (Array.length !e)

   prints 2048 instead of 0.

2. **A collection can make the live blocks larger.** A block of no field
   has no room for its copy's address, so each pointer to it gets a copy
   of its own (`copy()`'s comment says so). An array of n pointers to
   one empty array, 4(n + 1) bytes, takes 4n more after a collection.
   With an array over 60% of the free half,

       let n = (Mem.hl () - Mem.hp ()) / 4 * 6 / 10 in
       let a = Array.make n (Array.make 0 0) in
       ignore (Array.make (n * 9 / 10) 0);
       print_int (Array.length a.(n - 1))

   the machine stops with "out of memory". By reading the code, the
   copies then go past `to_hi`, which `copy()` does not check.

Not fixed. One empty array for all, a constant outside the heap that
`Array.make` gives for a length of 0, would remove both.

## u-IX's Log is blank after a long answer (2026-12-26, open)

Found while tracing a click on `Utils.ls` for the Overview of
`micro/docs/literate/uIX.nw`. With the 66 files of the whole system,
the answer is one line of some 1,600 characters, which wraps to more
lines than the Log's pane shows. The Log is then blank.

`TextView.reveal` moves the view's origin down until the end of the text
is shown, and the origin is always the start of a line of the text
('\n'). A line higher than the pane cannot be shown by its end, so
the origin goes past it, to the empty line after it. To see it: write
`Utils.ls` in the Launcher and click it.

Not fixed. The origin could stop at the last line that does not fit
(`Utils.ls` would then show its first files), or be able to be inside a
wrapped line.

## u-IX's web page: a page read stays at 0 KB, rarely (2026-12-26, open)

Found by running `micro/tests/MicroMachineWeb_test.py -offline` many
times at once on a loaded machine (a load of 50 to 100 for 64 cores).
About one run in 20 fails, at `Web.www "example.com"` or at the link
followed after it: the pane still says "reading http://example.com/: 0
KB ..." 30 seconds later, with no exception in the Log, and the machine
runs on. A run alone passed each time but once, beside other tests.

It is older than ^C: the page of 3d148110 fails in the same way. The
cause is not known. `Net.read` gives up after 600 polls of 100 ms, so
the test's 30 seconds end before it would say so.

## tiny-as: the number of a jalr or a sys is cut to 16 bits (2026-12-27, open)

Found while writing the chapter on the instructions of
`tiny/docs/literate/tIX.nw`. `TinyLibMachine.encode` checks that the
immediate of an addi, a load, a store, a branch and a jal fits, but not
the one of a jalr nor of a sys. So `jalr r1, 40000(r2)` assembles
without an error, and its listing says `jalr r1, -25536(r2)`; `sys
70000` becomes `sys 4464`. `ldw r1, 40000(r2)` is refused, as it should
be.

Not fixed. No code of ix is known to write such numbers.

## make self-mix on the Mac: MicroCPU.5 not Linux's (2027-01-01, open)

make self-mix on the author's MacBook Pro ended with two files that
differ: tiny/.depend (fixed, above) and _mk/5-plan9/tiny/micro/
MicroCPU.5, tiny-machine's micro-cpu compiled by mini-ml for the card.
The same day the two MicroCPU.5 were the same on the author's Linux
machine (md5 8de2fd8f732bc190e67af80563099287), and CI's run at
61dc7056d passed with every file the same. So it is only seen on the
Mac, once.

The cause is not known. The units that MicroCPU.ml names are
prerequisites in TinyMachine/accel/mkmicro, so a missing one is not the
likely reason. To do on the Mac, from the root, before another make
self-mix writes over the files:

    cd _make/9pi/self
    f=5-plan9/tiny/micro/MicroCPU.5
    md5 card-mk/$f src/_mk/$f
    cmp -l card-mk/$f src/_mk/$f | head -20
    diff <(strings card-mk/$f) <(strings src/_mk/$f) | head -40
