(* A value less general than its interface says: the interface's 'a
 * is any type, the module's only int. *)
let id (x : 'a) : 'a = x + 0
