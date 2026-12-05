(* mini-analyze -dead on [@@allow]: a report on the binding's lines is
 * left out when the allow names -dead, kept when another analysis *)

let used x = x + 1

(* dead, and said so *)
let unused x = x + 3

(* dead, accepted: the whole analysis *)
let kept_for_later x = x * 2
[@@allow "dead: the next stage's, plan_x.md"]

(* dead, the allow another analysis's: still reported *)
let not_this_one x = x - 1
[@@allow "swallowed: no swallowed here"]

let () = print_int (used 1)
