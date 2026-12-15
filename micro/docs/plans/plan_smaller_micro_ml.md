# Plan: a smaller micro-ml (`micro/compiler/`)

Status: done 2026-12-12, agreed by the author that day ("Decided", at
the end). u-IX went from 7,117 lines to 6,147 and micro-ml from 3,188 to
2,709. The numbers of lines are the estimates made by reading the code;
each step says what it saved.

The author (2026-12-12): "find opportunity to simplify the code of the
u-ML compiler; make loc shows the part taken by u-ML in all of u-IX is
too big I think"; "an important constraint is that ideally the code
remains simple; I value readability of the code high"; "we can slightly
change the language, or restrict it [...] if it helps significantly
reduce the total LOC of u-IX"; then, on the analysis: "maybe we can make
a plan out of all those recommendations? I think I'm also ok in removing
.mli if it helps reduce a lot".

## Where the lines are

`make loc` on 2026-12-12 gives u-IX 7,117 lines, of which
`micro/compiler/` is 3,188 (45%):

| file | lines |
|---|---:|
| `Compile.ml` | 1,287 |
| `Types.ml` | 708 |
| `Parser.ml` | 665 |
| `Lexer.ml` | 203 |
| the `.mli` files, `Tree`, `Sources`, `Self`, `MicroML` | the rest |

(The four files are counted whole, the total without header comments.)
`Compile.ml` is the part that grew: the classic machine took it from
887 lines to 1,287 (`done/plan_classic_machine.md`), and `Machine.ml`
from 460 to 348.

## The goal

| | u-IX | micro-ml |
|---|---:|---:|
| now | 7,117 | 3,188 |
| part A, the same language (steps 1 to 8) | -285 | -285 |
| part B, three restrictions (step 9) | -65 | -65 |
| part C, known calls removed (step 10) | -35 | -35 |
| part D, no `.mli` (steps 11 to 13) | about -600 | about -150 |
| **after, estimated** | **about 6,130** | **about 2,650** |
| **measured** | **6,147** | **2,709** |

micro-ml is still 44% of u-IX. The lexer, the parser and the
checker are the price of ML's syntax and types (`../layers.md`, "The
front of an ML compiler does not shrink"); this plan does not change
that.

## Rules

- **Readable first.** A step whose result reads worse than what it
  replaces is dropped, whatever it saves. The author judges the diff.
- **One step, one commit**, with `make test`, which has the corpus, the
  errors, the fixpoint (`tests/self.sh`), the boot and the screens, and
  with `make check`.
- **The speed is watched**: `tests/speed.sh` fails on a change of more
  than 2%. Parts A and B should not move it.
- **micro-ml's sources stay in the subset** that OCaml, tiny-ml and
  micro-ml compile.
- Each step writes here what it saved, next to its estimate.

## Part A: the same language, simpler code

1. **No pass for the free variables.** `pat_vars`, `free`, `free_list`
   and `free_cases` walked every function's body to find what its
   closure must hold, and an inner function's body was walked again for
   each function around it. But a function's code is already compiled
   before its closure's fields are pushed. So `env` has the names of the
   functions around this one (`outer`) and those used so far
   (`captured`); `find_var` adds a name to that list the first time it
   meets it, as the closure's next field. This is how Lua's compiler
   finds its upvalues.
   Done (2026-12-12): `Compile.ml` from 1,287 lines to 1,244 (-43).
   micro-ml's image went from 375,596 to 367,636 bytes, the boot runs
   0.4% fewer instructions, the session as many.
2. **The primitives as a table.** What the compiler knew of a primitive
   was in three places: `untagging`, `comparison` and `prim`. The table
   `prims` has one row for each: the words its instructions want, the
   instructions, the word they leave (a value, n, 2n or none).
   `makeref` and `alloc` stay code. `alloc`'s header is untagged only
   after the call that may collect: an untagged word on the stack could
   pass for an address.
3. **Runs of instructions as lists**, by `emits`, so that `raise_`,
   `push_trap`, `allocate` and the loops read as the assembly they are.
   Steps 2 and 3 done together (2026-12-12), the table being made of
   these lists: `Compile.ml` from 1,244 lines to 1,173 (-71, for -100
   estimated: a row of the table is often more than a line).
4. **A qualified name is one token.** The parser put `List.map` and
   `Shape.Circle` together in five places. The lexer reads them whole,
   as `Lid "List.map"` and `Uid "Shape.Circle"`, and the parser refuses
   one where a name is defined (`own_lid`).
5. **The parser's duplicates.** `cases_rest` was `sep_by`, `value_name`
   was written again inside `binding`, and the bodies of `begin`,
   `while` and `for` are now one rule, `block`.
   Steps 4 and 5 done together (2026-12-12): `Parser.ml` from 665
   lines to 592, `Lexer.ml` from 203 to 217 (-59, for -65 estimated).
6. **One map over types**, `map_vars`, for `subst`, `instantiate`,
   `generalize` and `rigid`, and `once` for the variables that each use
   makes once. `List.assoc_opt`, new in `lib/`, replaces the lookups of
   Types and Compile.
7. **The patterns and the annotations in Compile.**
   - `parts` gives a pattern's parts with their fields' indexes, for
     both `test` and `bindings`.
   - Types returns the tree without its annotations, which it has
     checked, so that `strip` goes.
   - `Match_failure` is raised by a function of Stdlib,
     `match_failure_`, its call made as any other.
   Steps 6 and 7 done together (2026-12-12): `Compile.ml` from 1,173
   lines to 1,148, `Types.ml` from 708 to 700, `lib/` 14 more (-19,
   for -63 estimated: OCaml's `fun t -> match t with ...` around each
   action took back most of what the map saves). micro-ml's image went
   from 384,744 bytes to 336,296, each match having been a raise of its
   own.
8. **One function that compiles a file** (about -10), in place of the
   same few lines in `Self`, `Load` and `MicroML`. Done by
   part D: without interfaces these lines are a single expression.

## Part B: three restrictions of the language

9. **What u-IX hardly uses goes.** A restriction saves lines only when
   few sources use the feature; the others would write longer what the
   compiler no longer does. The uses were counted by a walk of the
   trees that micro-ml's own parser makes of u-IX's sources:

   | feature | uses in u-IX | in the corpus | lines saved |
   |---|---:|---:|---:|
   | patterns of records | 1 (`ui/Edit.ml`) | 3 | 35 |
   | `let rec ... and` inside an expression | 0 | 0 | 25 |
   | `function` | 0 | 1 | 4 |
   | `downto` | 1 (`lib/Array.ml`) | 1 | 4 |

   At the toplevel, `let rec ... and` stays (12 uses).
   Done (2026-12-12): -57 in the compiler (`Compile.ml` 1,120 lines,
   `Parser.ml` 575, `Types.ml` 688). The tree has a `Letrec` of one
   function instead of the `Let` of a bool.

   **Kept, by the same count**: `for` and `while` (51 uses), guards
   (32), or-patterns (51), patterns of strings (141), `fun` (135). `{ r
   with ... }` has 5 uses only, but `Compile`'s own environments read
   better with it.

## Part C: the generated code

10. **No known calls.** `callee`'s labels, the table `known` and the
    `code` argument of `calls` made a call of a known function jump to
    its label instead of reading the closure.
    Done (2026-12-12): `Compile.ml` from 1,120 lines to 1,075 (-45).
    It costs 0.4% more instructions at the boot and 0.3% in the session,
    far under the 3% allowed. A primitive given more arguments than it
    takes is no longer a case of its own in `apply`: it is called as any
    function. Known calls came back on 2026-12-15 in another form, one
    that makes no closure an argument, for 2.5 times the speed
    (`done/plan_classic_machine.md`).

Not in the plan at first: **the values in a table** (done 2026-12-12).
Step 11's trial made the names more, and the boot slower, which showed
that Compile searched all the values, a list, at each name, Stdlib's
operators being at its end. `Compile.values` is a Hashtbl now, and
`Types.resolve` tries a plain name in the module, then in Stdlib, then
alone, instead of alone first. The boot runs 22% fewer instructions
(1,690 M), the session as many, for 4 lines more in all.

`micro-ml -S` (about 30 lines) stays: no test uses it, but it is how one
reads the code micro-ml makes.

## Part D: no `.mli`

u-IX's interfaces, without the machine's (which is the host's OCaml and
kept its own at first), are 381 lines of code, 157 blank and 241 of comments,
not counting their headers. Most of the code says again a signature that
the `.ml` already has, since u-ML wants one on every toplevel definition.
The 200 lines of `plan_micro_ix.md`'s "Candidate cuts" date from a
smaller u-IX.

| what goes | lines |
|---|---:|
| the interfaces' code and blank lines | about 540 |
| their check in micro-ml: `check_interface`, `check_val`, `hide_type`, `Ival`, `val` | about 75 |
| the drivers' lines for them: `Boot`, `Self`, `Sources`, `MicroML` | about 15 |
| comments and types moved to the `.ml`, where not there already | + some |
| **total, rounded down for the last row** | **about 600** |

The headers move to the `.ml` files, in place of "See X.mli", and are
not counted there either.

**What an interface does today, and what does it after:**

| today | after |
|---|---|
| `Cap.disk` is abstract, so no other module makes one | `type disk = Disk_`: a name that ends in `_` is its module's own |
| 386 of the 655 toplevel definitions are hidden | they can be named from another module; only a name in `_` cannot |
| a `val` is checked to be as general as it says | the signature in the `.ml` is (below) |
| `Shell` lists a module's `val`s as its commands and for completion | it lists the names without a `_` |
| `make check`'s `-dead` takes the loaded modules' `val`s as used | the shell's modules are its roots (below) |
| one reads the `.mli` first | the header of the `.ml`, then its definitions |

- **The rule of `_`.** `Types.resolve` refuses a name of another module
  that ends in `_`, Stdlib's excepted (`io_`, `magic_`: the kernel uses
  them, and `kernel/analyze.dl` says who may). That is one test, and
  Stdlib's names already follow the convention. `Disk_` without an
  argument is the int 0, as a capability is now, so it costs nothing at
  run time. OCaml and tiny-ml do not know the rule, so on the host only
  micro-ml checks it. Only what safety needs is renamed, not the 386
  definitions: the capabilities' constructors, and the helpers of the
  modules whose names the shell lists.
- **The signatures.** language.md's rule 1 lets `let f (x : 'a) : 'a = x
  + 1` pass, as OCaml does, and the `.mli` said what was meant. Without
  it, micro-ml should refuse a toplevel whose `'a` became another type
  or another variable, a check of some 5 lines in `Types.item`. To try:
  the library may have signatures that rely on today's rule.

11. **A trial on `graphics/` and `lib/`**, the compiler still reading
    the interfaces of the others. It answers the question no count does:
    whether a module reads as well without its interface. `Graphics` has
    a pipeline to explain and `List` only names. The author decides
    there whether the rest follows.
    Tried (2026-12-12) in a scratch copy, not committed: the two
    directories go from 877 lines to 669 (-208), their header comments
    not counted. The corpus, the errors and the fixpoint pass, and OCaml
    accepts the modules. The boot ran 2.5% more instructions and the
    session 1.6%; with the values in a table (above), 1.5% and 1.2%.
12. **The compiler and the kernel**: the rule of `_`, `Cap`, the check of
    the signatures, then the interfaces of `kernel/`, `compiler/`, `ui/`
    and `apps/`. The tests of `tests/errors/` change: `abstract` and
    `hidden` test the rule of `_`, `general` the signature, and
    `interface` and `missing` go.
13. **What is around them**: `Types.check_interface` and the drivers'
    lines; `host.sh`, `lib/ocaml_check.sh`, `tests/tiny_long.sh` and the
    copies in `../tests/lite.sh`; `check.sh`'s roots; `language.md`,
    `layers.md` and README's "Reading it", which sends to the `.mli`
    files.

**The risks of part D:**

- **The speed of names.** Types keeps its values in a list searched from
  its head, and the modules would see 386 more. The boot also has no
  interface to parse and check. `tests/speed.sh` says which wins; a
  Hashtbl by name is the remedy, and costs a few lines.
- **The dead code.** With no `val`, the roots of `-dead` are either every
  definition, and it finds nothing, or only the modules the shell shows.
  The second was chosen: it will report functions kept on purpose, and
  its recording says so for each.
- **The reader.** In t-IX the `.mli` tells a program's story. In u-IX the
  header of the `.ml` has to, and step 11 is there to see it.

**Done** (2026-12-12), once the author agreed to go on from
step 11's trial: u-IX -680
lines, micro-ml -175 of them. What differs from the text above:

- **The rule of `_`** was for constructors only at first, since
  `Edit.open_`, `Calc.open_` and `Viewers.open_`, which are for every
  module, ended in `_`, `open` being a keyword. They are `Edit.view`,
  `Calc.view` and `Viewers.open_text` since 2026-12-13, and the rule is
  for every name but Stdlib's, which the shell does not list either
  (the author: "the _ suffix for private, I think it was a good idea").
- **The machine's interfaces went too** (2026-12-13, the author: "OCaml
  also accept code with just .ml"): 4 files, u-IX at 6,092 lines.
- **The shell lists every value of a module**: `ls /mod/Files` shows 25
  names for 7. `/bin` is `Utils`' values, so its helpers became local
  functions.
- **The signatures' check** found nothing to change in u-IX.
- **`-dead`'s roots** are the values of the applications and of `Edit`,
  with `Viewers.close` and `Files.exists`, which the menus and the Tool
  show. mini-analyze had to learn that a library or a unit may have no
  `.mli` (`Ml_front.flat`, `Comment_facts`).
- **The speed**: the boot runs 1.0% more instructions and the session
  2.0%, `Types` searching its values in a list that holds them all. The
  table proposed above was not needed.

## Considered and not proposed

- **Parsing a pattern as an expression, then converting it** (about
  -80). Patterns, parameters and bindings would share one parser, but
  Parser.ml would no longer follow `language.md`'s grammar rule by rule.
- **More annotations asked of the program.** Toplevels have theirs
  already. A call of a polymorphic function needs unification whatever
  is written, and unification is 47 lines.
- **Allocation written in u-ML**, as `Heap.refill` is, in place of
  `Compile.allocate` (about -20). Its path is already a fourth of the
  instructions run, and it would get longer.
- **No type checker** (about -600): `plan_micro_ix.md`, option 3 of
  "After stage 3". It is what protects u-IX, the more so without `.mli`.

## The order

1, 2 and 3 first, since `Compile.ml` gains the most clarity there; then
4 to 8; then B and C; D last. D does not depend on the others, but steps
5 and 6 touch `value_name` and `rigid`, which it removes in part.

## Decided

The author (2026-12-12), on the three questions this plan ended with: "I
would say yes where you would say yes. I agree with your assessments.
Let's do it!" So:

1. Step 11's trial comes before the rest of part D, and the author reads
   it before the rest follows.
2. Known calls (step 10) go if the cost is under 3%.
3. `-dead`'s roots are the modules whose commands the shell shows.
