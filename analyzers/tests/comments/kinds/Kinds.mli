(* Each report of mini-analyze -comments, and what it leaves alone *)

(* [good x y]: its name and arguments, the val's *)
val good : int -> int -> int

(* [renamed x]: a header left by a rename: reported *)
val fresh : int -> int

(* [too_many a b c]: more arguments than arrows: reported *)
val too_many : int -> int

(* [fewer x]: fewer is the function it returns *)
val fewer : int -> int -> int

(* [pause p line] stops p: one comment for a group, naming any of it *)
val traced : int -> bool
val pause : int -> string -> unit

val after : int -> int
(* [nothing_here x]: right under a val, its doc as OCaml's stdlib
 * writes them: not a header *)

(* [command t "A B C"]: a string is one argument *)
val command : int -> string -> unit

(* [m] alone is a variable as often: not a header *)
val remove : int -> int

(* Other.exists() is there; Other.gone() is not, reported; Nounit.f()
 * names no unit, reported; Kinds.helper(), the unit's own private one,
 * is there; Other.gone () with a space is code quoted, not a name;
 * Other.Sub.inner() is in a module of Other's; Other.value() is no
 * function, reported; Other.hidden() is in Other.ml alone, a private
 * one, there *)
val refs : unit

(* Other.t# and Other.opaque# are types there, Other.t#a a field;
 * Other.t#b is not a field, Other.gone# not a type, both reported;
 * Kinds.local# is the unit's own; a # alone, # 1, is not a name; nor is
 * a URL's anchor, Help.html#people, its unit unknown *)
val types : unit

type local = int
