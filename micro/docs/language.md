# u-ML, the language of u-IX

u-ML is a subset of OCaml: every u-ML file is an OCaml file, which
OCaml 4.14 and 5 compile, and so does tiny-ml. Whoever reads OCaml
reads u-ML. What u-ML leaves out makes its compiler small (the
budget: 1,700 lines); why each part was kept or left out is in
`notes/notes_language_choice.md`. This file says what the language is:
its grammar, its rules beyond the grammar, its values, and its
library.

## A program

A file `X.ml` is the module `X`; there are no interfaces. A name of
another module is written `X.name`; `open` is not in u-ML. A program is its modules in an order where each
one uses only the ones before it, and its effect is their toplevel
definitions run in that order.

The module `Stdlib` is the exception: its names are used without
`Stdlib.`, as in OCaml (`print_string`, `ref`, `+`).

## The grammar

In EBNF: `{ x }` is any number of x, `[ x ]` an optional x, `|`
between choices; quoted words are keywords and symbols.

    unit       ::= { toplevel }
    toplevel   ::= "let" [ "rec" ] binding { "and" binding }
                 | "type" typedef { "and" typedef }
                 | "exception" UIDENT [ "of" type ]
                 | "external" LIDENT ":" type "=" STRING

    binding    ::= LIDENT { param } [ ":" type ] "=" expr
                 | pattern "=" expr
    param      ::= LIDENT | "_" | "(" ")" | "(" pattern [ ":" type ] ")"

    typedef    ::= [ tparams ] LIDENT "=" tbody
    tparams    ::= TVAR | "(" TVAR { "," TVAR } ")"
    tbody      ::= type
                 | [ "|" ] constr { "|" constr }
                 | "{" field { ";" field } [ ";" ] "}"
    constr     ::= UIDENT [ "of" type ]
    field      ::= [ "mutable" ] LIDENT ":" type

    type       ::= ttuple [ "->" type ]
    ttuple     ::= tapp { "*" tapp }
    tapp       ::= tatom { tname }
                 | "(" type "," type { "," type } ")" tname { tname }
    tatom      ::= TVAR | tname | "(" type ")"
    tname      ::= LIDENT | UIDENT "." LIDENT

    expr       ::= exprnoseq [ ";" [ expr ] ]
    exprnoseq  ::= "let" binding { "and" binding } "in" expr
                 | "let" "rec" binding "in" expr
                 | "fun" { param } "->" expr
                 | "match" expr "with" cases
                 | "try" expr "with" cases
                 | "if" expr "then" exprnoseq [ "else" exprnoseq ]
                 | assign
    assign     ::= tuple [ ( ":=" | "<-" ) exprnoseq ]
    tuple      ::= binop { "," binop }
    binop      ::= ... the operators below, by precedence ...
    unary      ::= "-" unary | app
    app        ::= prefix { prefix }
                 | UIDENT_PATH prefix              (a constructor's argument)
    prefix     ::= "!" prefix | dotted
    dotted     ::= atom { "." LIDENT | ".(" expr ")" | ".[" expr "]" }
    atom       ::= INT | CHAR | STRING | "true" | "false"
                 | LIDENT | UIDENT "." LIDENT | UIDENT_PATH
                 | "(" ")" | "(" expr ")" | "(" expr ":" type ")"
                 | "(" OPERATOR ")"
                 | "begin" expr "end"
                 | "[" "]" | "[" expr { ";" expr } [ ";" ] "]"
                 | "{" fieldexp { ";" fieldexp } [ ";" ] "}"
                 | "{" atom "with" fieldexp { ";" fieldexp } [ ";" ] "}"
                 | "while" expr "do" expr "done"
                 | "for" LIDENT "=" expr "to" expr "do" expr "done"
    fieldexp   ::= LIDENT [ "=" exprnoseq ]       (x alone: x = x)
    UIDENT_PATH ::= UIDENT | UIDENT "." UIDENT    (a constructor)

    cases      ::= [ "|" ] case { "|" case }
    case       ::= pattern [ "when" expr ] "->" expr

    pattern    ::= pcons { "|" pcons }            (alternatives: no names bound)
    pcons      ::= ptuple
    ptuple     ::= plist { "," plist }
    plist      ::= papp [ "::" plist ]
    papp       ::= UIDENT_PATH patom | patom
    patom      ::= "_" | LIDENT | INT | "-" INT | CHAR | STRING
                 | "true" | "false" | UIDENT_PATH
                 | "(" ")" | "(" pattern ")" | "(" pattern ":" type ")"
                 | "[" "]" | "[" pattern { ";" pattern } [ ";" ] "]"

The binary operators, from the loosest to the tightest, as in OCaml:

| operators | associativity |
|---|---|
| `\|\|` | right |
| `&&` | right |
| `=` `<>` `<` `>` `<=` `>=` `==` `!=` `\|>` | left |
| `@` `^` | right |
| `::` | right |
| `+` `-` | left |
| `*` `/` `mod` `land` `lor` `lxor` | left |
| `lsl` `lsr` `asr` | right |

Comments are `(* ... *)`, nested, as in OCaml. A string has the
escapes `\n`, `\t`, `\\`, `\"`, `\'` and `\ddd` (a byte in decimal); a
char the same. `{|...|}` is a string without escapes, on one line or more.
An integer is decimal, or hexadecimal after `0x`, and
fits in 30 bits (536870911 at most, else an error).

## The rules beyond the grammar

1. **Every toplevel definition of a `.ml` has its type written**: each
   parameter and the result of a function, or the whole value's type.

       let map (f : 'a -> 'b) (l : 'a list) : 'b list = ...
       let count : int ref = ref 0
       let () = main ()

   A parameter `()` says its type. Inside a body, types are inferred.
   `'a` in a signature is any type: `let f (x : 'a) : 'a = x + 1` is
   refused, where OCaml takes it as int -> int. Only a value as
   written, a function or a constant (`[]`, `None`, a tuple of them),
   can be of any type: `let r : 'a list ref = ref []` is refused, since
   its one ref could be given ints and read as strings (OCaml's value
   restriction).
2. **A local `let` is not polymorphic.** `let id x = x in (id 1, id
   "a")` is refused; a polymorphic function is a toplevel one.
3. **`let rec` defines functions only.**
4. **A field is found from the type that is known**, by an
   annotation or by the type of the expression it comes from; where
   none is known, by its name: the module's own, Stdlib's, or that of
   the one module that has a field of that name ("of several modules:
   say which" otherwise). A constructor is found by its name only, by
   the same steps.
5. **An alternative of patterns (`A | B`) binds no name.**
6. **A `match` need not cover every case.** A value no case matches
   raises `Match_failure (file, line, column)`. tiny-ml refuses such a
   match, so u-IX's own sources, which tiny-ml compiles too, still
   cover every case: the check is tiny-ml's, on the host, not micro-ml's.
   The corpus's `partial.ml` is the one program with a case missed.
7. **The order of evaluation is not specified**: code must not depend
   on it (in an application, a tuple, a record).
8. **A name that ends in `_` is its module's own**: a value, a
   constructor or a type that no other module can name, and that the
   shell does not list (`tests/errors/hidden/`). It takes the
   place of interfaces, which u-ML does not have (no `X.mli`). It is
   what makes a capability one: `type disk = Disk_` in `kernel/Cap.ml`,
   whose value no other module can make (`tests/errors/abstract/`).
   u-IX uses it for that, for a module's state, a toplevel `ref`
   that only its module sets (`Panes.panes_`), and for a helper
   that other modules should not call (`Buffer.grow_`).
   Stdlib's are the exception, for the library and the kernel
   (`magic_`, `io_`). OCaml and tiny-ml do not know the rule: only
   micro-ml checks it.
9. **No floats.** An `int` has 30 bits: from -536870912 to
   536870911, its arithmetic modulo 2^30, so that a word is an int of
   tiny-ml's too (31 bits), and u-IX can run on t-IX.

## What is left out

Interfaces, functors, nested modules, `open` and `include`, objects and classes,
labels and optional arguments, polymorphic variants, GADTs, first-class
modules, floats, `printf` and its formats, lazy values, `assert`,
`as` in patterns, or-patterns that bind names, character ranges in
patterns, `let open`, array literals `[| |]` (Array.of_list instead:
tiny-ml has none), local exceptions, `let*` and the other binding
operators, attributes, user-defined operators, `or` and `&` (OCaml's
old names of `||` and `&&`), records with polymorphic fields,
recursive values that are not functions, local functions that call each
other (`let rec ... and` inside an expression: at the toplevel only),
patterns of records, `function`, `downto`, the check that a `match`
covers every case.

## Values

All values are words of 32 bits, as in OCaml:

- **an int n** is `2n + 1`: bit 0 set. `false`, `()`, `[]` and a
  constructor without arguments are ints (0, 0, 0, and the
  constructor's rank among those without arguments); `true` is 1.
- **any other value** is the address of a block's first field. The
  header, one word before, holds the block's size in words, the
  collector's color and a tag:

      size (20 bits) | color (2 bits) | tag (8 bits)

  A block has at most 2^19 - 1 words, since the collector reads the
  size's top bit as a sign. So an array has at most 524,287 elements and
  a string 2,097,144 bytes: a longer one, or one of a negative length,
  raises `Invalid_argument`.

| value | tag | fields |
|---|---|---|
| a tuple, a record, an array, `ref` | 0 | the components |
| `x :: l` | 0 | x, l |
| a constructor with arguments | its rank among those with arguments | the arguments: `C of int * int` has two fields, `C of (int * int)` one, a tuple |
| an exception | 0 | its identity (a string, its name), its arguments |
| a closure | 247 | the code's address, then the free variables |
| a string, bytes | 252 | the length (an int), then the bytes, 4 a word |

An exception's identity is the address of the string of its name,
made once by its definition; `with Not_found ->` compares that
address.

## The library

The modules of `micro/lib/`, a subset of OCaml's with the same names
and types, so that a program runs the same under OCaml:

- **Stdlib**: the operators; `ref`, `!`, `:=`, `incr`, `decr`;
  `not`, `fst`, `snd`, `ignore`, `min`, `max`, `abs`, `compare`;
  `raise`, `failwith`, `invalid_arg`; `print_string`, `print_char`,
  `print_int`, `print_newline`, `print_endline`, `string_of_int`,
  `int_of_string`, `exit`; the exceptions `Not_found`, `Failure`,
  `Invalid_argument`, `Exit`, `Division_by_zero`, `Match_failure`.
- **List**, **String**, **Bytes**, **Array**, **Char**, **Buffer**, **Hashtbl**:
  the functions the corpus and the compiler use, each documented in
  its `.ml`.

A primitive of the machine is declared by `external`, as OCaml's
library declares its own:

    external ( + ) : int -> int -> int = "add"

The compiler turns a call of it into the machine's instruction: the
string names an instruction of `docs/machine.md`, not a function
written in another language. u-IX has no C under u-ML; below the
instructions is the machine, emulated on the host. OCaml
type-checks such a file, which is how `micro/lib/` is checked on the
host (`micro/tests/ocaml_check.sh`, without OCaml's own Stdlib); only
the machine runs it. The names ending in `_` (`field_`, `byte_`) are
the library's own access to any value, for String, Array and the
others; a program does not use them.
