# Notes on tidying a module

From 2026-12-01 to 2026-12-04 the author and Claude Code went through
tiny/'s modules one at a time: TinyArchiver, TinyAssembler, TinyLinker, TinyCPU,
TinyLibExecutable, TinyLibMachine, TinyShell, TinyBuildSystem,
TinyLibSystem and TinyUtilities. No feature was added and every
program kept its behavior; what changed is how easily the module
reads. The author: "in the last week we've been "tidy up" code. Add a
story in .mli, use Fpath.t, better types, etc. lots of little things.
Let's write down this process in a document". This note is that
process, so that the next module (TinyDatabase, TinyEditorLine,
TinyEditorScreen, TinyDebugger, TinyTroff, or one of m-ix's) is tidied
the same way. TinyVCS followed, on 2026-12-05 and 2026-12-06; section 10
says where the pass stands.

## 1. The order of a pass

1. **The .mli first.** It is the module's story, so it decides what
   the .ml must show. Read it as someone who does not know the
   program would, and fix what they would stumble on.
2. **Then the .ml**, read in the order of the .mli. Most of a pass is
   there: types, the shape of long functions, sections, comments.
3. **Then the implementations**, when a .mli has several (TinyLibSystem
   has unix/, tinykernel/ and sdl/), one commit each.
4. **Last, a split**, only when the module is past the limit (section
   6): its own commit, which only moves code.

The author reads each step and asks for the next. A remark ("maybe we
should say it's a DFS", "graph() is too long") becomes the next small
change, checked and committed alone.

## 2. The .mli tells the story

The header comment is the module's tutorial (docs/tags.md says where
it goes and what is in it):

- what the program is, in a sentence, then the idea that makes it
  small, with a diagram worked on a small example (TinyUtilities'
  each_input(), TinyBuildSystem's parse, graph and build);
- the tiny/ labels: twin: (m-ix's version, and what remains when
  compatibility is dropped), kept:, dropped: (as lists when they are
  lists), twist:, archi:, context:, exercises:;
- the history and the other systems where they teach (BusyBox for
  tiny-utils, select() for TinyLibSystem.ready()).

A paragraph is kept only for what a reader needs and the code does
not say already. TinyUtilities' paragraph on principia's directories
and on why ln, ps and data2s are ours was one sentence of twin: once
the .ml's comments were read.

The .mli exports the program's steps on purpose: parse(), order() and
build() for TinyBuildSystem, the table of utilities for TinyUtilities,
the passes for tiny-ld. A val follows the order of the story, and
each has a comment unless its name and type say it all. An
implementation's .ml follows the .mli's order.

## 3. Types that say it

- **Fpath.t for a path**, not string, and Exit.t for an exit, as
  plan_tiny_types.md did for the signatures; the string is made by
  !! only where it is printed or given to the system (tiny-as's
  paths, TinyBuildSystem's store keyed by Fpath.t).
- **A variant or an option over a sentinel** and its comment: split_of()
  in TinyBuildSystem, a label type in TinyLibExecutable.
- **A type of its own for a thing that has a name**: Common.blob for a
  file's raw bytes, an archive for tiny-ar, a program of numbered
  lines for tiny-as, a date for tiny-orrery.
- **Annotations** on a parameter and a result whose name does not say
  the type; OCaml's disambiguation then finds the fields without
  qualifiers.
- A function's arguments as a record when there are many of one type
  (run()'s options in TinyBuildSystem), labels only for an unclear
  bool.

## 4. The shape of the code

- **No nested functions sharing locals.** Many functions nested in a
  long one, sharing its locals, are globals in disguise. Make the
  locals a record and the functions top-level, each taking it:
  TinyBuildSystem's reading, graphing and building (variables r, g,
  b), each record's comment opening "What parse() works with". The
  records are named alike, after their step.
- **A long function split** into top-level functions with names, which
  also takes the deep nesting out (TinyBuildSystem's graph() into
  along(), makeable(), by_pattern(), node_of()). Ask afterwards
  whether the code is clearer, not only shorter.
- **A short function used once is inlined** (TinyShell's said() and
  failed(), TinyBuildSystem's start()).
- **Sections**: a `(*****)` banner per part, in the order of the story
  (Types, Helpers, the steps, the driver, the entry point), and
  `(*-----*)` subsections when a part is long; a subsection holds
  what belongs together by what it does (TinyBuildSystem's "a line's
  kind and parts" and "reading the lines").
- **Names consistent across the module**: parse() for what parses,
  parse_line() for a line, the same word for the same thing (state
  became building beside reading and graphing).
- **A global is fine for a side feature** (a -v flag) when threading
  it would clutter the main path.
- **tiny-ml's extensions where they read better.** tiny-ml has
  mini-ml's mlpp extensions (TinyML/Pp.mli lists them), and a tidy may
  use them (the author, 2026-12-05: "as part of the tidy process
  document, we can add the possible use of those extensions in tiny/
  code"):
  - `[%s "prefix" ^ rest]` in a match's pattern, for a
    String.index_opt or a String_.cut and the String.subs after it. A
    name ends at the first occurrence of the literal after it, and
    `(n : int)` reads a number. 38a38d64 did this in mini-git, and the
    lines it changed lost 41% of their characters.
  - `type t = [%mli]` for a type of more than one line whose
    definition is the same in the .mli, so that it is written once.
  - Two more are being added to tiny-ml (the author, 2026-12-05: "we're
    in the process of adding let* to tiny-ml and a [%view ] extension,
    so let's add that also to the tidy process document"). `let*`,
    Common's Option.bind: `let* x = find a in` for a chain of
    `match ... with None -> None | Some x -> ...`, each step a line.
    `[%view f a (p)]`: the pattern p on `f a v`, v being the value
    matched, for a `match f x with` whose clauses only take apart the
    result and otherwise fall through to the outer match (a
    Hashtbl.find_opt, an int_of_string_opt). f is called once, in the
    clause's guard, which keeps its result in a cell of the match for
    the body (a guard cannot give its names to the body). Still, a
    guard runs while the match tries its clauses, so f should be cheap
    and without effect.
    plan_ml_features.md (section 8) is the design.
  - tiny-ml and mini-ml read them as they are, but dune needs mlpp in
    the program's stanza: `(preprocess (action (run %{bin:mini-ml} -pp
    %{input-file})))` and `(preprocessor_deps (source_tree .))`, as in
    builder/dune. A stanza that already runs ppx_deriving (TinyShell's,
    TinyLibMachine's) needs `per_module` to run both. mini-analyze
    reads a tiny/ file through mlpp when it has `[%s ` or `[%mli]`
    (Ml_front.parsed(), since TinyVCS's pilot).
- **Every failure the same way.** A library raises Failure with a
  message the user can read (TinyLibSystem unix/'s reason()), not the
  host's exception.

## 5. What is shared

A helper written twice in several modules goes in Common, as a nested
module (Common.String_.cut, Common.List_.split_on), in both lib_core
and tiny/TinyLibCore, and every user is changed in the same commit.
About 20 lines saved in one module is not a reason to share.

## 6. Splitting a module

A module aims at under 700 lines. In tiny/, one small file holding the
whole program is the spirit, as opposed to m-ix's programs, so a
program stays one file up to the hard limit of 1,000 lines, comments
included. TinyUtilities.ml, at 1,016, was kept whole (the author,
2026-12-05: "let's still keep it that way for now; as we tidy up this
file maybe things will improve"), and tidying brought it to 1,000.
Past the limit the program is split: tiny/TinyXxx/TinyXxx.ml beside its
parts, a part per section. The split touches the dune file, the
Buildfile (TinyOffice/'s rule and depend line are the pattern), .depend,
the image's /src and the codemaps, so it is a commit of its own that
only moves code, after the pass in place. tiny-ml exports every
top-level name whatever the .mli says: after a split, check that no part
hides a name another part also defines.

Before a split, a program a little past the limit can often come back
under it by removing what it says twice. On 2026-12-07 TinyShell
(1,016 lines by `make loc`), TinyUtilities (1,040) and TinyVCS (1,036)
came back to 998, 997 and 999 this way, with no feature lost, and the
author found the code clearer, not only shorter ("I like for instance
this then_ helper in TinyShell"). What worked:

- **A condition written several times becomes a named helper.**
  TinyShell's lexer tested "the character after this one is c" three
  times, each over two lines; then_ lx c says it once, and each use
  fits in its clause's guard.
- **Two clauses that differ by one thing become one function with that
  thing as a parameter.** run() and child() each built a simple
  command's words, logged them and ran them, one Waited and one
  In_place; simple() takes the exec_mode.
- **A type or a comment the .mli already has** is written once:
  `type caps = [%mli]`, and the .ml's comment above a function that
  the .mli explains is dropped, or cut to what the .mli does not say.
- **An existing helper defined too late is moved up**, rather than
  its body written again before it (TinyVCS's tree_of_commit(), which
  snapshot() and clean() now use).
- **Index loops over a string become list operations** when the
  input is already whole: tail's last lines by String.split_on_char
  and List.filteri (10 lines for 22), mkdir -p by a recursion on
  Filename.dirname (each parent made first, up to one that exists),
  TinyVCS's headers by one `[%s h ^ "\n\n" ^ r]`. Check the corner
  cases against the old code: the empty text, no final newline, a
  count of 0.
- **A chain of ifs over names becomes a table**: test's -eq ... -le
  as an association list of the operators, matched by
  `[%view comparison (Some cmp)]`. Use List.assoc_opt, not a
  List.mem_assoc guard before List.assoc: `mini-analyze -exn` cannot
  see the guard and reports Not_found escaping.
- **Compare values, not their hashes made again**: TinyVCS's clean()
  compares the work tree's entries with the tip's, instead of putting
  an empty tree to get a hash.

What is not cut: a usage string, which every program has (the author
kept TinyVCS's: "to be consistent with the other files"), the -h help,
and opti: and old: comments.

## 7. Comments

- Plain sentences with verbs, not the clipped style ("the lines that
  match; -v: that do not" became "grep prints the lines that match.
  -v prints those that do not"). A utility's or a function's comment
  starts with its name when that reads well.
- f() for a function mentioned alone, M.f() in another module, M.t#
  for a type, M.t#x for a field; `-comments` checks them. When the
  comment explains the parameters, `[f a b]` names them ("[fold caps
  path f] calls f with...").
- A module aliased in the code (TSys) is named by its real name
  (TinyLibSystem) in a comment, and by its name, not its path.
- `old:` comments are kept: they say what the code was.
- 80 columns at most, printed text included: a usage too long for
  the console prints on two lines.
- A usage string, -h, replaces a header's usage comment, not a copy
  of it.

## 8. Checking

A tidy must not change behavior, so each step is checked against
what the program did before, not only that it still builds:

- **The definitions** compared with HEAD's when code moves, and
  `sh scripts/comments_only.sh HEAD file` ("same") when only comments
  changed.
- **The outputs**: the old binary saved in the scratchpad before the
  pass, its output compared with the new one on the cases the change
  touches (ps, sleep, -h for TinyUtilities), and the program's own
  test (tiny/tests/TinyUtilities_test.sh: 187 cases).
- **The three compilers**: dune, tiny-ml (`make -C tiny check` builds
  tiny-kernel's programs with it), mini-ml (`make all`).
- **The analyses**: `analyzers/datalog/tests/check.sh tiny -caps`
  (-exn, -bugs, -dead) and `ix -caps`; only the edited file's lines of
  the recordings are updated. A report that goes away is a line
  deleted. A false report is a sign the change hid something from the
  analysis: replacing TinyLibSystem.fd_stderr() by a constant gave 52
  "may not need Cap.stderr".
- **make test** before each commit, and `make self-quick-tix` when a
  t-IX program of the toolchain changes.
- The .codemapconfig files are left alone: now and then a codemap pass
  of its own brings their comments and digests up to date. A change
  to a program's architecture (a split, files moved, a new part) is
  the exception: its .codemapconfig is updated with it.

## 9. Commits

One commit per change, by pathspec (other sessions share the tree),
when the author says "commit". The message: a short title, the
author's words that asked for it, what changed and why, then
"Checked:" with what ran. A file the author edits meanwhile is left
out of the commit and left alone.

## 10. Where the pass stands

As of 2026-12-27:
- Tidied: the modules of the introduction, then TinyVCS. TinyShell,
  TinyUtilities and TinyVCS, past 1,000 lines after later changes,
  came back under it (section 6).
  The tidied programs also use [%s], [%view] and let* where these
  read better (TinyVCS, TinyAssembler, TinyLinker, TinyBuildSystem,
  TinyUtilities, TinyShell).
- TinyVCS is finished (2026-12-27): matches() (Myers' diff) explains v
  and its diagonals with a worked example, and log() matches its sorted
  list where it took List.hd and List.tl. Two things stay as they are:
  odate in TinyVCS.op#, because commit# has a date field, and the nested
  functions of checkout(), snapshot() and unified(), which share only a
  few locals. Its header said that undo sets head back, when undo
  records an operation: a header is to be checked against a run.
- TinyUtilities and TinyLibRegex are finished (2026-12-27): their
  comments are sentences, and the header's limit of eight processes was
  old, the kernel has sixteen.
- Waiting for [@@deriving show] to move to mlpp (Derive.ml): TinyShell's
  assignment and TinyLibExecutable's [%s] sites, because a stanza
  allows only one preprocessor per module.
- Skipped as not worth it: TinyLibSystem's [%s] sites (a stanza for
  little gain), and let* in sdl (Common is not open there).
- Next modules: TinyEditorLine or TinyDatabase.

## 11. In micro/ (a pilot, Calc, 2026-12-19)

The author (2026-12-19): "I would like to tidy up now micro/ but things
are different there: no .mli, size constraint is even stronger, so we
probably need to adapt it". u-IX is over its budget (7,867 lines for
7,500), and u-ML has no interfaces, so the pass changes as follows.
apps/Calc.ml, beside TinyAppCalculator, was the pilot.

- **The header comment is the .mli,** and it does not count in the
  budget (`make loc`). But a micro/ module is mostly its t-IX twin with
  parts dropped, so the header says only what the twin's .mli does
  not: what the program is, its usage phrase (`Calc.view env`), what
  is u-IX's own (Calc's element() and Panes.open_app()), and
  dropped:. It refers the reader to the twin's .mli for the rest: the
  model, the worked example, the history, the exercises. dropped: also
  lists the twin's behaviors that differ (12 * + gives 144 in Calc,
  where calc replaces the operator). twist: is only for a whole layer
  dropped (the author, 2026-12-19: "we can use a twist: maybe when we
  drop whole layers (which is also documented somewhere, but does not
  hurt to repeat in the relevant micro .ml file)"), not to repeat the
  twin's.
- **The body grows only for sections and what the code cannot say.**
  Every line counts, comments included. A tidy step is taken when it
  costs no line, or pays for itself in the same file; the exceptions
  are a section's title and a comment that says what the code cannot
  (Vcs: snapshot n is vcs/n, from 1, so count() is the last's number).
- **Sections in every module**, even a short one (the author: "should
  we add some sectioning comments for Calc.ml, Snake.ml, and
  Utils.ml?"). A banner's two rule lines are not counted (`loc.py`'s
  rules(), since 2026-12-19, in m-IX and t-IX too), so a section costs
  its title and a blank line. An application has its model, then its
  viewer (Calc, Snake); a module of commands groups them by the
  capability they take, as their types in `ls /bin` show (Utils: files,
  filters on text, the network, the clock); otherwise by the steps
  (Shell: words and paths, the directories, a pipe made a phrase,
  running a line; Vcs and Web: the data, then the commands).
- **Types that say it, at no cost**: an option over a sentinel (Calc's
  op, ' ' for none), the twin's name for the same thing (kept, not
  acc). u-ML has no record patterns, no `[%s]`, `[%view]` or `let*`
  (docs/language.md), so section 4's extensions do not apply.
- **No .mli to hide a name.** A value nothing names is removed (Calc's
  shown(), Snake's score()). A short function used once is inlined
  (create()). A name in `_` is for capabilities and a module's state
  (language.md, rule 8), and for the helpers of a module whose every
  value the shell lists as a command (Web's load_(), name_()); the
  header says why. Utils instead keeps its helpers local to the
  function they help.
- **A lookup made once**: `List.assoc_opt f l = Some x`, or a match on
  it, for a List.mem_assoc and then a List.assoc (Vcs's commit() and
  changed()).
- **Left as it is, because the change would cost lines**: nested
  functions that share a few locals (Vcs's read(), Web's load_(), whose
  thread needs them anyway), and List.hd and List.tl where a match
  would need an `as` pattern, which u-ML has not (Web's back()).
- **Comments** as section 7: plain sentences, `[f a b]` naming the
  parameters. A header's facts are checked against the twin: Utils'
  dropped: listed head and uptime as t-IX's, which are u-IX's own.
- **Checking**: `bash micro/tests/ocaml_check.sh` (OCaml's types),
  `bash micro/tests/screen.sh apps doc` (the screens, byte for byte),
  `make -C micro check` (-dead, -exn, -comments), `make loc` in micro/
  (the line count before and after), and `make -C micro test`.

### Where the pass stands in micro/

As of 2026-12-24:
- Tidied, the whole pass (done 2026-12-24): apps/ (Calc, Snake, Utils,
  Shell, Vcs, Web, Paint); lib/; ui/; system/; graphics/; kernel/;
  net/; compiler/; machine/. Of machine/'s web/ (counted apart, its page
  tested only in a browser by MicroMachineWeb_test.py) only the lines
  over 80 were rewrapped.
- Moved (2026-12-23): System and Console to system/, since they load
  after the applications; kernel/'s drivers to kernel/devices/ and the
  boot image's own modules (Heap, Load, Toplevel, Boot) to
  kernel/image/.
- compiler/Compile.ml, past section 6's 700 lines, was split
  first into Emit, Prims, Expr and Compile, in a commit that only moves
  code.
- In compiler/, a refactoring is checked by compiling the same sources
  with HEAD's micro-ml and the new one: the images must be the same
  bytes. self.sh cannot see a change of what micro-ml emits (both of its
  compilers have it), and only speed.sh sees a lost optimization. A
  nested closure can be the faster form on u-IX: Parser's three hottest
  loops stay closures (opti: in binop), 0.5% of the boot as functions.
- Open questions on apps/: Calc's 12 * + (keep it as a difference
  from calc, or replace the operator as calc does), and the layout's
  numbers in Calc's and Snake's draw(), left unnamed.
