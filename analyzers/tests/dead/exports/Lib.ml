(* -exports: what Lib.mli gives out that only Lib uses. helper is
 * called by api alone: the .mli need not say it; api and table are
 * Main's; unused nobody's, dead (-dead says it); shown named only by
 * Main's dead function, used live by Lib alone *)
let helper (x : int) : int = x + 1
let api (x : int) : int = helper x * 2
let table : int list = [ 1; 2 ]
let unused (x : int) : int = x
let shown (x : int) : string = string_of_int x
let () = print_string (shown 1)
