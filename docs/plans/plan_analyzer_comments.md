# Plan: a comment checker, mini-analyze -comments (`analyzers/`)

The author (2026-12-02), on TinyArchiver.mli's "(TinyLibExecutable's
to_archive)": "I would rather start to write it as
TinyLibExecutable.to_archive() like I do in xix I think, so we also know
it's a function, and potentially we can also sanity check the comment is
still valid because the function actually exist". Then: "I wonder if it's
something we could also do in 'make check' ? the datalog fact extractor
extract annotations, maybe it could extract some of those kind of comment
bits?", "it's the start of a comment checker", "maybe a mini-analyzer
-comment? like -dead, -caps, etc.", and "let's do the other checks you
proposed about [archive caps file] and so on".

**Status: steps 1 to 5 done (2026-12-02): -comments with its checks,
recorded for tiny (none) and ix (7), in make check and make test; the
stale comments it found fixed (step 4); the
next checks below.**

## Why

A comment names code: a function, an interface, the arguments in a
`.mli`'s header. A rename or a move leaves the comment behind, and
nothing says so: the compiler skips comments, and a reader trusts them.
The checks turn what a comment says into facts and compare them with the
code's, as `-dead` and `-caps` do with the code's own facts. On the first
run over ix (1474 `.ml` files and their `.mli`s, a second), 4 of the 15
reports were comments the code had left behind:

- `games/fps/quake/render/Alias.mli`: `[draw v m model origin yaw frame
  skin light]`, 8 arguments, over a `val draw` of 7;
- `languages/smalltalk/graphics/St_bitblt.mli`: `[blit ~dest ~source
  ~halftone ...]`, 9 labels, over a `val blit` that takes a record;
- `lib_playground/apis/Multiplayer.mli`: `val granted` written between
  `update_state`'s header and its val;
- `browsers/javascript/values/Mini_opti.mli`: "See Mdct.mli", a unit no
  directory has.

Fixed in step 4 (the author: "fix the four stale comments it found").

## Step 1: three checks (done)

`mini-analyze -comments` (`Analyze_one.comments`): the program's files'
comments, the units they name looked up, `datalog/comments.dl`'s rules,
`Comments_report`'s lines. It reads no code's facts: no typing, no
points-to, so a program's run is a fraction of a second, and tiny's 37
programs merged 1.8 s. A build's run reads every unit the program links,
its libraries' too.

- **`Module.f()`**: a name with its parentheses glued is a function, a
  reference; `f ()` with a space is code quoted, left alone. The unit is
  looked up where the compiler would: beside the comment's file, then the
  program's directories, its library's. Its names: its `.mli`'s vals (a
  module's inside as `M.Sub.f`), or its `.ml`'s toplevel lets when it has
  no `.mli`; the comment's own unit's private names too. Reported: a name
  not there (`wrong_ref`), a unit not found (`no_unit`). Only qualified
  names: a bare `f()` is as often C's (Plan 9's `alloc()`) or another
  language's.
- **`See X.mli`** (1216 in ix): X has an interface (`no_interface`).
- **A `.mli`'s header**, `[archive caps files]: ...` (1839 in ix): a
  comment after a blank line, over vals up to the next blank line (one
  comment for a group: KIO's `[pause p line]` over `traced`, `pause` and
  `stop`). Its name must be one of those vals (`header_name`), and it
  gives no more arguments than the val's arrows (`header_args`; fewer is
  a function returned). Not headers: a comment right under a val (that
  val's doc, OCaml's stdlib's way: lib_core's List.mli), a name alone
  (`[m]` is a variable as often), an operator's. A quoted or parenthesized
  argument is one: `[command t "UID SEARCH ALL"]`, `[f (a, b)]`.

The scanner is the analyzer's (`Comment_facts.scan`), not mini-ml's
lexer: the lexer reads a comment's text as one token (its `opti:`, 17% of
a compile's instructions), and a name inside it never starts one.

What the first run said that is not a stale comment, recorded:
JavaScript's `Math.random()`, `Promise.resolve()`, `Date.now()` (ix has a
`Date`), Java's `Expr.getParent()`; a header describing a callback,
`[f keys base]` over Index's `iter`, `[give after packet]` over
TinyMachinePeer's `create` (a header since, `[create ~give ~said ...]`,
the callbacks under it: tiny's recording empty, the author: "so make
check in tiny/ returns 0 issue for the -comments analysis").

Checked: `analyzers/tests/comments/kinds` (each report and what is left
alone: strings, chars, nested comments, the stdlib's doc under its val, a
group, a quoted argument), FACTS.md's section, `check.sh tiny -comments
-check` against `tiny/tests/checks/comments.txt`.

## Step 2: in make test, ix recorded (done)

- `tests/checks/comments.txt` from a full `_mk/7` (make check's check-mix), 9
  lines, their notes the triage above;
- make test's jobs, tiny's beside its `-caps`, m-ix's on make test's part
  of ix: a second each, on any OCaml (no linking's semantics, unlike
  `-dead`).

## Step 3: types, fields, and () a function (done)

`M.t#` a type, `M.t#x` a record's field, each a symbol as SCIP's (below),
compared with the unit's own symbols as strings, the rules unchanged:
`declared` holds them all. And `M.f()` must name a function
(`not_function`): a val whose type has an arrow, a let bound to a `fun`
(the author: "I like a M.f() when the value is a function"). First use:
TinyArchiver.mli's "(TinyLibExecutable.archive# says more)". A `#` name
of a unit not found is not reported: a URL's anchor has its shape
(Browser_url.mli's `Help.html#people`).

## Step 4: the four fixed, a unit anywhere in the tree (done)

- Alias.mli: `[draw v m origin yaw frame skin light]`, `model` gone, as
  `draw_pitched`'s header has it;
- St_bitblt.mli: `[blit ~simple c (x0, y0, x1, y1)]`, the copy a record;
- Multiplayer.mli: `granted` its own header, `update_state`'s over it;
- Mini_opti.mli: the cosine transform is `Vorbis.dct4`, beside
  `dct4_simple` (no `Mdct`, no `dct4_opti`: the names before the code
  came to ix), "See Vorbis.mli".

Mini_opti's `See Vorbis.mli` and Multiplayer's `Transport.connect()`
were then said not found: their program's search (its directories, its
library's) does not reach them. A comment may name a unit its program
does not link, so a unit the search misses is looked up anywhere in the
project, an index of its `.mli`s and `.ml`s made once a run, at the first
miss (a 0.1 s walk of ix's tree). A name of two units (two `Opti.ml`) is
the first found's. Since then JavaScript's `Date.now()` finds ix's
`Date`, a line recorded as "is not in utilities/time/Date.ml". The
project is the first directory with a dune-project above one of the
files, not above the first file: make test's build links generated
units from /tmp.

## Step 5: tiny/'s "Module's f" converted (done)

The author: "convert the old "Module's f" comments in tiny/ to M.f()",
"(and hopefully the -comments analysis can find bad comments!)".

The candidates, a capital name, 's and a word (437 in tiny/, 353
distinct, and 33 of the `X.ml's f` form), were given to -comments as
`X.f()` and `X.t#` in a scratch file: those it did not report are a
function or a type of a unit there, the rest prose ("OCaml's module",
"Newton's method"). 47 references converted, read one by one: the
toolkits' run(), run_canvas(), mouse(), key(), the compilers'
TinyLibMachine.assemble(), user/'s wrappers' X.main(), private ones
(KCalls.with_room(), KScheduler.next(), Machine.lab()), two types
(In_channel.t#, TinyMachinePeer.relay#). Left as they were: a list of
several of a module's functions (tests/TinyLibCore_tests' "List's find,
find_map, rev_append, ..."), prose that reads as a name ("TinyOffice's
text box", "Unix's close-on-exec", "KCalls's bounce buffer"), a value
not a function (TinyLibSystem's private_fds, a ref), and a path where a
bare name would find another unit (TinyML.ml's "TinyC/Lower.ml's
label").

What the check found, in the conversion itself:
- `Printf.sprintf()` in TinyML/Formats.ml: in tiny/ it is no function,
  tiny-ml expands the call, TinyLibCore's Printf has only what the
  expansion calls (hex, quoted, pad): left as prose.
- Two units of one name, TinyC/Machine and TinyML/Machine: the lookups
  were cached by the unit's name, the first comment's answer every
  other's, and its names were one set for all. Now a unit is looked up
  from each comment's directory (`unit_found(F, U, I)`), its names are
  its file's (`declared(I, R)`); tests/comments/twins.
- A private function of another unit (KCalls.with_room() named from
  KMemory) was reported: a unit's names are its .mli's and its .ml's
  since (own_name gone, the own unit's the same way).

## Next: the names a comment may give

A name's shape says its kind, as SCIP's descriptors do (Sourcegraph's
code intelligence format: `ns/`, `Type#`, `term.`, `method().`), with
OCaml's own syntax where it has one: `()` for a function, which OCaml
does not mark, and `#` for a type and its fields, SCIP's. OCaml writes
`#` only for objects (`obj#meth`), which neither mini-ml nor tiny-ml has
(the author: "tiny-ml does not use objects, nor mini-ml"), and never
after a name: `M.t#` is not code. The author: "wonder if '#' is the right
suffix", "or maybe it is good for types", "so maybe we can reuse this
symbol suffix to indicate a type, like TinyLibExecutable.archive#".

| entity | written | the checker |
|---|---|---|
| function | `M.f()` | a val with an arrow (done, step 3) |
| type | `M.t#` | a type M declares (done, step 3) |
| record field | `M.t#field` | a field of M's record type t (done, step 3) |
| value | `M.x` | a val (or, unmarked, a type) |
| constructor, exception, module | `M.Leaf`, `M.Sub` | one of them |
| labeled argument | `M.f ~label` | f's type has the label |
| file | `X.mli`, `dir/x.c` | it exists (`See X.mli` is the first) |

Considered, not adopted: `M.v[]` for a container (the author: "and even
maybe M.v[] if it's a list or container?"). A container is its type's
business, one look at the `.mli` away, of many kinds (list, array,
Hashtbl.t, Queue.t, a ref) the checker would have to list, and `[]` is
already the empty list and the `[x]` of a header. If a mark more pays,
mutable global state (a toplevel table or ref) would be the one.

Alternatives to the syntax: odoc's `{!M.f}`, `{!type:M.t}`,
`{!field:M.t.x}` (OCaml's, links when rendered; heavy in plain text, and
ix does not run odoc); kind words, "the type M.t" (plain English, but the
check depends on the wording, and a field reads badly); Rust's
`` [`M::f()`] ``; Emacs Lisp's and Haddock's quotes (a name, not its
kind). The symbols kept: short, checkable wherever a sentence puts them.

Without `()`, a capitalized path followed by a lowercase name is a
reference too, but prose has many (`Unix.fork` in a sentence): the first
run will say how many are wrong for how many right before it is kept.

## Next: other checks

- A header's arguments against the val's labels: `[f ~dest x]` and a
  `dest:` in the type.
- An `.ml`'s own headers over its private lets (arity by `fun` and
  parameters, not arrows).
- A bare `f()` in a comment of an `.ml`, checked against the unit's own
  names only.
- C's comments (`runtime.c`'s `see foo()`), by mini-cc's front end's
  names.
- The old form, "Module's f", rewritten as `Module.f()` where a file is
  touched (not a sweep, unless asked).
