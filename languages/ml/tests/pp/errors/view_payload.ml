(* expected-pp: view_payload.ml:4: [%view f p]: a function applied to a pattern expected *)
(* a view of no function: the payload a pattern alone *)

let f x = match x with [%view (Some n)] -> n | _ -> 0
