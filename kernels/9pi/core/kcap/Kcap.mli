(* mini-9pi's capabilities as mini-ml compiles them: a cap is (), what
 * it may reach said by OCaml's types alone, which checked/Kcap.ml has
 * (see its .mli). An object type here is one type, whatever it names:
 * < Kcap.user; .. > is read without Kcap.user, as lib_core's Cap.mli
 * says of Cap's. *)

(* all the caps, Main's *)
type all = < >

(* [main f] calls f with all the caps; a second call fails *)
val main : (all -> 'a) -> 'a
