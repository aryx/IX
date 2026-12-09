# Plan: unused entities, whole-program (`mini-analyze -dead`, `-exports`)

The author (2026-12-07): "would be great that those checks such as
mutable field never reassigned would be detected in mini-analyzer too;
sounds like a useful global analysis; I actually wonder how ocamlc can
detect such error given it only analyze a single module. unread field
is also a useful global analysis to add to mini-analyzer (and other
similar unused <entity> analysis)", then, on the next steps: "ok those
items make sense; let's save them in the mini analyze plan document".

Status: the analyses are done (below); the next steps are the gaps
their reports showed, not started.

## Done (2026-12-07)

OCaml's unused warnings see one unit, so they say nothing of a type or
a name an .mli gives out; these see the whole program, and with the
call graph count a use by dead code as none. dead.dl's design says how
each generalizes OCaml's.

- dac06553: a record field named by its type, `fld:M.t.x` (two types'
  `ep0` were one place: Devusb's read kept Etherusb's alive). 27 dead
  fields more on m-ix.
- 4715f132: a mutable field read and never set, warning 69 for every
  type (19 on m-ix).
- dad44a86: a constructor built and never told apart by a pattern or a
  comparison; a constant one matched and never built, warning 37 for
  every type (23 and 15 on m-ix).
- 6f5c8e08: an exception caught or declared that nothing raises,
  warning 38 and a handler that cannot run (17 on m-ix). It found
  mini-ml's runtime dropping write errors (docs/plans/bugs/ix.md).
- 4ceef350: `-exports`, an .mli's name only its own unit uses (631 on
  m-ix, 135 on tiny's build); its own flag, a question of interfaces.

## Next

In this order; 1 and 2 are behind most of the false reports.

1. Every linking program votes. dead_all.dl keeps a report where every
   program owning the file says it; a library's user from another part
   does not own it, so its fields and constructors are reported:
   `Pcode.*`, read by mini-turbopascal's Pdebug; it matters more for
   `-exports`. The agreed fix (2026-11-26): own_member, any project
   file the program links but the standard library's; check.sh ix also
   reads _mk/5 (the card's build); check.sh tiny reports on tiny/'s
   files only. Then re-record once and diff.
2. A value given to a file is read. A value passed to `Marshal` or
   `output_value` is read and matched by the program that reads the
   file: `Asm.instr.args` (mini-cc to mini-ld),
   `TinyLibMachine.place.Abs`/`Pc` (TinyAssembler to the tiny linker,
   in tiny/tests/checks/dead.txt). Closure_facts' `marshal` already finds the calls.
3. mini-ml's runtime raises `Sys_error` on a short write (flush_chan),
   with `[@@raise Sys_error]` on flush, the outputs and close_out so
   -exn sees it. A fix, not an analysis: when the author asks.
4. Read the rest of the reports: the 27 new dead fields, the
   constructors never matched and never built beyond the ones read,
   real or a gap of the analysis; the real ones for the tidying pass.
