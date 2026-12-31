# Fundamental features missing from u-IX

The author (2026-12-05), on m-IX and t-IX: "we should avoid skipping
fundamental things for each program in m-ix and t-ix". Then, on
2026-12-22: "for tiny and mini we wrote a plan_xxx_fundamentals.md for
things that are pretty fundamental to have but were not implemented in
previous iteration. Maybe we can have one for u-IX too?"

u-IX removes whole layers on purpose, and `../layers.md` keeps that
account. A layer removed is not a gap. A gap is one of two things:
something u-IX says it has in a layer's place and that does not do the
job, or something a person needs from a program that u-IX does have.
The two earlier surveys are `docs/plans/done/plan_fundamentals.md`
(m-IX) and `tiny/docs/plans/done/plan_tiny_fundamentals.md` (t-IX).

**Status: under way (2026-12-31): gaps 1, 2, 5, 6, 7 and 9 to 11 are
fixed, and most of 8.** The survey was made by reading most of
`micro/` and by running probes on u-IX's console.
Each gap below says "run" when a probe showed it (the appendix has the
probes) and "read" when it comes from the code alone. A gap that was
only read is to be confirmed by a test before its fix. The numbers of
lines are guesses.

## Clearly fundamental

### The language and the toplevel

1. **A program written in u-IX cannot be loaded** (read). The toplevel
   takes expressions only (`let x = 3` is refused: run), and `Command`
   offers `run`, `value`, `answer` and `names`, but nothing that loads
   a module. To run a program typed in the editor, you add it to `init`
   and boot again. `../layers.md` says that a script is a u-ML file,
   and no command runs one. Oberon's users compile a module and run its
   commands in the same session.
   Fix: `Load.load` given to `Command` as its other functions are, and
   a command, say `Edit.load`, that loads the current pane's text and
   gives an error with its file and line. A module loaded a second time
   replaces the first for the phrases that come after, while the
   modules loaded before keep the old one, as Lisp's compiled callers
   may. About 20 lines.
   **Done (2026-12-22).** `Edit.load`, in the toolbar of a `.ml` file's
   pane, and `Utils.load` from a shell (`Load.again`). A module is
   not loaded again when another one's types are made of its own: that
   module would still give values of the old types, taken for the new.
   When a load fails, the module of before stays. Two limits are left:
   the errors that `Compile` finds (a record with fields missing) give
   the file without a line, and each load takes code, and a root when a
   toplevel name is not a function, that are never given back.
2. **(done)** **The toplevel stops working after some 216 phrases**
   (run). Each phrase added a range to the collector's roots, whose
   table has 256, the system's modules taking the first ones. After
   that every phrase, a click on `Edit.save` too, answered `exception
   Heap.Code_full` until a new boot. The author (2026-12-22): "seems
   less useful and less fundamental"; but the number fell as the system
   got more modules, 185 on 2026-12-31.
   Done (2026-12-31): `Load.run_checked` makes a module's globals roots
   only when one is not a function (`Compile.has_values`). A phrase is
   one function, whose closure is static, so it takes none. A phrase
   that hides a second definition (`1) let y = (ref [7]`) still does.
   Left: a phrase's code stays, since a pane or a thread may hold a
   closure of it. A short one takes 216 bytes, so the code area fills
   after some 43,000 phrases with 64 MiB, 1,600 with 7 MiB (computed
   from the space that 300 phrases took, not run to the end).
3. **The toplevel does not show most values** (run). A record, a
   variant, an array and a ref are all printed `<abstr>`. The toplevel
   is what u-IX has in place of a debugger, a profiler and a tracer
   ("values inspected from the toplevel", `../layers.md`), so it must
   show what a module holds.
   Fix: `Toplevel.show` walks these values too. It needs the order of a
   record's fields and a constructor's rank, which `Compile`'s tables
   have. It also needs a limit on depth and length, since a pane
   holds a whole text and values may be cyclic. A capability stays
   `<abstr>`. About 30 lines.
4. **An exception loses what it says** (run). `match 3 with 1 -> 2`
   answers `exception Match_failure`, without the file and the line.
   Decision 4 of `done/plan_micro_ix.md` dropped the check of a match's
   cases because the exception "names the file and line". The message
   of `Invalid_argument` is lost as well: only `Failure`'s is printed.
   Fix: with 3, the exception's arguments shown by their types. Alone,
   about 5 lines.

### The protection

u-IX has no MMU and no modes: its types are its only protection.

5. **(done)** **The types are not sound** (run). `let r : 'a list ref = ref []` is
   generalized, so `r` can be filled with ints and read as a list of
   strings. The probe then printed the machine's memory. OCaml does not
   generalize such a value (the value restriction).
   Fix: a toplevel value that is not a function or a constant may not
   have a type variable in its signature. This is a check in
   `Types.item`, with a program in `tests/errors/`. About 10 lines.
   Done (2026-12-22): `Types.check_value`, 29 lines with its comments,
   and `tests/errors/restriction.ml`. No module of u-IX had such a
   value.
6. **(done)** **The rules for capabilities do not hold on u-IX itself** (run). A
   phrase can call `Cap.boot ()`, `Mem.peek 0` and `magic_ 3`, and a
   module can declare an `external`. `kernel/analyze.dl` forbids all of
   this, but it runs on the host, on u-IX's own sources. It matters
   more once 1 is done, since a loaded module is then checked by
   micro-ml alone.
   Fix: micro-ml refuses, outside the kernel and the library, a name of
   `Stdlib` ending in `_`, the module `Mem`, `Cap.boot` and `external`.
   `resolve` has the place for it: it exempts `Stdlib` today. How a
   module is known to be the kernel's is to be decided. About 15 lines.
   Done for `Cap.boot` (2026-12-24), at run time: the author, "Cap.boot()
   should not be called twice! need do the dyn check otherwise defeat
   whole purpose of capability system". Cap keeps whether boot() was
   called (`booted_`, which no other module can name), and a second
   call fails; the image and the system each have a Cap of their own,
   so Boot calls the image's, Desktop or Console the system's, and a
   phrase's call comes after. 8 lines with the comment;
   `tests/shell/lines`' `Cap.boot ()` answers its Failure.
   The rest done the same day, the author: "we should probably limit
   the use of magic_ to a fixed set of files and then forbid it; maybe
   in analyze.dl or something". On the host, `kernel/analyze.dl`'s rule
   7 lets only the library and Toplevel, Thread and Boot use Stdlib's
   primitives that go around the types (`magic_` got a primitive of its
   own, `"magic"`, to be told from `ignore`'s); `tests/analyze/Evil.ml`
   breaks it. On u-IX, the kernel's question (how micro-ml knows a
   module is the kernel's) is answered by when it comes: what the boot
   loads is trusted, a phrase and a module loaded after (`Load.again`)
   are guarded (`Types.state`'s `guarded`), and `Types.resolve` refuses
   them `Mem` (but `Mem.size`, `hp` and `limit`, readings that the page
   `Machine.md` shows), Stdlib's names in `_`, and an `external` item.
   16 lines in Types, 2 in Load. `tests/shell/lines` ends with the
   three.
7. **(done)** **A block of more than 2^19 words is corrupted by a
   collection** (run). An array of 520,000 elements survives, and one of 530,000 has
   the length 1,578,576 afterwards. `Mem.peek` gives a header's low 30
   bits as a signed int, so the largest sizes come back negative and
   `Heap.copy` writes them back wrong. `../language.md` promises 20
   bits of size. For a string the limit is about 2 MB. A string of 3 MB
   came back whole in its probe, but its header is as wrong.
   Fix: either `Heap` reads the header without its sign, or
   `make_string_` and `Array.make` raise `Invalid_argument` past the
   limit, as OCaml does past `Sys.max_string_length`. A negative length
   should be refused there too: `String.length (String.make (-1) 'c')`
   is -1 today. About 5 lines.
   Done (2026-12-22; the author: "let's refuse them simply, if it does
   not prevent anything from working"): `Stdlib.make_string_` and
   `Array.make_` refuse both. u-IX's biggest block is its screen, 768 KB.
   A `Buffer` that doubles stops at the limit, so that a text of 1.1 MB
   still fits, and `Web` says why a page is too long. The collector is
   as it was.

### One mistake ends the system

`../layers.md` accepted that a command that loops forever hangs u-IX
"unless the machine gives a key to interrupt it". There is only one
program, so what is lost is every text not saved.

8. **(mostly done)** **Nothing stops a loop, and a runaway recursion or
   a full heap stops the machine** (run). `while true do () done` hangs.
   A recursion too
   deep ends micro-machine with "stack overflow", and a list that grows
   for ever ends it with "out of memory". t-IX's survey counted ^C among
   its clearly fundamental gaps.
   Fix: all three become an exception of the phrase that ran, which the
   toplevel already catches. For memory, `Heap.refill` raises an
   exception made in advance, once its collection is finished. For the
   stack and ^C, the machine jumps to an address the kernel gave it,
   where the exception is raised. This must wait while the collector
   runs (`busy`), and the overflow needs some stack left to run its
   handler. `../machine.md` says that the collector must not raise, so
   that rule is to be looked at first. About 40 lines, the machine's
   included.

   Done (2026-12-26, step 12 of `done/plan_classic_machine.md`): the loop
   and the recursion. The machine has a timer and traps, and
   `kernel/Trap.ml` makes them the exceptions `Trap.Too_long`, after 200
   million instructions (`Trap.slice`), and `Stack_overflow`.

   Then **a key that stops the command, ^C** (the same day), since the
   timer alone had two faults: one waited for the whole slice before a
   loop ended, some 5 seconds, and a long command that is right was cut
   at the same place. With `Trap.slice := 0`, no limit, ^C still works.
   It needed no new trap, which was the first idea here: the timer is set
   for a tick, a million instructions, and at each tick the handler asks
   the input whether ^C was typed (device 4's operation 5), so the JITs
   did not change, and the tests stay the same to the instruction. The
   three hosts answer it: the window's pipe, the page's keys between two
   frames, t-IX's keyboard 4 times a second. The tests: `screen/stop`,
   the page's (`MicroMachineWeb_test.py`), and `traps.sh`, whose work
   goes on right after ticks of 400 lengths. On the console alone
   (`make run`), ^C still ends micro-machine itself.

   Left: a full heap still stops the machine
   (`Heap.refill`).
9. **(done)** **An application's exception ends the window's loop**
   (run). `Desktop.typed`, `clicked` and `ticked` call a pane's
   application with nothing around it, and `Panes.draw` calls its
   `paint`. An exception there reaches the boot, which exits ("exception
   Exit at its start"). m-IX had the same gap in mini-netscape, where
   one bad page took down every tab.
   Done (2026-12-24; the author: "let's do 2 too"): `UI.guard` wraps
   each application (`Panes.open_app`) and each element of a text
   (`Texts.insert_element`). Once its update or its paint raises, it is
   given no event and not drawn again, and its box says the exception
   (`exn_name`, new in Stdlib). In its box and not the Log, because the
   box is where the click was, and ui/ has no way to the Log, which is
   Desktop's. 22 lines. The screen's `raise` scenario checks it: an
   application whose click raises `Exit`, then `1 + 2` clicked in the
   Launcher still answered.

### The editor and the panes

10. **No cut, copy or paste** (read). Text can be selected, and the
    selection can be run or given a style, but not deleted, copied or
    moved. `Edit.insert` inserts elements only.
    Fix: `Edit.cut`, `Edit.copy` and `Edit.paste` as commands, with the
    styles and the elements kept. Oberon also has mouse chords for them.
    About 25 lines.
    Done (2026-12-30), another way: the left button held selects, and
    the right button is a menu, as rio's, with Cut, Copy, Paste, Undo
    and Run (Run for the trackpad, where the middle button is awkward).
    Oberon's chords cannot be made on a trackpad. The test is the
    screen's `edit` scenario.
11. **No undo** (read). `Edit.ml` lists it as dropped. t-IX's survey put
    tiny-emacs' undo among its four fundamentals. It is cheap here: a
    text is an immutable string of characters, another of styles and a
    list of elements, so an undo keeps the three from before the edit.
    The memory it holds needs a bound. About 20 lines.
    Done (2026-12-30): `Texts.mark` and `Texts.undo`, 20 states a
    text; the keys typed since the last click are one step. No redo.
12. **Unsaved text is thrown away without a question** (read).
    `Panes.close` closes the pane whatever its text, and so does the
    end of the window. m-IX fixed the same in mini-office.
    Fix: the pane knows whether its text changed since it was opened
    or saved. A first `Panes.close` says so in the Log, and a second
    one closes. About 15 lines.
13. **Typing past the bottom of a pane leaves the caret out of sight**
    (read). `Desktop.typed` calls `TextView.reveal` after an arrow and after
    a shell's Return, but not after a character. About 2 lines.
14. **A pane cannot be made taller or moved** (read). The author on
    t-IX's windows (2026-11-18): "resizing a windows seems pretty
    fundamental feature of windowing system, moving windows too". In
    Oberon you drag a pane's title bar, which moves the border it
    shares with the pane above. That one gesture covers resizing.
    About 25 lines.
15. **No search in a text** (read). A file of 400 lines can only be
    scrolled. Fix: `Edit.find "word"` moves the caret of the current
    pane to the next match and reveals it. About 15 lines.

### Version control

16. **Removing a snapshot breaks the ones after it** (run). `Vcs.count`
    is the number of files in `vcs/`, and a snapshot refers to the one
    before it. After `rm vcs/1`, the next `Vcs.commit` and the reading
    of the later snapshots that refer to it raise `Not_found`. Removing
    the last snapshot is harmless.
    Fix: at least, `Utils.rm` refuses a name in `vcs/`. About 3 lines.

## Debatable

- **The check that a `match` covers every case.** The author left it
  out on 2026-12-08 (decision 4), three days after calling it a
  "fundamental part of having ADTs" for mini-ml. tiny-ml makes the check
  for u-IX's own sources, on the host. A program written on u-IX (gap
  1) has no such check. About 150 lines.
- **(done)** **A thread's stack that overflows into the next one** was
  not caught. Since 2026-12-26 each stack has a floor that the machine
  checks, and the thread ends by `Stack_overflow` (gap 8).
- **The shell:** no redirection (`Files.write` in a phrase does it), no
  quotes and no history.
- **The utilities:** no `mv`, and `ls` does not give a file's size.
- **The file system:** a file written again may go over its old bytes
  before the directory is saved, so a machine stopped in between can
  lose both versions. `kernel/Files.ml` lists this as dropped. Placing
  the new bytes elsewhere when there is room would be enough for the
  file's bytes.
- **Scrolling:** by the arrows and the wheel only, with no page down and
  no sign of where one is in the text.
- **Pictures in web pages**, Wikipedia's for example. Html drops a
  page's pictures today. The author (2026-12-24) raised it, then added
  that "it's also nice to have a minimal system focused on text only,
  with distracting pictures out of the way", and asked to keep the idea
  for later. A way that keeps outside formats out of u-IX: the host's
  Peer, which already fetches https pages for u-IX as a proxy, would
  turn each JPEG, PNG or GIF it fetches into PPM, a header and the raw
  pixels, which the hosts already write for the tests. u-IX would read
  PPM only, map its colours to the screen's 256, and show a picture as
  an element in the page, as the calculator is. Decoding JPEG or PNG
  in u-IX itself would cost thousands of lines. About 40 lines in
  u-IX (the element, and Html keeping an img's src), plus the
  conversion in the hosts, which is outside the budget but must exist
  on unix, tix and the web page alike: the web page could let the
  browser decode, with a canvas. notes_micro_spirit.md would then list
  PPM as an exception to "no outside formats".

## Small bugs found on the way

- `int_of_string "99999999999"` gives 142010367 where OCaml fails (run).
- `536870911 + 1` is printed `-`, since `string_of_int` does not handle
  the smallest int (run).
- `let f ((x, x) : int * int)` is accepted, and OCaml refuses it (run).
- `Web.load_`'s thread catches only `Failure` and, since gap 7,
  `Invalid_argument`, so another exception leaves the pane at
  "fetching ..." (read).
- `Net.read` gives "" for a connection reset, as for one closed, so
  `Http.fetch` takes a page cut short for a whole one (read).
- `Calc` wraps around past 30 bits where t-IX's calc says "error"; its
  header says so.

## Order

1. The wrong results first, as they are short: 5, 7 and 16.
2. Then losing work: 8, 9, 12 and 13.
3. Then writing programs on u-IX: 1, with 6, 3 and 4.
4. Then the editor and the panes: 10, 11, 14 and 15.

Each fix comes with its test in `micro/tests/` and its own commit.

## Decisions

- **F1. The budget.** `scripts/stats/loc.py -u` counts 8,487 lines on
  2026-12-22, for a budget of 7,800. Part of the difference is the way
  of counting, which changed on 2026-12-21. The guesses above add up to
  about 250 lines. Either the budget is raised, or "Candidate cuts" in
  `done/plan_micro_ix.md` is opened again. Which count the budget refers to
  should be settled first.
- **F2. The ways around the types** (gap 6). Are they refused in a
  phrase as well as in a loaded module? Refusing both is simpler. But a
  phrase already holds every capability, and `Mem.peek` in a phrase is
  useful to look at the machine.
- **F3. The check of a match's cases:** does decision 4 stand once
  programs can be written and loaded on u-IX?

## Appendix: the probes

The console's probes were lines given to u-IX after its system's files:

    . micro/host.sh
    boot_image $D/boot.img
    { system_input Console; cat probe; } |
      $MM -m 64 -d $D/disk $D/boot.img

with D a directory of one's own and a new disk for each probe.

| gap | lines typed | answer |
|---|---|---|
| 1 | `let x = 3` | `in expected, at )` |
| 2 | `1 + 0`, `2 + 0`... 300 times | from the 217th, `exception Heap.Code_full` |
| 3 | `Texts.create "abc"`; `Array.of_list [1; 2]`; `let r = ref [] in (r := [1]; r)` | `<abstr>` for each |
| 4 | `match 3 with 1 -> 2`; `invalid_arg "hello"` | `exception Match_failure`; `exception Invalid_argument` |
| 6 | `Cap.boot ()`; `Mem.peek 0`; `magic_ 3 + 1` | a `Cap.t`; an int; 4 (since fixed: a Failure; `Mem.peek is the kernel's`; `Stdlib.magic_ is the kernel's`) |
| 7 | `let s = Array.make 530000 7 in let r = ref 0 in (for i = 1 to 40 do r := !r + String.length (String.make 1000000 'b') done; (Array.length s, s.(9)))` | `(1578576, 7)`; with 520000, the right length |
| 8 | `while true do () done` | none in 10 s |
| 8 | `let rec f n = if n = 0 then 0 else 1 + f (n - 1) in f 100000000`, inside a larger phrase | `stack overflow`, exit 3 |
| 8 | `let rec f l = f (String.make 1000 (Char.chr 65) :: l) in f []` | `out of memory`, exit 3 |
| 16 | `Vcs.commit "one"`, "two", "three", then `rm vcs/1`, `Vcs.commit "four"`, `Vcs.log` | `exception Not_found` for each of the last two |

For gap 5, this module compiled by the host's micro-ml with `-L
micro/lib`, then run:

    let r : 'a list ref = ref []
    let () = r := [ 1 ]
    let s : string list = !r
    let () = print_string (List.hd s)
