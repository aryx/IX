# Fundamental features missing from m-ix's programs

The author (2026-12-05): "we should avoid skipping fundamental things
for each program in m-ix and t-ix. I think functors and objects can be
dropped from mini-ml, they are not as essential as the core ml
features, but exhaustive check is fundamental part of having ADTs".

A mini program drops what is inessential to its kind, not its core.
This plan is a survey of the core features m-ix's programs skip, made
by reading the code and the headers (four agents, one group of
programs each, 2026-12-05; nothing built or run, so each gap is to be
confirmed by a test before its fix). t-IX's half is
`tiny/docs/plans/done/plan_tiny_fundamentals.md`.

**Status: done (2026-12-06; the author: "let's commit and move the
plan to done/ then").** The seven clearly fundamental gaps are fixed,
each with a test (below, in the order done: 2, 1, 3, 5, 4, 6, 7). What
is left: the debatable ones, not decided (mini-9pi's permissions and
log, mini-5i's writable text, mini-chidb's DELETE, mini-lynx's forms,
mini-netscape's selection, mini-pascal's pointers, ...); the mini-ld
store into a function's address (docs/plans/bugs/ix.md, recorded, not
fixed); and what each fix says it did not do: the window's close box
in mini-office, a stack overflow under mini-ml still ends
mini-netscape, Google's events back after a delete in mini-pim,
\cleardoublepage.

Done the same day, before the survey:
mini-ml's exhaustiveness check (`Exhaustive`, `1c9f5697`) and its
unused-variable check (`Unused`, OCaml's 26 and 27), stdout flushed
before an uncaught exception (the runtime runs Stdlib's `at_exit`, as
OCaml's). Proposed with them: `plan_bug_analyses.md`'s A16 (a division
by a value that may be 0).

**Done:** 2 (2026-12-05; the author: "seems pretty fundamental indeed
to restrict what users can do ... and definitely not bypass secure
mechanism put in place by the kernel"): Board.user_may(), CP15 in user
mode an undefined instruction but for the barriers and the thread
registers (and the board's host calls, which check the asking mode);
machine/raspberry/tests/User_cp15.ml, a make test job. ix's user code used
none: make self-quick under mini-9pi as before. Then 1 (2026-12-06;
the author: "yes let's do the shared text one"): a text's pages read
only, a store into them the program's trap (Fault.map_seg()), and a
read into them refused (the kernel's copyout writes only a page the
user may write); a debugger's breakpoint in its process's own copy
(Fault.own_text(), Plan 9's txt2data), so the kept text stays the
file's. machine/tests/plan9/text.c in seg.sh's boot (HEAD's kernel:
the child's store changed its parent's code, seven(1) = 24899).
make self-quick: 46 s of mk on the card, HEAD's kernel 45 s. Found
on the way: mini-ld sends a store to a function's address into the
data (docs/plans/bugs/ix.md); mini-5i lets a program write its own
text (its own copy: debatable below). Then 3 (2026-12-06; the
author: "good, let's commit and move forward"): Ip.input drops a
packet whose header length, total length or checksum is wrong,
Tcp.valid() a segment whose data offset is not within it or whose
checksum is wrong, Icmp.input a message whose checksum is wrong, as
Plan 9's ipiput and tcpiput. Checked by a scratch mini-qemu whose
Usernet sends each data segment twice, the first copy with a byte
changed: HEAD's kernel took it (mini-curl read "ITTP/1.0 200 OK"),
the fixed one read the second; check-ix-net under QEMU and mini-qemu.
Then 5 (2026-12-06; the author: "let's move forward"): File_menu
keeps the version of the document saved, opened or started, Undo's
(Undo.version(), a number per edit recorded, kept by an amend, an undo
back to it the same); New, Open... and Exit of another version put up
"untitled has changes not saved", Discard or Cancel, as the
Macintosh's; Save As onto another document's name asks to Replace.
Comparing Saved's bytes instead was tried and dropped: they hold the
caret, the scrolling, the texts' undo, and in the reopened session
they changed between a save and New with nothing done (a growing run
of '1's, not traced). Checked: Unit_store's tests, the frames sessions (reopened
saves, then New: no question), and a session typing then New, the
dialog's frame looked at, Discard then the start screen.
Then 4 (2026-12-06; the author: "let's commit and move forward"):
Tab.step() catches what a piece raises, and the tab reads an error
page in its place ("the browser failed on it: ..."), as for a file
not there; the error page failing too, the tab stops. The window's
`Error e -> raise e` stays for a bug in that handler. Checked: a new
unit test (browsers/netscape/tests, in make test), an about: page
whose maker raises: the error page, then Back to the page before;
with the catch taken out it fails on Failure("boom"). Not covered: a
stack overflow under mini-ml is a fatal error of its runtime, not an
exception (docs/plans/bugs/ix.md, YouTube's style sheet), so that
case still ends the browser there; under OCaml it is Stack_overflow,
caught.
Then 6 (2026-12-06; the author: "let's commit and move forward"):
Delete, a key and a menu item, in Notes (the note selected or open),
People (the person selected or open), Calendar (a day's selected
event, its repeats with it) and Money (the register's line, both its
accounts); each asks first in the status line, "delete X? y: yes,
another key: no", the Palm's question (Pim_look.answered()). And
`mini-pim remove id...`, all or none. Checked: Unit_delete (a note: n
keeps it, y deletes it, the other stays; a person), remove by hand (a
missing id refused, nothing removed), pim's frames, mini-mk's build.
Not done: an event of Google's calendars comes back at the next Get;
the links to a deleted item stay, pointing at nothing.
Then 7 (2026-12-06; the author: "yes; why those features were
skipped in the first place? They were difficult to implement?"). Not
difficult, and not decided: .bp came with stage 1, manual pages for a
terminal, which has no sheets, and was put with the requests read and
dropped (.vs, .ne, .ad); \newpage, \clearpage and \pagebreak came with
stage 7 in the table of commands that make nothing, beside \vfill.
When sheets came (To_pdf) nobody went back to that list, and the tests
count words and lines, which a sheet's end does not change. The cost
was that the document had no way to say it: Doc.New_sheet (new),
Layout's Cut, To_pdf ending the sheet there if anything is on it (two
breaks make one), nothing on a terminal; read from .bp, from LaTeX's
three, from the format's \newpage, and written back by -T md.
Checked: a page of each kind, 2 sheets from .bp and \newpage, 3 from
\newpage then \clearpage and \pagebreak[3] with nothing between; the
format written and read again, the same; sample.md and sample.nw with
a break, sample.expected recorded again (the breaks, two messages'
line numbers, the sums), the same by mini-mk's build. Not done:
\cleardoublepage still makes nothing (before a book's chapters,
where LaTeX may leave a sheet blank).

## Clearly fundamental

### Kernels and emulators

1. **(done)** **mini-9pi: a program's text is writable, and shared.** A write to
   a kept text's page maps the same physical page read-write
   (memory/Fault.ml), and rfork shares Text (processes/Sysproc.ml): a
   stray store changes the code of every process running the file.
   Main.mli says the read-only text is not there (its "UDP" in the same
   sentence is stale: network/ip/Udp.ml). Plan 9's way: Text read-only,
   a write the program's trap; the debugger's breakpoints go through
   /proc/n/mem (Usermem), which can copy the page. About 15-30 lines.
2. **(done)** **mini-qemu's 32-bit boards: user mode runs CP15's MCR/MRC.**
   `Board.coproc` and `mcr` (machine/raspberry/boards/Board.ml) do not check
   the mode: a user program can turn the MMU off or set DACR to
   manager, which bypasses every check of Mmu32. The rest checks
   privilege (Arm32's CPSR, CPS, VFP; Arm64's system registers by
   level). In user mode, Undefined_instruction but for the few
   operations ARMv6 and ARMv7 allow at PL0 (barriers, TPIDRURO's
   read). About 5-10 lines.
3. **(done)** **mini-9pi's network: incoming checksums not verified, a TCP
   header's offset not bounds-checked.** `Ip.input`, `Tcp.input`,
   `Icmp.input` compute sums only to send (only UDP checks); a data
   offset past the packet's end raises Invalid_argument in the clock
   tick (Main.ml), likely the kernel's panic. tiny-kernel's KNetwork
   verifies them all. About 10 lines.

### Applications

4. **(done)** **mini-netscape: one bad page takes the browser down, every tab.**
   Tab_worker.ml catches a tab's exception, and Netscape.ml re-raises
   it in the window (`| Error e -> raise e`); plan_browser.md records
   such a crash (YouTube's style sheet under mini-ml). An error page in
   its tab instead, as for a file that is not there. About 15-30
   lines.
5. **(done)** **mini-office: unsaved work thrown away without a question.**
   File_menu.ml: quit, New and Open ask nothing ("nothing asked of a
   document not saved"); Save As overwrites a name. tiny-office refuses
   ("Not saved: Save it, or Quit again") and shows "(modified)". About
   30-50 lines.
6. **(done)** **mini-pim: nothing can be deleted from the windows.** The
   calendar's, people's, notes' and money's keys have no delete, nor
   the command line a `remove` (Items.remove is used for drafts and
   synced calendars only). About 40-80 lines.
7. **(done)** **mini-troff: no forced page break.** `.bp` ignored
   (roff/Fill.ml), LaTeX's `\newpage`, `\clearpage`, `\pagebreak`
   mapped to nothing (latex/Latex_names.ml), Ixdoc has none, though
   tiny-office's format separates its pages with `\newpage`. About
   20-40 lines.

## Debatable

- **mini-9pi:** no permission checks, not even against the mode bits
  (`Dev.tab_open`; Kfs says 0666 and 0777 for every file: xv6fs keeps
  none); a Plan 9 terminal is one user (eve). Done (2026-12-06; the
  author: "you should not be able to open a file without the correct
  permission"): Xv6fs keeps a mode (its fourth extension), chmod sets
  it, an open or a create is checked against the owner's bits
  (Dev.perm_check(); tests/session-card-files). Not done: the execute
  bit (ix's tools make programs 0666; mini-ld would have to make them
  0775), and mini-mkfs copying the host's modes. Its disk file system
  (Xv6fs) has no log, the one thing xv6's teaches (log.c), while
  tiny-kernel's commits in one block. A SYN to a closed port is
  dropped, not answered by RST (a dial times out instead of being
  refused).
- **mini-5i:** a store into the text is done (each process has its
  own memory, so it is the program's alone; Plan 9's kernel traps
  it). machine/tests/plan9/text.c is the check, as on mini-9pi.
- **mini-chidb:** no DELETE (parsed, refused by Codegen) nor UPDATE,
  no journal: chidb's own scope (the twin rule), while TinyDatabase
  has delete and atomic statements.
- **mini-lynx:** no forms (CERN's Line Mode Browser had none, Lynx
  had; a search box is one). About 60-100 lines over browsers/html's
  Forms.
- **mini-netscape:** no text selection or copy; no script budget by
  default (a looping script stops its tab).
- **mini-pascal:** no pointers (Wirth's lists and trees; Pascal-S
  drops them too), sets, reals. **mini-scheme:** no `syntax-rules`.
  **mini-csc:** no `switch`, no definite assignment.

## Checked and present

Recorded so that the next survey knows the coverage. mini-cc's 5c
diagnostics (undeclared, incompatible types, prototypes, returns);
mini-asm's and mini-ld's errors; mini-acid's breakpoints, steps,
stacks, locals, source, with mini-where; mini-pascal's range checks;
mini-scheme's call/cc and tail calls; mini-forth's IMMEDIATE and
DOES>; mini-prolog's cut, catch, findall, assert; mini-datalog's
safety and stratification; mini-tiger's semantic checks. mini-9pi's
user addresses checked (Usermem), a fault's note ending the process
alone, notes, alarm, await, preemption, an nproc limit, a guard page,
copy-on-write; TCP's retransmission and close. Arm32's and Arm64's
undefined instructions and MMU checks, Arm64's levels; mini-httpd's
`..`; mini-curl's TLS checks. mini-rc's interrupts, `if not`, `switch`;
the utilities' errors and statuses, `cp` and `mv` on the same file;
mini-emacs's undo and prompts; mini-ed's `u`; mini-git's checksums and
corrupt objects; mini-mk. mini-rio's windows, hide, scroll, snarf;
mini-netscape's navigation, forms, cookies, bookmarks, tabs, guarded
pictures; mini-troff's requests, fill, justify, footnotes, tbl, pic,
its input languages; mini-files' delete confirmation and no overwrite;
mini-page.

Not examined: apps/maps, media, music, windows/desktop, smalltalk,
mini-dotnet's runtime and JIT, the teaching kernels (oberon, xv6
beyond Fs.mli, squeak, l4, singularity, dos).

## Order

The safety ones first: 1, 2, 3 (a kernel and an emulator that a
program can break). Then lost work: 5, 4. Then 6, 7.
