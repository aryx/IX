(* mini-analyze -bugs on [@@allow]: a silenced Sys_error reported, and
 * the same accepted by its rule's word *)

let run (f : unit -> int) : int =
  let code = try f () with _ -> 1 in
  code

let run_quietly (f : unit -> int) : int =
  let code = try f () with _ -> 1 in
  code
[@@allow "swallowed: the caller prints its own message on 1"]

let line (file : string) () : int =
  let c = open_in file in
  print_string (input_line c);
  0

let () =
  let a = run (line "a") in
  let b = run_quietly (line "b") in
  print_int (a + b)
