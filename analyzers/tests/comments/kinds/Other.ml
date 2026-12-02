let exists x = x
let value = 0
type t = { a : int }
type opaque = int
module Sub = struct let inner x = x end

(* not in Other.mli: Kinds.mli's comment names it all the same *)
let hidden x = x
