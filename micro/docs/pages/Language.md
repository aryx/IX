# The language
One language, **u-ML**, a subset of OCaml (*micro/docs/language.md*):
every file of u-IX also compiles with OCaml. The compiler is in the
image; the toplevel compiles each phrase clicked and runs it.

# Phrases
A phrase is an expression; a definition is local, with *in*:
`let rec fact n = if n = 0 then 1 else n * fact (n - 1) in fact 10`
`List.map (fun x -> x * x) [1; 2; 3]`
`String.concat ", " ["one"; "two"; "three"]`
`List.sort compare [3; 1; 2]`
The toplevel itself, as a function:
`Command.run "1 + 2"`

# The library
`Edit.open_ env "micro/lib/List.mli"`
`Edit.open_ env "micro/lib/String.mli"`

`Edit.open_ env "micro/ui/Help.md"`
