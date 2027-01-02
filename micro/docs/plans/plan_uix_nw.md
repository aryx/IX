# uIX.nw, one literate book for the whole of u-IX

The author (2026-12-26): "I would like to make a literate book about
u-IX the same I did for ~/principia but with a single book containing
the whole system instead of separate books", with "\part for really big
parts and inside some \chapter for each program and/or subsystem; we
would use syncweb to automatically synchronize the code."

`micro/docs/literate/uIX.nw` and `uIX_extra.nw` will hold all of u-IX's
code, and syncweb will keep them and the sources of `micro/` the same.

**Status: steps 1 to 4 are done (2026-12-26): every chapter is written,
and the book has all of `micro/`'s sources but the front ends for t-IX
and the web and the JITs. The author's two reviews (step 5) are
answered (2027-01-02), the second one of the whole book. Claude then
read the whole book against the code (2027-01-02), and corrected 86
places.**

## Decided

- The compiler comes before the kernel: the collector, the threads and
  the loader need the compiler's layouts of blocks and frames.
- The module headers stay in the `.ml` files. Their chunks go mostly in
  `uIX_extra.nw`, once the rest of the code has moved to its place in
  `uIX.nw`.
- `uIX_extra.nw` is for syncweb, and the PDF does not print it: 83 pages
  that say how the files are organized, and little else. `\allcodetrue`,
  after `\input{Config}` in `uIX.nw`, prints it (principia's flag).
- The text and the figures are "All rights reserved", as in principia's
  books, and the code is under the LGPL: `docs/latex/Copyright.tex`
  says both (2026-12-29).
- `make loc` skips syncweb's marks, `(*s: ... *)`, `(*e: ... *)` and
  `(*x: ... *)`, as principia's `docs/scripts/loc.py` does.
- The marks stay in the sources on u-IX's disk. The author: "let's not
  strip, but let's color them in a way that we don't see them much,
  maybe a light grey that is closer to white."

## The book

Two chapters come before the parts: the Introduction, and the Overview
(a tour of the system, u-ML, a click on `Utils.ls` traced through every
layer, the organization of the code).

- **I Foundations:** The Machine; The Core Library
- **II The Compiler:** Abstract Syntax Tree; Lexing; Parsing;
  Typechecking; Code Generation
- **III The Kernel:** Capabilities; Memory and Garbage Collection;
  Threads; Devices; Files; The Loader; The Toplevel; Booting
- **IV The User Interface:** Graphics; Documents; Text Views; Panes and
  Editing; The Desktop
- **V Networking:** IP, UDP and DNS; TCP; The Network Driver; The Web
- **VI Applications:** Shell and Utilities; Version Control;
  Calculator, Clock and Music; Office; Games
- **VII Beyond the Basics:** Advanced Topics (self-compilation, the
  JIT, u-IX on t-IX and on the web); Conclusion
- **Appendices:** Debugging and Tests; Profiling; Error Management; The Host's End
  of the Wire; Host Front Ends; Extra Code; Glossary; Indexes

## Step 1: make room for the marks

1. `scripts/stats/loc.py` drops the lines that match
   `^[ \t]*[/(]\*[sex]: ` before it counts anything. No space is allowed
   before the letter, unlike in principia's: three ordinary comments of
   ix would match. The detection of the header comment needs this too,
   since a mark becomes the first comment of a file. To check it, a
   marked copy of `micro/` must count the same lines as `micro/` does.
2. `editor/Syntax.ml` gets a new class, `'m'`, for a comment that opens with
   `(*s:`, `(*e:` or `(*x:`. This is the test that efuns uses for its
   own colour of the marks, DimGray.
3. `ui/TextView.ml` draws `'m'` in a new `light_grey` of
   `graphics/Graphics.ml`. The 8-bit pixels have no neutral light grey:
   `rgb 192 192 192` shows as 219,219,255, which is bluish, and
   `rgb 160 160 160` as 182,182,170, which is darker. The author chose
   the first, on screenshots of the two.
4. `.gitignore` gets `.md5sum_*`, as in principia, efuns and xix.

## Step 2: the tools of the book

5. `micro/docs/literate/mkfile` has the targets `pdf`, `sync` and
   `check`. What another book would share, t-IX's for example, is in
   `docs/latex/`: the rules (`mkcommon`) and the LaTeX styles, copied
   from principia so that nothing depends on `~/principia`. In
   `micro/docs/literate/`, with `bin/` in the PATH:
   `MKSHELL=mini-rc mini-mk pdf` (and `SYNCWEB=path` when syncweb is not
   in the PATH).
6. `check` is `tests/literate.sh micro uIX`. It makes the marked files again
   in an empty directory and compares them with those of `micro/`, so it
   asks no question, unlike a sync. It also reports a marked file that
   the book does not have. It is a job of `make test`, which says that it
   is skipped when syncweb is not installed.

A source is in the book from the day the book has a chunk of its name,
`<<micro/kernel/Mem.ml>>=`: there is no other list to keep. `uIX.nw` has
the parts and the chapters, still empty. The tools were tried on a copy
with the draft of the 68 files: `check` passes, fails on an edited file
and on a marked file missing from the book, `sync` brings an edit back
into the book, and `pdf` makes 323 pages in 10 seconds.

## Step 3: a pilot, Memory and Garbage Collection

7. The chapter covers `Mem` and `Heap`. The lpizer makes a first draft
   of the two files; then the chunks are put in reading order, the
   headers go in `uIX_extra.nw`, and the prose is written, up
   to the PDF. No paragraph has principia's `%claude:` tag (the
   author, 2026-12-27: "the default is that we assume you write all the
   content of the book"); `%pad:` would mark what the author wrote.
   The prose must stand alone: a header often refers to the `.mli` of
   its t-IX twin, which the reader of the book does not have.
8. `make test` is run. What holds line numbers or counts may have to be
   recorded again: with every file marked, the console's boot ran 2.5%
   more instructions, and `tests/speed.sh` allows 2%.
9. The author reviews the pilot (the size of the chunks, the tone, the
   amount of prose) before any other file gets marks.

The pilot is done. The author, on reading it: "this is the right
direction; good chunk names, good split, some ASCII diagram, some nice
overview". So the next chapters follow it:

- An overview comes first, with a diagram of the parts and one of who
  calls whom. A diagram also goes where a data structure or an algorithm
  needs one.
- The chunks are named as the lpizer does (`function [[Heap.copy]]`).
  Definitions of one line that belong together share a chunk
  (`functions [[Mem]] heap words`), and a long function is split
  (`[[Heap.collect()]] swap the halves`). Each part of an `init()` goes
  in the section of what it sets.
- The lpizer leaves out the `external`s, and the last `done` of a
  function that ends with a loop: both are put in the chunks by hand.
- The text refers to an entity by `[<Heap.copy()>]`, which is a link to
  its definition. The name has its module, because syncweb stops on a
  name that two modules define.
  The links are made from the index that `mini-analyze -index` prints of
  the sources. It replaces `syncweb_indexer`, which can only read the
  `.cmt` files of the OCaml that built it. Without an index, syncweb
  still finds a definition that has a chunk of its own name.

## Step 4: the rest

10. The Introduction and the Overview come first, to set the tone and
    to give the reader (and the reviewer) the map, and are revised at
    the end. Then the parts are written one at a time, from I to VII.
    The Overview's table of files is by hand, from the counts of
    `make loc`: update it at the end. A file gets its marks only
    when its part starts, so that the other sessions are disturbed as
    little as possible.
    A chapter also takes what is useful to its reader in `micro/docs/`
    (the author: "you can also repeat what is said in some of the
    micro/docs/ documents; those docs contain useful info that are
    worth putting in the book"): `layers.md` and `notes_lineage.md` for
    the Overview and the Introduction, `machine.md` and `notes_machine.md` for
    the Machine, `language.md` for the library and the compiler,
    `boot.md` for the boot, `ui.md` for the user interface.
11. What the lpizer leaves whole is split by hand: the groups of
    `let rec ... and ...` (`Expr`, `Types`, `Parser`), and long
    functions such as `Machine.step`.
12. A session that edits a marked file leaves the marks alone and runs
    `sync`. `micro/README.md` says so.

## Step 5: the author's review

The author reads the book and writes `%yoann:` lines in it, each one next
to the text it is about. Claude answers them one at a time. This can stop
and start again anywhere, in any session and on any machine, because the
file itself says where it is. To resume it, the author says "continue the
review of uIX.nw, Step 5 of plan_uix_nw.md".

For each note:

1. Take the first `%yoann:` of the file. `grep -n "%yoann" uIX.nw` gives
   those that remain.
2. Read the text around it, and check the facts that the answer needs
   (the code, a reference, a date) before writing them.
3. Change the text with the Edit tool, so that the author sees the
   change. Two notes about the same few lines can be done together.
4. Rename the tag to `%ydone:`, and keep the note as it was written and
   where it was: it is the trace of the review, and is not treated again.
   A request made in the chat gets a line too, `%ydone: (asked in the
   chat) ...`. What the reader does not need, such as how a number was
   counted, goes in a `%` comment under it.
5. Report in the chat: quote the new text, say what could not be
   verified, then say what the next note is and how it will be treated.
6. Wait. "good, next" accepts the change. Anything else is a correction to
   make first.

`tests/literate.sh micro uIX` runs after a change near the code, and the
PDF is built every few notes. The author's own lines (`%`, `\l`, `\t`,
`\n`, `%pad:`) and small edits of the text are kept. A commit is made only
when the author asks.

The first review (2026-12-29) had 30 notes, on the Introduction, the
Overview and Chapter 3, The Machine, up to its devices. All are answered.

The second review (2027-01-01 to 2027-01-02) had 138 notes, on the whole
book and on `uIX_extra.nw`. All are answered.
One of them asked for pointers to more advanced material: they are the last
paragraph of "What is missing" in eight chapters.

## Still open

- How much of the hosts' code goes in the book is for the author to
  confirm. `Peer` and the small Unix host are in it, whole; the JITs and
  the front ends for t-IX and the web are only described.
- `String.index_from` does not check its index, so a program can read the
  memory outside the string with it, and the chapter on the library says
  that no function without an underscore permits this.

## Appendix: the trial of syncweb (2026-12-26)

The trial was made on a copy of `micro/`'s 68 `.ml` files, without the
hosts, the JITs and the tests. The lpizer (`-lang ocaml`) made 1,246
chunks. The files that syncweb made from them (`-md5sum_in_auxfile
-less_marks -lang ocaml`) were the originals, all 68, once the marks
were removed; making them took about 3 seconds. An edit in `Calc.ml`
went back into the `.nw`. The marks added 2,492 lines (20%), which
`loc.py` counts as comments today. micro-ml compiled the marked files,
and u-IX booted from them.
