module T = Texts

(* The words of v's text, counted: Not_found when there is none. *)
let count (v : TextView.t) : int =
  let n = ref 0 and inside = ref false in
  for i = v.org to T.length v.text - 1 do
    match T.get v.text i with
    | ' ' | '\n' -> inside := false
    | _ when not !inside -> incr n; inside := true
    | _ -> ()
  done;
  try if !n = 0 then raise Not_found else !n with Exit -> 42
