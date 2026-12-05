(* Mlinternal: what the code tiny-ml writes calls, and no program calls
 * by name, as OCaml's Camlinternal* modules (CamlinternalFormat for
 * Printf, CamlinternalLazy for lazy). It names only Stdlib, String and
 * List, so that it costs a program nothing else. *)

(* [%s "prefix" ^ rest] (TinyML's Pp): s cut by its parts, Some a
 * literal and None a name; the names' values in their order, or None.
 * A name ends at the first occurrence of the literal after it, or at
 * the end when that literal is the last part; nothing is tried again.
 * mini-ml's mlpp gives the same meaning. *)
val cut : string option list -> string -> string list option
