(* Buffers: OCaml's Buffer, the functions u-IX uses. *)
type t

val create : int -> t
val length : t -> int
val add_char : t -> char -> unit
val add_string : t -> string -> unit
val contents : t -> string
