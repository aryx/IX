# Plan: simpler builds and scripts for u-IX

The author (2026-12-18): "in the past I tidy up tiny/ and mini by
simplifying Makefile, Buildfile, scripts, etc. Can we do the same in
u-IX? analyze and report", then "write the plan doc, then start with
the host.sh helpers".

**Status: done (2026-12-18). Step 1 done (2026-12-18): the
scripts 176 lines removed, 130 added, most of the added ones
`host.sh`'s comments; the consoles' inputs of the system's boots the
same bytes as before. Step 2 done (2026-12-18): measure.sh's output and
ocaml_check.sh's the same as before. Step 3 done (2026-12-18): one
micro/Buildfile (98 lines against 113, half of them comments), one
micro/.gitignore for the three, make clean; the two programs the same
bytes as the two Buildfiles made, now in micro/. Step 4 done
(2026-12-18): make tix O=dir T=dir, a copy of the Buildfile and the
.ml of its directories (no git needed: the copy is found, not listed),
which tests/lite.sh's micro_tix uses in one line; make tix runs make -C
../tiny first, unless given another T; make test-long in micro/, which
../Makefile's test-long runs; make clean keeps u-IX's disk (`_make/disk`,
the files of its sessions) and removes the rest of what is remade.
Step 5 done (2026-12-18; the author: "let's do step 5", "seems like a
good way to be consistent across mini/tiny/micro no?"): make stage0
(dune), make (`_make/boot.img`, at each make: 0.06 s), make self; make
run and ../micro-machine u-ix and -web read that image, run.sh no
longer builds it. The plan is done.**

## Where u-IX starts from

u-IX is already in better shape than m-IX was when
`docs/plans/done/plan_simpler_builds.md` started. Nothing prints noise,
no rule searches for a source, and every script reads a build without
making one. The parts are small: `Makefile` (64 lines), the two
Buildfiles (`machine/` 63, `compiler/` 50), `host.sh` (60), `run.sh`
(43), the fifteen scripts of `tests/` with `lib/ocaml_check.sh` (about
830), and `micro_tix` in `tests/lite.sh` (15). What can be gained is in
two places: the test scripts repeat the same glue many times, and
`micro/Makefile` and the Buildfiles do not yet follow what tiny/'s
tidy-up settled on (f0601cfb, e10520b9, 9f6f3ffc, fcb2deaff).

These counts cover `run.sh`, `tests/*.sh`, `lib/ocaml_check.sh` and
the top `micro-machine` script, as of 7502a685:

| written | what |
|---|---|
| 17 | `ROOT=$(cd "$(dirname "$0")/../.." && pwd)` |
| 16, 14 | `ML=` and `MM=`, the host's micro-ml and micro-machine; four scripts (`speed.sh`, `measure.sh`, `tiny.sh`, `tiny_long.sh`) without `${ML:-...}`, so `ML` cannot be given to them |
| 17 | `W=$(mktemp -d)` and its `trap` |
| 13 | `{ files $init ...; list init $init; echo; }`, the console's input of a boot |
| 8 | the boot of the whole system: `boot_image`, `init=$(system X)`, then that input with `$SYSTEM_FILES` |
| 4 | the kernel's drivers, `Mem Thread Cap Disk Files Screen Input Command` (`kernel/order` without `Heap`), and two shorter lists in `boot.sh` and `self.sh` |
| 3 | `tiny-mkfs` on a directory, `find`, `sort`, `sed`, then `truncate -s 64M`, in `tiny.sh` and `tiny_long.sh` |
| 4 | the `sed` reading micro-machine's `-count`, in `speed.sh` and `measure.sh` |

## The plan, cheapest first

Each step stands alone, and `make test-uix` checks the first three (the
t-IX jobs need `make test-tix`'s build, or `make test`).

1. **The scripts' shared glue in `host.sh`.** `host.sh` becomes what
   every script of u-IX's sources first, by its own path: it sets
   `ROOT`, `ML` and `MM` (each overridable), and goes to `ROOT`; `work`
   makes `W`, removed at the exit. New functions say what the scripts
   wrote by hand: `kernel` (the drivers, `kernel/order` without `Heap`,
   which the boot image holds already), `base` (the library, the
   drivers, the network and the graphics: what `screen.sh` loads before
   its scenario's modules, and the start of `system`), `program x` (x.ml,
   or the modules of the directory x in x/order: the corpus's and
   errors/' programs), `boot_input "init" file...` (the console's input
   of a boot: the files, then init listing its modules), and
   `system_input last` (the same for the whole system with
   `$SYSTEM_FILES`). `analyze.sh` stops writing `ordered` by hand. The
   shorter kernels of `boot.sh` and `self.sh` stay written out: they
   are chosen, not the drivers less some.

2. **The other repetitions.** `speed.sh` and `measure.sh` share a
   `count` (a run's instructions); `tiny.sh` and `tiny_long.sh` share
   `tix_root` and `tix_disk` (t-IX's system with micro-machine in a
   directory, and the disk made from it), all three in `host.sh`, which
   both already source: no file of their own. `lib/ocaml_check.sh`
   moves to `tests/` beside the other scripts, and its pseudo-directory
   `last` goes: System and Console are checked after the loop.

3. **One Buildfile for the two t-IX programs.** `machine/Buildfile` and
   `compiler/Buildfile` repeat the same variables (`TINY`, `T`, `STDLIB`,
   `CRT`, `MLRT`, `MLEND`, `SYS`) and the start and link rules, and each
   compiles `Opcode.ml`. One `micro/Buildfile`, with a rule per
   directory as `tiny/Buildfile` has (`machine/&.o`, `machine/tiny/&.o`,
   `machine/host/&.o`, `net/&.o`, `compiler/&.o`, `compiler/tiny/&.o`),
   builds both, `Opcode` once: about 65 lines instead of 113, and `make
   tix` one `tiny-build`, its `PATH` given once as tiny/Makefile's `BIN`.
   A `clean` rule too, which `make tix` lacks: its `.o`, `.tmi`,
   `.texe`, `.map`, `.manifest` and `.tiny-build` stay in `machine/` and
   `compiler/` today.

4. **`O=` in `micro/Makefile`, as in tiny/Makefile.** `micro_tix` in
   `tests/lite.sh` copies the sources by six `cp` lines, naming the
   network's four files a third time (after the Buildfile and the dune
   files). With `O=dir`, the Makefile copies the files `git ls-files`
   lists and builds there (e10520b9's way), and the job is `make -C
   micro tix O=$W/micro-tix`. The top Makefile's `test-long` line,
   which gives `tiny_long.sh` three paths, can become a `micro/`
   target the same way. `make clean` runs the Buildfile's and removes
   `_make`. `tix` names what it needs, t-IX's tools and library
   (fcb2deaff's rule): `make -C ../tiny` and not `images`, if
   `STDLIB` is all it reads from there (to check).

5. **Stages, to decide.** `make` in micro/ is still `dune build`, the
   opposite of f0601cfb and 9f6f3ffc ("make builds ix by ix"). u-IX's
   version would be stage 0 `make stage0` (dune: the host's micro-ml
   and micro-machine), stage 1 `make` (`_make/boot.img` and the disk's
   input, `host.sh`'s `boot_image` and `system_input`, which every
   script now makes again), stage 2 `make self` (`tests/self.sh`,
   micro-ml compiling itself on u-IX). Against it: u-IX's real build
   happens at its boot, from the disk, so stage 1 would be thinner than
   t-IX's. The author's call.

## Not taken

- A shared helper for the ok/FAIL/RECORD loops of `corpus.sh`,
  `machine.sh` and `errors.sh`: about ten lines each, simple, and a
  helper would hide them for little.
- One rule for `Machine.ml` in `machine/unix/dune` and
  `machine/web/dune`: a library shared by the two would bring back the
  `-opaque` boundary that the concatenation is there to avoid.
- Merging `micro-machine` and `run.sh`: `micro-machine u-ix` already
  hands over to `run.sh`.
