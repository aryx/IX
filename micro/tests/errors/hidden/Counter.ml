(* count_ ends in _: it is this module's own. *)
let count_ : int ref = ref 0

let next () : int = count_ := !count_ + 1; !count_
