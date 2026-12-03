(* Fun: a subset of OCaml's module (see Stdlib.mli). [protect finally
 * work] is work (), then finally (), whether work ends or raises.
 * finally comes first and without its label, as OCaml's
 * protect ~finally work written without it (tiny-ml has no labels);
 * an exception that finally raises is not wrapped in Finally_raised. *)
val protect : (unit -> unit) -> (unit -> 'a) -> 'a
