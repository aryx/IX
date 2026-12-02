(* See Kinds.mli *)

(* See Nowhere.mli, reported *)

let helper x = x

(* a string's "(*" opens no comment *)
let s = "(* Other.in_string() *)"
let c = '"'

(* after the char '"' above, still a comment: Other.after_char(),
 * reported (* and nested: Other.nested(), reported *) *)
let good x y = x + y
let fresh x = x
let too_many x = x
let fewer x y = x + y
let traced _ = false
let pause _ _ = ()
let after x = x
let command _ _ = ()
let remove x = x
let refs = ()
