(* tiny-kernel's capabilities as tiny-ml and mini-ml compile them: a
 * cap is (), what it may reach said by OCaml's types alone, which
 * host/kcap/Kcap.ml has (see its .mli). An object type here is one
 * type, whatever it names: < Kcap.switch; .. > is read without
 * Kcap.switch. *)

(* [main f] calls f with all the caps; a second call fails *)
(* all the caps, the boot's, the scheduler's *)
type all = < >

val main : (all -> 'a) -> 'a
