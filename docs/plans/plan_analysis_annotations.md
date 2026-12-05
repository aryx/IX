# Plan: annotations for the analyses, and extensions for clearer code

The author (2026-12-05): "what are other @@ annotations we could design?
independently of this @@for_testing? or extensions like %mli, that would
be useful to make the code clearer, safer, and/or shorter", then "let's
save those ideas in a plan document and then let's add the no_raise and
allow annotation support".

**Status: steps 1 and 2 done (2026-12-05, `[@@no_raise]` and
`[@@allow]`); the rest ideas, not started.**

## What ix has

`[@@tailrec]`, `[@@zero_alloc]`, `[@inline]`, `[@@unboxed_float]` (mini-ml
checks them, `languages/ml/Annotations.mli`), an external's `[@@raise E]`,
`[@@for_testing]` (mini-analyze reads them), mlpp's `[@@class]`,
`[@@instance]`, `[%using]`, `[%bits]`, `[%list]`, `[@@deriving show]` and
`[%mli]`.

What costs what: OCaml 4.14 ignores an attribute it does not know, so a
`[@@name ...]` costs a name in `Annotations.known` and what reads it; an
extension `[%name ...]` needs mlpp's `-pp` for OCaml, as `[%bits]` does,
and mini-ml's support. The attributes come first.

## Step 1 (done): `[@@no_raise]`

```ocaml
let first_or_zero (l : int list) : int = try first l with Empty -> 0
[@@no_raise]
```

No exception leaves the function. `-exn` reported only what leaves a
program's toplevel, after the fact; this is a promise at a function's
boundary, reported where it is broken, with the raise sites:

```
Main.ml:13: Main.lookup, [@@no_raise], may let Not_found escape, raised at Main.ml:14 (Main.lookup)
```

`exceptions.dl`: `no_raise(F)` from `annotation(F, no_raise)`, given to the
inner closures of a curried function (`curried`, where the body is);
`no_raise_leaks(F, E)` from `escapes`, in any context; its raise sites by
`from`, as a toplevel's. `Exn_report` says it by the function's line.
Test: `analyzers/tests/exn/no_raise/`.

Strict: lib_core's Invalid_argument and Not_found count, which check.sh's
program reports leave out. If that makes it unusable on real code, a
`[@@no_raise]` taking the exceptions it does not promise against
(`[@@no_raise but Invalid_argument]`) is the next step, not a weaker
default.

## Step 2 (done): `[@@allow "what: why"]`

An analysis's report accepted beside the code, with its reason, instead of
a line in a recording (`analyzers/datalog/tests/bugs_ix.txt` and the
others):

```ocaml
let run_quietly (f : unit -> int) : int =
  let code = try f () with _ -> 1 in
  code
[@@allow "swallowed: the caller prints its own message on 1"]
```

The recordings mixed three things, reviewed and fine, not read yet, a real
bug left: with `[@@allow]` the first goes to the code, where the next
reader of the function sees it, and the recordings are what is left to do.

`what` is one word: an analysis (`caps`, `bugs`, `dead`), or a message's
first word, one rule's (`swallowed`, `int31`, `stack`). The why is
required (the parser refuses an `[@@allow]` without it). A report of
`-caps`, `-bugs` or `-dead` on a line of the binding, from its
expression's first line to the attribute's, is left out
(`analyzers/report/Allowed`). Tests: `analyzers/tests/dead/allow/`,
`analyzers/tests/bugs/allow/`.

Not covered: `-exn`'s lines name a program, not a line (`[@@no_raise]` is
its side), and `-comments` does not parse the code. A summary's counts
(`3 functions dead`) still count what an `[@@allow]` accepted.

`[@@for_testing]` stays apart: it is not a silenced report but a root (what
the function calls is live through it) and a check of its own (a program
that calls it, `used_for_testing`).

### Next: an `[@@allow]` that accepts nothing

Rust's `#[expect]` warns when nothing is left to allow; so should this.
One run sees one program, and a library's `[@@allow]` may be another
program's, so the check belongs to the merge (`dead_all.dl`,
`said_all.dl`): an allow no program used.

### Next: recordings moved into the code

Once a recorded report is read and accepted, its line becomes an
`[@@allow]` with the reason the reading found. The 72 reports of
2026-12-05 (f98ab7c6) are the first candidates, one rule at a time.

## Ideas, not started

### `[@@bounded "why"]`, a recursion that is not a tail call

`-bugs`'s `stack` rule reports a recursion over a list (People_window's
`go`, Arm64's `bcases`). The why says why the depth is small ("a menu's
entries"); in `kernels/`, with 16 KB stacks, a recursion not marked would
be an error. It may be `[@@allow "stack: ..."]` alone; a name of its own
only if `kernels/` makes it an error.

### `[@@twin "kernels/.../proc.c:sched"]`, the C original

The `twin:` comments and the origin lines as a reference a tool checks
(the file and the function there, as `-comments` checks names), codemap
jumps to, and a script counts (how much of a C file has its twin).

### `[%%wire]`, a byte layout declared once (shorter, safer)

`[%bits]` for instruction words; the same for byte records, an encoder
and a decoder from one declaration:

```ocaml
[%%wire dir = "size:2 type:2 dev:4 qid:13 mode:4 atime:4 mtime:4 length:8 name:s uid:s gid:s muid:s"]
```

9P's messages, FAT's entries, the texe header, Dev's directory entries:
the hand-written `le16`/`le32`/`u31` (two of them recorded dead
2026-12-05) gone. Plan 9's `convM2S`/`convS2M` in a line. The most code
saved, the most work: mlpp and mini-ml both.

### `[%here]`, the place as a value

Jane Street's: `"file.ml:12"` where it is written, for `failwith`s and
logs that say where without anyone typing it. Small, but the parser of
mini-ml and mlpp both.

### Considered and left

- `[@@pure]`: the capabilities are already checked by OCaml's types;
  what is left (no global written) is not worth an annotation yet.
- `[@@invariant f]` on a type: checks at run time, which ix does not do.
- `[@@arch "arm"]`: the Arch layer does this by modules.
- `[@@int31]`: an `[@@allow "int31: ..."]`.
- `[@@for_testing]` replaced by `[@@allow "dead: ..."]` (the author's
  question): no, see step 2.
