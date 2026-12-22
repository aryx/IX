(* A ref of any type: it could be given ints and read as strings. The
 * constants and the functions before it may be of any type. *)
let none : 'a list = []
let pair : 'a list * 'b option = (none, None)
let id : 'a -> 'a = fun x -> x

let r : 'a list ref = ref []
