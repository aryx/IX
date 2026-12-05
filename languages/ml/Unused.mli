(* The check of the unused variables, after the types: a variable bound
 * by a let, a pattern or a function's parameter, and read nowhere, is
 * an error (OCaml's warnings 26 and 27, which dune makes errors). It
 * finds the computation whose result is forgotten, the parameter a
 * function was meant to use, the name spelled two ways. A name starting
 * with _ is one meant unused, as in OCaml. The author: "I love this
 * feature and think it's almost fundamental".
 *
 * Scope's tree makes it simple: each variable is a var, with an id of
 * its own, so a use is a Evar (Local v), whatever the names around
 * it. The check gathers the variables a unit binds, in order, and the
 * ones it reads, and reports the first bound and never read.
 *
 * Left out: a toplevel value nothing uses (OCaml's warning 32), which
 * needs the unit's .mli, and which mlpp's derived printers rely on
 * being off; a for loop's index (warning 35). A binding marked
 * [@@warning "-26"] or "-27" is not checked, as in OCaml
 * (Annotations.silenced). Unlike OCaml, a recursive function read only
 * by itself counts as read.
 *
 * others:
 * OCaml warns, and dune's development profile makes the warnings
 * errors; Go refuses an unused local variable or import outright ("the
 * presence of an unused variable may indicate a bug", the Go FAQ),
 * which is this check's choice too. *)

exception Error of int * string

(* the unit's local variables checked *)
val unit_ : Scope.item list -> unit
