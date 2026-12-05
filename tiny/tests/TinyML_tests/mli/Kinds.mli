(* Kinds, for TinyML_test.sh: its types written once, here, and taken
 * by Kinds.ml's type t = [%mli] *)
type kind = File | Dir of int
type 'a entry = { name : string; kind : kind; extra : 'a }
type 'a pair = 'a * 'a
val size : 'a entry -> int
val both : int pair -> int
