(* tiny-ml's optimizations, each switchable: -O3 all of them (tiny/'s
 * Buildfiles' MLOPT), -O<name> one, -O0 none, the default. Without them
 * tiny-ml is its simple compiler, on which every program runs too:
 * each makes faster code of the same program. They are gathered here,
 * as mini-ml's languages/ml/opti/ and mini-cc's languages/c/opti/, but
 * those are passes on their stack machine's code alone, while most of
 * tiny-ml's are choices made where the code is made: Compile asks
 * on() at the four places where one may make other code, the tree's
 * pass and the lowering's instructions are here.
 *
 * - funs: fun x -> function ..., or fun x -> fun y -> e, is one
 *   function of all the parameters, as OCaml makes it, not a closure
 *   allocated at each call of the first. A pass on the tree, before
 *   the types (old: Parser's, always).
 * - known: a function whose code is known (a let of a fun, a unit's
 *   function by its interface) called with all its arguments is a
 *   direct call of its code, not a call through its closure one
 *   argument at a time, by the curry functions (Link's
 *   ml_curry<n>_<k>).
 * - static: a closure that captures nothing is a block of the data,
 *   made once, not allocated where the function is defined; a toplevel
 *   function is then a symbol, not a global of its unit's table.
 * - erase: a toplevel function's parameter whose type is a
 *   capability's, an object's (<>, or a name for it:
 *   Types.erased_params()), is left out, since its value is always ()
 *   (Kcap's and TinyLibSystem's main give caps ()). A direct call does
 *   not pass it, the body reads it as (), and the function's closure
 *   runs a wrapper of all the arguments, lab_w (erasing_entry()), that
 *   drops it and calls the body. Without it, tiny-kernel's typed
 *   memory areas cost 7% to 9% of its instructions
 *   (tests/KernelSpeed_test.sh, plan_tiny_ml_erasure.md).
 * - alloc: a block taken from the heap inline, the runtime's ml_alloc
 *   called only to collect (old: always, 14% of make self's
 *   instructions, plan_tiny_self_speed.md).
 * - index: String.length, s.[i], Bytes.set, Array.length, a.(i) and a.(i) <- v
 *   inline, the index checked against the block's header, the runtime
 *   called only for the error (a call for each byte was a quarter of the time a
 *   browser took to read a page, plan_tiny_browser.md; the array's
 *   calls half of quicksort's instructions). The runtime's
 *   ml_bytes_get_word and set_word too, a word of bytes, which a
 *   program declares as externals: one load or store when the index is
 *   a multiple of 4 (micro-machine's words were 65% of its
 *   instructions on t-IX).
 * - switch: a match on the constructors of a type of 4 or more jumps
 *   through a table to the first clause that may match, instead of
 *   testing each clause in turn (Compile's switch(), Machine's Switch).
 *   The clauses still test their patterns, so guards and clauses that
 *   fail fall through as before.
 * - branch: the condition of an if, a while or a guard as jumps, not a
 *   bool made then tested: a comparison of integers one branch
 *   (Machine's Jrel, by branches() on the function's code), && and ||
 *   jumps on each side (Compile's jump_when). A bool made and tested was
 *   5 instructions more for each comparison, and micro-machine on t-IX
 *   tests its addresses at each word.
 * - inline: a call of a known small function of its unit, with no free
 *   variable, not recursive and not ending by raising, made as its body
 *   (Compile's inline), the values below it held in the frame as a
 *   call's (Machine's Hold). micro-machine's words read and written
 *   (get, set, push, pop) were each a call with its frame; its step on
 *   t-IX 22% fewer instructions, for 22% more code.
 * - apply: a closure whose arity is not known given n arguments at
 *   once, its code called with them when its arity is n (Machine's
 *   Apply), as OCaml's caml_applyN; given one at a time, the closure
 *   made a partial one for each but the last, allocated (List's
 *   fold_left, a sort's comparison, at each element).
 * - shift: x lsl k, lsr k or asr k, k a constant, one instruction on the
 *   tagged x and one to tag it again (Machine's Shift), not the count
 *   loaded and untagged.
 * - tuple: let (a, b) = e, e a tuple on each of its branches (if, ;,
 *   let), its parts each in its slot, no block made and read back
 *   (Compile's into).
 *
 * An external's parameters of type <> are never passed, with or
 * without erase: the machine's function does not take them (KRaw's
 * peekb caps area a is kruntime.c's peekb a). That is what such an
 * external means (Compile's app), not an optimization.
 *
 * What they save, in instructions run by tiny-cpu -s, programs of
 * languages/ml/tests/tiny/ (TinyML_test.sh, KEEP=1, -O0 then -O3):
 * -O0 runs 57% more on strings.ml, 101% on closures.ml, 166% on
 * arrays.ml, 217% on loops.ml and 679% on lists.ml. A program at -O0
 * also keeps all its units' code: each unit's init allocates its
 * closures, which name every function, so tiny-lk leaves nothing out.
 *
 * Units compiled with and without them link together: a unit's
 * interface says each of its functions' arity and erased parameters,
 * which a direct call follows, and a call through a closure gives every
 * argument, as the closure's code takes them.
 *)

(* The optimizations' names, in the order above; the ones on. *)
val passes : string list
val enabled : string list ref

(* [on name]: whether the optimization is on. [select o]: -O<o> taken,
 * 3 all of them, 0 none, a name that one too; false if o is none of
 * them. *)
val on : string -> bool
val select : string -> bool

(* funs: the unit's items, their functions of functions made one *)
val funs : (Tree.item * int) list -> (Tree.item * int) list
val expr : Tree.expr -> Tree.expr

(* erase: start_unit() before a unit's types; erasure(), given to
 * Types.type_unit(), notes each toplevel function's erased parameters
 * once its item is typed; erased_of() gives them, by the function's
 * parameters' list (the same one, ==, as in the tree), [] when none is
 * or erase is off; erasing_entry lab n er is the code of the closure
 * of lab, of n parameters, er erased: the others passed to lab. *)
val erased : (string list * bool list) list ref
val start_unit : unit -> unit
val erasure : Tree.item -> (string * Tree.ty) list -> unit
val erased_of : string list -> bool list
val erasing_entry : Machine.sym -> int -> bool list -> Machine.ir list

(* alloc and index: an instruction lowered, inline when they are on,
 * else by Machine.instruction() *)
val instruction : Machine.state -> Machine.ir -> unit

(* branch: a function's code, each comparison then jump on its bool one
 * Jrel, a jump on not b one on b; the code as is when branch is off *)
val branches : Machine.ir list -> Machine.ir list
