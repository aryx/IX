(* exceptions nobody raises: Used raised and caught; Caught_only and
 * Not_found caught in g, which nothing reached from it can raise (a
 * handler that cannot run); Unused declared only; Built_dead raised by
 * a dead function only. Failure is int_of_string's, the library's code
 * read with the program *)
exception Used of string
exception Caught_only
exception Unused
exception Built_dead of int

let f (x : int) : int = if x > 0 then raise (Used "pos") else x

let g () = try f 1 with Used _ -> 0 | Caught_only -> 1 | Not_found -> 2

let dead () = raise (Built_dead 3)

let () = print_int (g ()); print_int (try int_of_string "x" with Failure _ -> 0)
