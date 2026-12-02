# Plan: floats in t-IX, what they would cost and whether to add them

The author (2026-12-01): "how much work it would be to add floats to
tiny-machine and the toolchains? Is float so fundamental that it's
hard to skip it, even for t-ix? Analyze and report", then, of
~/principia: "I was actually surprised that in ~/principia there was
lots of code not using any float, and some of the needed float
function were not even linked for a long time for many programs
because not needed", and "yes" to writing it up as a plan.

**Status: decided, not done (2026-12-01).** The author: "let's record
that I think it's not that needed for t-ix in the end", "not worth
it I think". t-IX stays without floats; this file keeps the analysis,
and section 4 is the road if the question comes back.

## 1. Where t-IX stands

No floats anywhere on tiny-machine: not in the CPU (TinyMachineCPU),
not in tiny-cc ("each of these would cost too much here: floats,
unions...", TinyC.mli), not in tiny-ml (TinyML.mli, its dropped:
compared with mini-ml), not in TinyLibCore (Marshal: "no float"). Only
host code uses them: tiny-machine's clock (TinyMachine.ml), which
tiny-ml -depend leaves out for that reason.

Every place that met floats took integers instead, each decided in its
own plan:

| program | its twin's floats | what t-IX does | where decided |
|---|---|---|---|
| orrery | Kepler's equation by Newton's method | 4096ths of a turn, fixed point | plan_tiny_ellipse.md |
| KGraphics' ellipses | Memshape.ml | an integer square root, 31 bits safe | plan_tiny_ellipse.md |
| playground | shapes under an affine transformation, `Tick of float` | pixels, sin and cos tables | plan_tiny_windows.md |
| temp | one decimal | rounded to a whole degree | TinyAppTemperature.mli |
| calc | fractions | none | TinyAppCalculator.mli |
| office's sheet | floating point | integers | plan_tiny_office.md |
| play | the WAV decoded into floats | decoded as it plays, 16 bits | plan_tiny_audio.md |
| seq | floating point | integers | plan_tiny_utilities.md |

## 2. Is float fundamental? No.

Measured on ~/principia: the `.c` files containing the word `float` or
`double`, per directory (2026-12-01):

| directory | with floats / all |
|---|---|
| database | 0/41 |
| windows | 0/37 |
| security | 0/80 |
| games | 0/7 |
| lib_networking | 0/29 |
| shells | 1/38 |
| networking | 4/106 |
| editors | 4/50 |
| lib_graphics | 4/116 |
| kernel | 16/411 |
| utilities | 14/70 |
| typesetting | 54/133 |

The hits in assemblers/, compilers/ and linkers/ are mostly floats as
data the tools translate (constants, instructions), not computations.
The kernel's are its floating-point state, saved for the processes, not
used by the kernel (not opened one by one). Only typesetting, a few
utilities (hoc, seq) and libc's formatting and math compute in floats.
As the author remembered, a program that does not print a float does
not link libc's float formatting.

History says the same:

- Unix ran on PDP-11s without a floating-point unit; Plan 9's kernel
  never computes in floats.
- TeX and Metafont use fixed point (scaled, 16.16) on purpose, so that
  a document gives the same output on every machine.
- Doom's `fixed_t` is 16.16: the 386 and 486SX had no fast floats.

Floats are fundamental to numerical work, transformations in graphics,
signal processing and spreadsheets, that is to applications, not to a
system. t-IX's "integers only" is a twist that teaches something, as
TeX's choice does.

## 3. The hard part: the same bytes as the host

Each tiny program is also compiled by OCaml for its tests, and the
transcripts must be the same. OCaml's float is 64 bits; tiny-machine's
registers are 32, and tiny-ml's integers 31, so a float can never be an
immediate value.

- **Doubles** meet what dropped `long long` from tiny-cc: one value in
  two registers, or a second register class (TinyC.mli: "started once,
  then abandoned"). Printing them exactly is m-IX's lib_core/libc/ix/fmt.c
  (596 lines with strtod, checked against glibc on millions of floats).
- **FMA**: OCaml on arm64 fuses `a*b+c` (mini-ml does not), so even
  doubles would not give the host's bits without care.

## 4. The cheap road: Wirth's RISC5

Project Oberon's RISC5 keeps single-precision REALs in its integer
registers and adds four instructions, FAD, FSB, FML, FDV; RISC-V's
Zfinx does the same. For t-IX:

| part | work | rough LOC |
|---|---|---|
| TinyMachineCPU, TinyLibMachine | about 7 new `alu` cases: fadd, fsub, fmul, fdiv, flt (fle by swapping), int to float, float to int. The interpreter computes in OCaml's double and rounds to single (`Int32.bits_of_float`), which is exact for + − × ÷ √ (a double has more than 2p+2 bits). tiny-as and the listing take them from `alus`. | 30–50 |
| tiny-kernel | nothing: no floating-point registers to save at a switch | 0 |
| tiny-cc | `float`, its literals, the usual conversions, the f-ops in Machine.ml. 4 bytes: the calling convention and the stack in registers unchanged. | 150–250 |
| tiny-ml | float literals, `+.` and the others as primitives, a float boxed (a header and one word), its tag in ml.c's compare, hash and marshal | 250–400 |
| libraries | `string_of_float`, `float_of_string`, `%f` in Printf and libc; sqrt, sin, cos, atan2, exp, log | 200–300 |

About 600 to 1,000 lines, 3% to 5% of t-IX, plus tests.

The host stays byte-identical: TinyLibCore's Stdlib is t-IX's own, so
compiled by OCaml it defines `+.` as "in double, then rounded to 32
bits". Host and tiny-machine then give the same bits, and the rounding
in between keeps OCaml from fusing a multiply and an add.

The price, to say in TinyML.mli: tiny-ml's float is 32 bits where
OCaml's is 64 (as its ints are 31), and TinyLibCore's Stdlib is no
longer a plain subset of OCaml's there. Printing a single float is
easier than a double, but a correctly rounded `%.9g` still wants big
integers or care; Oberon's Texts.WriteReal prints approximately.

## 5. The roads not taken

- **Doubles in pairs of registers**, or a second register class with
  its loads and stores: the second class in both compilers, and the
  kernel saving it. That is m-IX's road (mini-ml, VFP on arm), already
  taken there.
- **Memory to memory on boxed doubles** (`fadd rd, ra, rb`, the
  registers holding addresses): fits tiny-ml, which boxes floats
  anyway, but tiny-cc would need a slot in the frame for each depth of
  its stack. Doubles exact, but printing them is fmt.c's size again.
- **Software floats only** (no new instructions): the same compiler
  work, plus an IEEE library over integers (libgcc's soft-fp, several
  hundred lines), and slow.

## 6. Recommendation

Keep floats out of t-IX. The workarounds of section 1 cost little, and
the integer versions teach the fixed-point idea of TeX and Doom.

If floats come, only by section 4, in this order, each step its own
commit: (1) the instructions in tiny-machine with tiny-as's test of
the listing; (2) TinyLibCore's float on the host, rounded to 32 bits;
(3) tiny-ml; (4) the orrery by Newton's method, as its twin, to show
it; (5) tiny-cc, only if a C program needs it.

Not run: nothing was built or measured, except principia's counts in
section 2 (grep -rlwE "float|double" per directory).
