# docs/

The documents of ix, written with Claude Code: for each program, a
**plan** (`plans/`, what gets built and in what order, with its Status
log), a **tutorial** (`tutorials/`, how it works from scratch, for a
reader of the code), and a **related-work note** (`related-work/`,
where it sits among the real systems). Besides them, **notes**
(`notes/`) that cut across the programs: what was learnt debugging,
profiling and speeding them up, the font, the frame, the sound, the
keyboard, mini-9pi's one kernel lock, and how a module is tidied
([notes_tidying.md](notes/notes_tidying.md)). How u-IX runs under t-IX
under m-IX, and where each level is sped up:
[notes_nested_emulators.md](notes/notes_nested_emulators.md). `yoann_notes/` is the
author's. What is next for each system, a dated snapshot of the open
plans, is at the top of the repository: [plan.md](../plan.md).

t-IX's own documents are with its code, in
[`tiny/docs/`](../tiny/docs/), under the same names: its manual, its
plans (`plan_tiny_*.md`) and its notes (`notes_tiny_*.md`, the tiny
programs' spirit among them). Its web page, [t-ix.html](t-ix.html),
stays here, with the website.

u-IX's documents are with its code too, in
[`micro/docs/`](../micro/docs/): its language, u-ML
([language.md](../micro/docs/language.md)), its machine
([machine.md](../micro/docs/machine.md)), what each layer it removes
from t-IX costs and buys ([layers.md](../micro/docs/layers.md)), its
plan and its notes. Its web page, [u-ix.html](u-ix.html), stays here
too.

How the projects relate (the mini and tiny programs and the micro
system, the real and our own machines, the kernels, the code that is
not OCaml): [projects.md](projects.md).

What each size adds to the one below it, program by program (the
fonts, the compilers' optimizations, the shell...):
[mini_vs_tiny_vs_micro.md](mini_vs_tiny_vs_micro.md).

The manuals (`manuals/`): [m-ix.md](manuals/m-ix.md), the switches of
m-ix's programs; [t-ix.md](../tiny/docs/manuals/t-ix.md), in
`tiny/docs/`, the tiny machine and what runs on it; [mini-qemu.md](manuals/mini-qemu.md); and
[hosts.md](manuals/hosts.md), which programs run on Linux and macOS
too, and which only under mini-9pi or tiny-kernel, and why.

| program | plan | tutorial | related work | code |
|---|---|---|---|---|
| mini-mk, the build system | [plan_mk.md](plans/done/plan_mk.md) | [notes_mk.md](tutorials/notes_mk.md) | [notes_mk_related_work.md](related-work/notes_mk_related_work.md) | `builder/`, `tiny/TinyBuildSystem.ml` |
| mini-rc, the shell | [plan_rc.md](plans/done/plan_rc.md) | [notes_rc.md](tutorials/notes_rc.md) | [notes_rc_related_work.md](related-work/notes_rc_related_work.md) | `shell/`, `tiny/TinyShell.ml` |
| mini-ed, the editor | [plan_ed.md](plans/done/plan_ed.md) | [notes_ed.md](tutorials/notes_ed.md) | [notes_ed_related_work.md](related-work/notes_ed_related_work.md) | `editors/ed/`, `tiny/TinyEditorLine.ml` |
| mini-asm and mini-ld, the assembler and the linker | [plan_asm.md](plans/done/plan_asm.md) | [notes_asm.md](tutorials/notes_asm.md) | [notes_asm_related_work.md](related-work/notes_asm_related_work.md) | `assembler/`, `linker/` |
| mini-cc, the C compiler | [plan_cc.md](plans/done/plan_cc.md) | [notes_cc.md](tutorials/notes_cc.md) | [notes_cc_related_work.md](related-work/notes_cc_related_work.md) | `languages/c/`, `tiny/TinyC/` |
| mini-ml, the ML compiler (ocaml-light's ML, native, for arm and arm64; the target: mini-9pi) | [plan_ml.md](plans/done/plan_ml.md) | [notes_ml.md](tutorials/notes_ml.md) | [notes_ml_related_work.md](related-work/notes_ml_related_work.md) | `languages/ml/`, `tiny/TinyML/` |
| mini-ml, mini-cc and mini-datalog compiled to .NET's IL, and mini-analyze: one analysis program of the three languages, native and on .NET (C's bugs, ML's calls, dead code, capabilities, the exceptions ML's toplevels may let escape), on mini-9pi's card too | [plan_dotnet_languages.md](plans/done/plan_dotnet_languages.md) | a program on .NET, profiled: [notes_profiling_techniques.md](notes/notes_profiling_techniques.md) | | `languages/*/dotnet/`, `analyzers/` |
| mini-analyze and mini-datalog, static analysis of ix's C and ML: pointer analyses (Andersen's, Steensgaard's, Doop's contexts), dead code, exceptions, capabilities, bugs, summaries | [plan_datalog.md](plans/plan_datalog.md), [plan_bug_analyses.md](plans/done/plan_bug_analyses.md), [plan_analysis_summaries.md](plans/done/plan_analysis_summaries.md), [plan_analysis_scale.md](plans/plan_analysis_scale.md) | [notes_analysis.md](tutorials/notes_analysis.md) | [notes_analysis_related_work.md](related-work/notes_analysis_related_work.md) | `analyzers/`, `languages/datalog/` |
| mini-chidb, the relational database | [plan_db.md](plans/done/plan_db.md) | [notes_db.md](tutorials/notes_db.md) | [notes_db_related_work.md](related-work/notes_db_related_work.md) | `database/`, `tiny/TinyDatabase.ml` |
| the sound: `/dev/audio`, mini-play, the games' Audio, mini-rebirth | [plan_audio.md](plans/done/plan_audio.md) | [notes_audio_device.md](tutorials/notes_audio_device.md); what went wrong: [notes_audio.md](notes/notes_audio.md) | | `kernels/9pi/devices/audio/`, `lib_audio/`, `apps/music/`, `lib_playground/` |
| mini-git, mini-diff and mini-merge3, version control | [plan_vcs.md](plans/done/plan_vcs.md) | [notes_vcs.md](tutorials/notes_vcs.md) | [notes_vcs_related_work.md](related-work/notes_vcs_related_work.md) | `version_control/`, `lib_crypto/`, `lib_compression/`, `tiny/TinyVCS.ml` |
| mini-5i, the ARM emulator (arm32, arm64; Linux's or Plan 9's system calls) | [plan_arm.md](plans/done/plan_arm.md) | [notes_arm.md](tutorials/notes_arm.md) | [notes_arm_related_work.md](related-work/notes_arm_related_work.md) | `machine/`, `tiny/TinyCPU.ml`, `tiny/TinyMachine/TinyMachineCPU.ml`, `tiny/TinyMachine/hosts/unix/TinyMachineMain.ml` |
| mini-qemu, the Pi emulator (the Pi1 with 9pi and xv6; the Pi4 with xv6, one to four cores) | [plan_pi.md](plans/done/plan_pi.md) | [notes_pi.md](tutorials/notes_pi.md) | [notes_pi_related_work.md](related-work/notes_pi_related_work.md) | `machine/raspberry/`, `mini-pi` |
| mini-xv6, an xv6 in OCaml on the Pi1 and the Pi4 (the ladder kernels/steps/step1-5, then kernels/xv6: xv6's own programs, usertests, the screen, USB) | [plan_kernel.md](plans/done/plan_kernel.md) | [notes_kernel.md](tutorials/notes_kernel.md) | [notes_kernel_related_work.md](related-work/notes_kernel_related_work.md) | `kernel/` |
| mini-9pi, principia's Plan 9 kernel in OCaml on the Pi1 (boots principia's SD card to rc: 9pi.py's session as the C's; next rio, networking) | [plan_9pi.md](plans/done/plan_9pi.md) | | [notes_9pi_related_work.md](related-work/notes_9pi_related_work.md) | `kernels/9pi/` |
| mini-rio, a window system in OCaml on mini-9pi, with ix's own programs and disk (before it: a Plan 9 target for ix's programs, threads, the card, mini-dossrv, a file system in the kernel) | [plan_rio.md](plans/done/plan_rio.md) | how its threads wait: [notes_source.md](notes/notes_source.md) | [notes_rio_related_work.md](related-work/notes_rio_related_work.md) | `windows/rio/` |
| a desktop around mini-rio: rio scripted (rio -i, /dev/wsys, the layers), a panel, a start menu with icons, a desk, settings, expose by the draw device's Z | [plan_desktop.md](plans/done/plan_desktop.md) | | [notes_rio_related_work.md](related-work/notes_rio_related_work.md) | `windows/desktop/` |
| mini-oberon, the Oberon system (Project Oberon 2013's, without its compiler) in OCaml on the Pi, in one directory (the first of the `plan_system_*`) | [plan_system_oberon.md](plans/done/plan_system_oberon.md) (done) | | | `kernels/oberon/` (Oberon's tracks, viewers and texts, its commands clicked in any text, and its small programs: Hilbert, Sierpinski, Stars; its [README](../kernels/oberon/README.md); `./mini-pi -g mini-oberon`) |
| mini-singularity, Singularity's software-isolated processes, channels with contracts and manifests, in OCaml on the Pi, measured against mini-xv6 and mini-9pi | [plan_system_singularity.md](plans/done/plan_system_singularity.md) (done but its file service and its table: the plan says what is left) | | | `kernels/singularity/` (stage 6: a shell, and the console's driver a process given its registers by its manifest; OCaml programs as processes in the kernel's address space, started and waited for by one another, talking by channels whose contract the kernel checks at each message (`contracts/Pong`, by hand; the others made from a declaration by mini-singml, `singml/`, which also refuses a program whose source is not safe), blocks of an exchange heap passed by their owner's change and used in place; `numbers.sh`: a call, a yield, a message, a process, in instructions; `mini-mk check` there, `./mini-pi mini-singularity`) |
| mini-l4, a microkernel with seL4's model (capabilities, objects made from untyped memory, synchronous messages) at L4's size, in OCaml on the Pi; the file system and the drivers as programs in their own address spaces: the third side of mini-singularity's comparison (proposed, nothing written) | [plan_system_l4.md](plans/plan_system_l4.md) | | | `kernels/l4/` (to come; `survey.sh`) |
| mini-xen, a hypervisor in OCaml on the Pi 4 (EL2, a second translation): mini-xv6 and mini-9pi at the same time, their images not changed, each in its part of the screen; the devices a guest sees are mini-qemu's models, linked (proposed, nothing written) | [plan_system_xen.md](plans/plan_system_xen.md) | | | `kernels/xen/` (to come; `survey.sh`) |
| mini-dos, a DOS for the Pi in OCaml: one program at a time and no protection, a BIOS, int 21h and `COMMAND` over the card's FAT; then what programs made of it: a resident program, XMS, an extender (`DOSX`) that leaves the MMU-off "real mode" and comes back for each call, mode 13h with its palette and two pages (proposed, nothing written) | [plan_system_dos.md](plans/plan_system_dos.md) | | | `kernels/dos/` (to come; `survey.sh`) |
| mini-squeak, Squeak on the bare Pi, and mini-smalltalk under it: the author's playground's Smalltalk (the Blue Book's virtual machine in OCaml, the system and Morphic in Smalltalk) made a program of ix's; three hosts for one Squeak: the bare Pi, a window on Linux, a window of mini-rio under mini-9pi (stages 0 to 4 and 6 done: mini-smalltalk on Linux, by dune and by mini-ml; mini-squeak in a window on Linux, and on the emulated bare Pi 4, started from an image, the same first screen; slow by mini-ml) | [plan_system_squeak.md](plans/done/plan_system_squeak.md) | | | `languages/smalltalk/` (`mini-smalltalk -h`, `mini-squeak -h`; 57 tests), `kernels/squeak/` (its [README](../kernels/squeak/README.md); `./mini-pi -g -q mini-squeak`) |
| riscv64, a third architecture: the toolchain (`-m j`), mini-5i, its boards' emulator in a directory of its own (QEMU's `virt`, the RV2), the kernels by mini-ml alone, then the author's Orange Pi RV2 (proposed, nothing written) | [plan_riscv.md](plans/plan_riscv.md) | | | (to come) |
| the steps before tiny-kernel on tiny-machine: v0 (a page of assembly), t6 (a kernel in C); v6, xv6 on it, removed on 2026-10-13 | [plan_tiny_os.md](../tiny/docs/plans/done/plan_tiny_os.md) | (to write) | (to write) | `tiny/TinyKernel/steps/` |
| t-IX's signatures with clearer types than string, int and bool: descriptors, processes, boxes, the kernel's enumerations, after Fpath.t and Exit.t | [plan_tiny_types.md](../tiny/docs/plans/done/plan_tiny_types.md) | | | `tiny/` |

## The principles

They were first stated in [plan_mk.md](plans/done/plan_mk.md), the first
plan, which said they would move here when a second plan started; the
lessons of building mini-mk are folded in. They descend from the
Playground's (`~/playground/docs/claude_notes/README.md`), and a
plan restates only where it differs.

1. **Tiny, not toy: functionally equivalent on what real inputs use.**
   Every feature of the original is kept by default, and dropped only
   when that saves a lot of code or complexity; each drop is named in
   the plan, with how often real inputs use it (counted over
   principia's and xix's own files) and what it saves. Counts guide the
   choice; they don't make it -- it is a judgment.
2. **A different design, not a shorter copy.** principia's C and xix's
   OCaml are the specification and the inspiration, not the template.
   Each plan says where its design departs from both and why that is
   smaller -- and keeps the design that turned out wrong in its Status
   (mini-mk's first one did).
3. **Differential tests against a runnable reference.** The same input
   through the mini program and the real one, outputs compared exactly.
   The reference is a binary that runs today (for mini-mk, 9base's mk,
   `/usr/lib/plan9/bin/mk`), and **the program is the specification,
   the man page a hint**: where they disagree, the program wins (mk(1)
   was wrong about command-line assignments). Quirks the reference
   has are kept, each with a corpus case; the few differences made on
   purpose are documented, each with an expected output of its own
   (`case.mini.out` beside the reference's `case.out`).
4. **Test against the field's own laws**, where it has them (for a
   build system: correct, minimal, idempotent, parallel = sequential).
5. **The `.mli` explains, and the tests check its worked example**: an
   ASCII diagram, concrete numbers, a reference with its year. Check a
   worked example on the reference before writing it down.
6. **Deterministic, therefore testable**: no wall clock or file system
   buried in the logic; the outside world is a record of functions, so
   tests can fake it.
7. **OS access through capabilities** (`Cap.*`, the `caps` package from
   opam, xix's).
8. **The simple version stays, beside the better one, switchable.**
9. **Several files for the faithful program, lex/yacc where the grammar
   nests; then a free variant in one file.** Once the faithful program
   is done, a second one drops compatibility and keeps only the idea,
   in a single `TinyXxx.ml` under the top-level `tiny/` (the tiny
   program, tiny-xxx, where the faithful one is mini-xxx), beside its
   siblings (`tiny/TinyBuildSystem.ml`: 261 lines of code
   against mini-mk's 1,398), so the one-file programs read as a set. Choosing its features is the hard part:
   fundamental enough to do real work, checked on a real input, and
   not too big.
   Code that several programs really share may go into an intermediate
   library: the top-level `lib_core/` for the programs (now whole
   files, children and pipes, and the console, through the
   capabilities), or a `tiny/TinyLibXxx.ml` for the one-file
   variants, which are then one file plus the libraries they name.
   Factor what is duplicated in fact, not in advance.
10. **Honest, and counted**: lines per module against the twins in the
    Status, the ceiling stated up front, a target set before and
    compared after (mini-mk missed its 750 by a factor of 2.4), and
    dates and names from memory marked as such.
11. **Comments describe the code as it is**; new comments in existing
    code are tagged `claude:`.
12. **The data are OCaml variants, checked by the compiler.** A closed
    set -- operators, kinds, classes, storage, a statement's forms, a
    node's addressability -- is a variant, never a string, an integer
    code or a bit set: a misspelled `"<="` or a case forgotten is then
    a compile error, not a wrong output. Concretely:
    - **Split a type until every match is exhaustive** without a
      catch-all or an `assert false` (TinyC's `binop = A of arith | R
      of rel`: the machine matches arithmetic and relations apart).
    - **Trees are ADTs** (an expression's kind with its attributes;
      statements, declarators, initializers each a type of their own),
      not one node with an op, a left and a right; **passes are
      functions from a tree to a tree**, not rewrites in place.
    - **Desugar to fewer forms** where the output allows it (TinyC's
      `&&`, `||`, `!` as `?:`, `while` as `for`): fewer constructors,
      fewer cases in every match.
    - **The output is the contract, the representation is free**: a
      twin matches its reference byte for byte (languages/c/'s listings
      are 5c's and 7c's), yet keeps the C original's shape only where
      the output depends on it (allocation order, sort ties, number
      formats); `-x`'s dump became the ADT's own.
    - **An `(* old: ... *)` note** on the new type says, in two or
      three lines, what it replaced and what that allowed (a crash, a
      catch-all, a sentinel): the software engineering lesson, kept
      short (the history is in git), and marked, since other comments
      describe the code as it is (principle 11).
    - Clarity first, fewer lines second: the rewrite of languages/c/'s
      trees removed 134 uses of `Tree.l n`, 80 tests of `.op` and two
      thirds of the assignments to fields, for 75 lines fewer.

## compat/, simple/, opti/: a twin's contract, and what it costs

A twin's size is its contract's. Where matching the reference byte for
byte takes a whole algorithm of the reference's, that code is in a
`compat/`, beside a `simple/` whose contract is only the behavior, and
an `opti/` brings the original's optimizations back by their ideas,
each behind a flag: [variants/compat.md](plans/variants/compat.md) (the rule,
the measurements, what moved: mini-cc's back end, mini-ld's `follow`,
mini-ml's `Gas`), [variants/simple.md](plans/variants/simple.md) (`mini-cc
-simple`, a stack machine for both machines) and
[variants/opti.md](plans/variants/opti.md) (`mini-cc -simple -O`,
`mini-ml -O`; then the emulators), and an optimizing back end in SSA
form beside them, optional too, combinable with `-O`:
[variants/ssa.md](plans/variants/ssa.md) (`mini-ml -ssa`, planned). `make loc`
counts neither `compat/` nor `opti/` (it says them apart), and [loc.md](loc.md)
is the log of its totals, the number ix means to keep small. Beside them, the modern designs
where ix followed Plan 9's ([variants/modern.md](plans/variants/modern.md):
diff's algorithms, build systems à la carte, compiled queries, a
generational collector, the calling convention...) and the redesigns
toward OCaml's ADTs ([variants/redesign.md](plans/variants/redesign.md)).
The per-tool plans are `docs/plans/plan_<tool>.md`; the ones that cut
across the tools, `docs/plans/variants/`.

## Bugs found in the references

What the differential tests and the ports found in the programs ix is
tested against, for their authors to decide:
[`bugs/goken.md`](plans/bugs/goken.md) (goken's toolchain and
sources, principia's C, 9base and plan9port) and
[`bugs/xix.md`](plans/bugs/xix.md) (xix's omk and orc, and what
its toolchain doesn't do yet that goken's output depends on). mini-chidb's found some in chidb
([`bugs/chidb.md`](plans/bugs/chidb.md)), and its fuzzer one in
OCaml's arm64 native code generator
([`bugs/ocaml.md`](plans/bugs/ocaml.md)); mini-xv6's first step
some in ocaml-light's cross-compilation
([`bugs/ocaml_light.md`](plans/bugs/ocaml_light.md)).

## References in the code

The classic papers and books behind an idea are cited next to the
code that implements it, as in the Playground's `.mli` files
(`~/playground/physics/3d/Collide3d.mli`): a `References:` paragraph
at the end of the module's header comment, in the `.mli` when there
is one (the `.ml` otherwise, as for the one-file programs of
`tiny/`). Each reference says what the paper did (its problem, its
machine), which function or idea of the module uses it, and where
this code differs or took the other road: Feldman's "Make" (1979) in
`builder/Graph.mli`, Thompson's regular expression search (1968) in
`editors/ed/Regex.mli`, Szymanski's span-dependent instructions (1978)
in `linker/Arm.mli`, as the road not taken. They are checked, not
quoted from memory: a quote is from the paper itself (principia has
the Plan 9 ones, under `builders/docs/`, `shells/docs/`,
`assemblers/docs/` and `compilers/docs/`), and a detail that could
not be checked -- a page, an issue, a chapter -- is left out. The
related-work notes (`related-work/`) have the longer story, and the
works that are not tied to one module.
