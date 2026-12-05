(* The annotations that check what mini-ml makes of a hot path
 * (docs/plans/done/plan_ml_annotations.md). They are not hints but
 * assertions: the program is refused when its code is not what they
 * say. The parser records what each one marks, by the span of the
 * expression, and the pass that decides the matter checks it: Lower
 * for the tail calls and [@inline], ssa's Zero_alloc for
 * [@@zero_alloc], and Unbox for [@@unboxed_float].
 * OCaml 4.14 ignores [@@tailrec], [@@zero_alloc] and [@@unboxed_float],
 * which are attributes it does not know. It reads [@inline] as its own
 * (a request to ocamlopt, which nothing checks). It also reads
 * [@tailcall] as its own, with the same meaning, on the function of an
 * application: (f [@tailcall]) x. It gives warning 51 if the call is
 * not a tail call, and warning 53 for f x [@tailcall], where the
 * attribute is misplaced. One annotation is not an assertion but
 * something the analyses read: an external's [@@raise E] (see raises,
 * at the end).
 *
 *     let rec loop i acc =
 *       if i = 0 then acc else loop (i - 1) (acc + i) [@@tailrec]
 *
 *     let rec count n = if n = 0 then 0 else 1 + count (n - 1) [@@tailrec]
 *     (mini-ml: count, [@@tailrec]: its call of itself at line 3 is not
 *      in tail position)
 *
 * others:
 * Scala's @tailrec and Kotlin's tailrec mean what [@@tailrec] means:
 * they are checked, and an error is given otherwise. OCaml's
 * [@tailcall] gives a warning. Clang's [[clang::musttail]] makes a
 * call a tail call, or gives an error. *)

(* The calls marked [@tailcall], OCaml's way, on the function applied:
 * (f [@tailcall]) x. Each one must be a tail call, compiled as a jump.
 * They are keyed by the application's span. The marked function's
 * span is in the table too: the parser carries its mark to the
 * application, and parentheses carry a mark to their own span. *)
val tailcalls : (Ast.span, unit) Hashtbl.t

(* The functions marked [@@tailrec] (let rec f x = ... [@@tailrec]):
 * each call of f in its own body must be a tail call. They are keyed
 * by the span of the function that the binding gives. *)
val tailrecs : (Ast.span, unit) Hashtbl.t

(* The functions marked [@@zero_alloc] (let f x = ... [@@zero_alloc],
 * with the name and meaning of Jane Street's OCaml): f's code, as -O3
 * makes it (after inlining), must allocate nothing. They are keyed by
 * the span of the function. *)
val zero_allocs : (Ast.span, unit) Hashtbl.t

(* The functions marked [@inline], OCaml's way (let[@inline] f x =
 * ..., or [@@inline] after the binding). Each one is inlined where it
 * is called with all its arguments, whatever its size (-O3's bound,
 * Lower.inline_most, does not apply). Lower refuses such a function
 * when it is recursive, or when it holds a function, a handler or an
 * assertion. They are keyed by the span of the function. *)
val inlines : (Ast.span, unit) Hashtbl.t

(* The floats marked [@@unboxed_float] (let x = e [@@unboxed_float], or
 * let r = ref e [@@unboxed_float], where the mark is on its contents).
 * Such a float is a function's local, and -O3's Unbox keeps it as a
 * double in a register or in a slot of its own, never in a block.
 * Otherwise Unbox refuses it and says what boxes it (it is passed,
 * stored or returned) or makes it a block. This is not OCaml's
 * [@@unboxed], which is on a type and which ix's code uses (type reg =
 * R of int [@@unboxed]). They are keyed by the span of the bound
 * expression. *)
val unboxed_floats : (Ast.span, unit) Hashtbl.t

(* What an external's primitive may raise, said where it is declared
 * (external remove : string -> unit = "sys_remove" [@@raise Sys_error]):
 * a predefined exception that the C code raises. It is keyed by the
 * primitive's name, with one binding for each [@@raise]. Nothing
 * checks it, since the C is not read: the analyses trust it
 * (mini-analyze's Closure_facts puts a raise at each call;
 * docs/plans/done/plan_bug_analyses.md's A2). *)
val raises : (string, string) Hashtbl.t

(* A function's attributes, whatever they are, by their names, for the
 * analyses: mini-analyze's annotation(F, Name) facts. It is keyed by
 * the file and the function's span (mini-analyze parses many files, the
 * same span in each). Two of them only the analyses read. The first is
 * [@@no_raise] (let parse s = ... [@@no_raise]): no exception leaves
 * the function. mini-analyze -exn reports one that may, with where it
 * is raised (analyzers/datalog/exceptions.dl's no_raise_leaks). The
 * second is [@@for_testing] (let fs_free fs = ... [@@for_testing]): a function
 * only the tests call, which no program may. mini-ml compiles it as any
 * other. mini-analyze -dead takes it as a root, called from the tests
 * it does not read, so it and what it calls are not dead, and reports a
 * program that calls it (analyzers/datalog/dead.dl's used_for_testing).
 * others: Guava's @VisibleForTesting, whose Error Prone check reports a
 * use from code that is not a test; Rust's #[cfg(test)] goes further and
 * leaves the code out of the build. *)
val functions : (string * Ast.span, string) Hashtbl.t

(* The reports a binding accepts, [@@allow "what: why"], for the
 * analyses: a report of mini-analyze -caps, -bugs or -dead on a line of
 * the binding (from its expression's first line to the attribute's) is
 * left out. What is one word: an analysis (caps, bugs, dead), or the
 * first word of a report's message, one rule's (swallowed, int31,
 * stack).
 * The why is required: the reason it was read and accepted, beside the
 * code, instead of a line in a recording (analyzers/datalog/tests/).
 * It is keyed by the file; each binding gives its first line, its last
 * line, and its what.
 * others: Java's @SuppressWarnings("unchecked"), Rust's
 * #[allow(dead_code, reason = "...")] (the reason since 1.81, with
 * #[expect], which also warns when nothing is left to allow), all on an
 * item and naming the check. *)
val allows : (string, int * int * string) Hashtbl.t

(* The warnings a binding's [@@warning "..."] turns off, OCaml's way of
 * keeping a match that misses a case (-8: a test of Match_failure), a
 * case never used (-11), a variable unused (-26, -27): Exhaustive and
 * Unused do not check such a binding. Keyed by the span of the bound
 * expression. *)
val warnings_off : (Ast.span, int list) Hashtbl.t

(* whether the binding of that span turns off one of the warnings *)
val silenced : Ast.span -> int list -> bool

(* the warnings a [@@warning "..."]'s text turns off: [off "-8-11"] is
 * [8; 11] *)
val off : string -> int list

(* The names of the item attributes, [@@name ...], that mini-ml knows:
 * the ones above, mlpp's ([@@deriving show], [@@class], [@@instance]),
 * and OCaml's own that a program may write ([@@unboxed], [@@noalloc],
 * [@@warning "-32"]...). The lexer reads every [@@name ...] into one
 * token and refuses another name, at its line: a misspelled [@@tailrc]
 * would otherwise check nothing. The parser puts each item's attributes
 * in the tree (Ast.attribute) and records here what the ones above
 * mark. A new annotation is a name in this list and what reads it.
 * ([@@@...], a floating attribute, and an expression's [@...] are not
 * these: the first is skipped, [@inline] and [@tailcall] are tokens.) *)
val known : string list

(* whether the attributes have one of that name *)
val has : string -> Ast.attribute list -> bool
