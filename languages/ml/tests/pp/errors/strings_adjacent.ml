(* expected-pp: strings_adjacent.ml:5: [%s]: b right after a, where a ends is unknown *)
(* two names side by side: no literal says where the first ends *)

let f = function
  | [%s a ^ b] -> a ^ b
  | _ -> ""
