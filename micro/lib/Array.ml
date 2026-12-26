(*s: micro/lib/Array.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * Arrays: OCaml's Array, the functions u-IX uses. get and set check
 * their bounds (a.(i) is Array.get a i).
 *)

(*s: functions [[Array]] make and length *)
(* An array is a block of tag 0, its elements its fields. *)
external set_ : 'a array -> int -> 'a -> unit = "setidx"

let make_ (n : int) (x : 'a) : 'a array =
  if n < 0 || n > max_block_ then invalid_arg "an array's length";
  let a = alloc_ (4 * (n + 1)) (n lsl 10) in
  for i = 0 to n - 1 do set_ a i x done;
  a

let length (a : 'a array) : int = size_ a
(*e: functions [[Array]] make and length *)

(*s: functions [[Array]] get and set *)
let check_ (a : 'a array) (i : int) : unit =
  if i < 0 || i >= size_ a then invalid_arg "index out of bounds"

let get (a : 'a array) (i : int) : 'a =
  check_ a i;
  field_ a i

let set (a : 'a array) (i : int) (x : 'a) : unit =
  check_ a i;
  set_ a i x
(*e: functions [[Array]] get and set *)

(*s: functions [[Array]] public make, and init *)
let make (n : int) (x : 'a) : 'a array = make_ n x

let init (n : int) (f : int -> 'a) : 'a array =
  if n == 0 then make_ 0 (magic_ 0)
  else
    let a = make_ n (f 0) in
    for i = 1 to n - 1 do set_ a i (f i) done;
    a
(*e: functions [[Array]] public make, and init *)

(*s: functions [[Array]] iter and lists *)
let iter (f : 'a -> unit) (a : 'a array) : unit =
  for i = 0 to size_ a - 1 do f (field_ a i) done

let of_list (l : 'a list) : 'a array =
  match l with
  | [] -> make_ 0 (magic_ 0)
  | x :: _ ->
      let a = make_ (List.length l) x in
      List.iteri (fun i y -> set_ a i y) l;
      a

let to_list (a : 'a array) : 'a list =
  let l = ref [] in
  for i = 1 to size_ a do l := field_ a (size_ a - i) :: !l done;
  !l
(*e: functions [[Array]] iter and lists *)
(*e: micro/lib/Array.ml *)
