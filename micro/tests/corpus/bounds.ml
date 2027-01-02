(* The library's checks: an index outside a string, and one so big that
 * an index plus a length is past the biggest integer. (This is
 * not tiny-ml's, whose String has no index_from.) *)
let try_ (what : string) (f : unit -> unit) : unit =
  let answer =
    try f (); "no exception" with Invalid_argument _ -> "Invalid_argument"
  in
  print_string (what ^ ": " ^ answer ^ "\n")

let max : int = 536870911

let () =
  let b = Bytes.make 8 'x' in
  try_ "get" (fun () -> ignore (String.get "abc" 3));
  try_ "index_from, the end" (fun () ->
      try ignore (String.index_from "abc" 3 'z') with Not_found -> ());
  try_ "index_from, past it" (fun () ->
      ignore (String.index_from "abc" 4 'z'));
  try_ "index_from, before" (fun () ->
      ignore (String.index_from "abc" (-1) 'z'));
  try_ "sub, all" (fun () -> ignore (String.sub "abc" 0 3));
  try_ "sub, the end" (fun () -> ignore (String.sub "abc" 3 0));
  try_ "sub, past it" (fun () -> ignore (String.sub "abc" 3 1));
  try_ "sub, max" (fun () -> ignore (String.sub "abc" max 1));
  try_ "fill, max" (fun () -> Bytes.fill b max 1 'y');
  try_ "blit, from max" (fun () -> Bytes.blit b max b 0 1);
  try_ "blit, to max" (fun () -> Bytes.blit b 0 b max 1);
  print_string (Bytes.to_string b ^ "\n")
