(* Strings: OCaml's String, the functions u-IX uses. get and sub check
 * their bounds. *)
val length : string -> int
val get : string -> int -> char
val make : int -> char -> string
val init : int -> (int -> char) -> string
val sub : string -> int -> int -> string
val map : (char -> char) -> string -> string
val iter : (char -> unit) -> string -> unit
val index : string -> char -> int
val contains : string -> char -> bool
val split_on_char : char -> string -> string list
val equal : string -> string -> bool
val concat : string -> string list -> string
