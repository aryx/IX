(* An ML unit as Datalog facts (docs/plans/plan_prolog.md, stage 10):
 * which function may be the value of which variable, and so which
 * functions a call may reach (0-CFA: every call of a function seen
 * together, a function's parameter one variable). mini-analyze -facts
 * (mini-ml -facts until 2026-11-02).
 *
 * The facts are those of the author's pointer analysis of C
 * (analyzers/datalog/pointer.dl), whose rules then run
 * unchanged: a function written (fun, function, let f x = ...) is a
 * place, a variable points to the functions it may be, and every call
 * is a call through a pointer:
 *   assign_address(V, F)        V is the function F
 *   assign(V, W)                V is W
 *   parameter(F, 1, P). return(F, R)
 *   call_indirect(I, V). argument(I, 1, A). call_ret(I, R)
 *   assign_store_field(_, Fld, V). assign_load_field(V, _, Fld)
 * A function takes one argument: f x y is two calls, the second of
 * what the first returns, and let f x y = ... two functions, 'M.f'
 * and 'M.f''. What a block holds is by its field's name, whatever the
 * block (the rules' "field-based"): 'fld:M.t.x' the field x of a
 * record of type M.t (two types' x two places; a ref's 'fld:contents'),
 * 'con:Some.0' a constructor's argument, 'tuple:2.0' a pair's first.
 * An external is a function 'prim:name'; given all its arguments, a
 * copy of it is written at the call instead, no call, its objects the
 * call's ('M:12:c3:block'): shared, Obj.magic or ref was one for the
 * whole program. A C function's result is a new object, its arguments
 * going nowhere, but for those that keep or call them (to 'ext').
 * Those the compiler writes in place move nothing (x + y), or what
 * they are known to: a ref's content ('fld:contents'), a pair's
 * halves, an array's elements ('arr:elt').
 * And, for the reports (analyzers/datalog/calls.dl):
 *   closure(F, Unit, Line)      each function written
 *   inner(F2, F)                F2 is F's next argument's function (f' of f)
 *   in_function(I, F)           the call I is in F's body ('M:init': the toplevel's)
 *   init(F)                     a unit's toplevel, 'M:init': where a program starts
 * And, for the exceptions that may escape (analyzers/datalog/exceptions.dl):
 *   raise_in(R, F)              the raise R, in F's body: %raise's site (a call's id)
 *   raise_of(R, E)              ... raises E, its constructor as written ('M.E')
 *   reraises(R, T)              ... raises again what the try T's handler caught
 *   exn_block(S, E)             the block made at S is an exception E
 *   try_in_function(T, F)       the try T is in F's body ('M:try1@12')
 *   try_in_try(T, T2)           ... in T2's body, the innermost around it
 *   in_try(S, T)                the call or raise S is in T's body, innermost
 *   catches(T, E). catches_all(T)  a case of T catches E, everything; not one
 *                               with a guard
 * And, for what pointer.dl does not ask (analyzers/datalog/points_to/):
 *   var_in(V, F)                the function F names the variable V
 *   global_var(V)               V is one place, whatever the call: a toplevel value, ext
 *   curried(F2, F)              inner's, and the externals' stages
 *   new_block(V, S)             V is a block made at the site S (a tuple, a record, a
 *                               constructor applied; 'M:12:c3:block' a ref)
 *   alloc_in(S, Unit)           the unit a site or a function is written in
 *   scalar(V)                   V may hold what is no object: a number, unit, a
 *                               constant constructor, what C gave
 *   vtype(V, T). htype(S, T)    the head of V's type, of S's: list, ->, *2
 *   vfull(V, T). hfull(S, T)    ... the whole type, when it has no variable
 *                               ('int list'); the rules keep apart what differs
 *   global_def(G, 'M:init')     the toplevel that defines G (dead.dl)
 *   takes_cap(F)                F's parameter is a capability (capabilities.dl)
 *   declares(F, C)              ... and its type names C: stdout for Cap.stdout
 *   holds_field(F, C)           F's parameter is a record, a field of which
 *                               (or of its fields' records) names C
 * A name is its unit's ('Prolog:x/12' a variable, 'Prolog.deref' a
 * toplevel value, its symbol), so that the facts of a program's units
 * are one program's when put together.
 *
 * The question, on three lines of a unit Cf:
 *
 *     let apply f x = f x      which function does f x call?
 *     let inc n = n + 1
 *     let r = apply inc 1
 *
 * Nothing in apply says. The facts say that Cf.apply's parameter
 * flows to the variable f (assign), that the toplevel's call gives
 * it Cf.inc (argument), and that f x is a call through f
 * (call_indirect); the rules follow the functions through the
 * assignments until nothing new is found, and answer Cf.inc. It is
 * what Lower would need to make f x a direct call, and what says
 * which functions of a program nothing can call.
 *
 * cs-history:
 * The problem is the price of functions as values: in Fortran a call
 * names what it calls, in ML or Scheme most calls are of a variable,
 * and a compiler that wants to inline, or to know what a call may
 * change, must first find the functions that reach it. Olin Shivers
 * called it control-flow analysis (1988) and gave the family its
 * names: 0-CFA is the member that keeps one answer a variable,
 * whatever the call that led there; k-CFA tells apart the last k
 * calls, and costs accordingly.
 *
 * reframe:
 * A function passed around is a pointer passed around: Shivers's
 * question about Scheme is Lars Andersen's about C (1994), which
 * variables may hold the address of which objects, and one set of
 * rules answers both; that is why the facts above are a C
 * analysis's and nothing was written for ML but this module. That
 * such an analysis is a few lines of Datalog, a relation a fact
 * and the fixpoint the engine's work, was shown at scale by John
 * Whaley and Monica Lam (2004), whose rules for Java the author's
 * pointer.dl follows.
 *
 * References: Olin Shivers, "Control flow analysis in Scheme" (PLDI
 * 1988); Lars Ole Andersen, "Program Analysis and Specialization for
 * the C Programming Language" (his thesis, Copenhagen, 1994), chapter
 * 4; John Whaley and Monica Lam, "Cloning-based context-sensitive
 * pointer alias analysis using binary decision diagrams" (PLDI
 * 2004); mini-cc's Facts.mli, the same relations from C. *)

(* a fact's argument: a name, or a number (an argument's position) *)
type arg = Sym of string | Num of int

(* each fact as it is made, besides its line in the text: mini-analyze's,
 * its facts given to Datalog as values *)
val added : (string -> arg list -> unit) ref

(* Whether a unit (by its name) has code the facts follow; true unless
 * set. What a unit without one is given may be called from there. *)
val has_body : (string -> bool) ref

(* a unit's facts, a line each: its file (where its functions'
 * attributes are, Annotations.functions), its name, its items resolved *)
val unit_ : string -> string -> Scope.item list -> string
