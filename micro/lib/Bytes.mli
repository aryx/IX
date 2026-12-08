(* Bytes: strings that may be written, the same blocks as strings. *)
val length : bytes -> int
val make : int -> char -> bytes
val get : bytes -> int -> char
val set : bytes -> int -> char -> unit

(* fill b at n c: the n bytes from at become c. *)
val fill : bytes -> int -> int -> char -> unit
val to_string : bytes -> string
val of_string : string -> bytes
