(* A function less general than its signature says: 'a is any type,
 * x + 0 wants an int. *)
let id (x : 'a) : 'a = x + 0
