(*s: micro/lib/List.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * Lists: OCaml's List, the functions u-IX uses. sort is stable.
 *)

(*s: functions [[List]] length *)
let rec length_from_ (l : 'a list) (n : int) : int =
  match l with [] -> n | _ :: rest -> length_from_ rest (n + 1)

let length (l : 'a list) : int = length_from_ l 0
(*e: functions [[List]] length *)

(*s: functions [[List]] access *)
let hd (l : 'a list) : 'a = match l with x :: _ -> x | [] -> failwith "hd"
let tl (l : 'a list) : 'a list = match l with _ :: r -> r | [] -> failwith "tl"

let rec nth (l : 'a list) (n : int) : 'a =
  match l with
  | [] -> failwith "nth"
  | x :: rest -> if n == 0 then x else nth rest (n - 1)
(*e: functions [[List]] access *)

(*s: functions [[List]] reverse *)
let rec rev_append (l : 'a list) (acc : 'a list) : 'a list =
  match l with [] -> acc | x :: rest -> rev_append rest (x :: acc)

let rev (l : 'a list) : 'a list = rev_append l []
(*e: functions [[List]] reverse *)

(*s: functions [[List]] iter *)
let rec iter (f : 'a -> unit) (l : 'a list) : unit =
  match l with [] -> () | x :: rest -> f x; iter f rest

let rec iteri_from_ (f : int -> 'a -> unit) (i : int) (l : 'a list) : unit =
  match l with [] -> () | x :: rest -> f i x; iteri_from_ f (i + 1) rest

let iteri (f : int -> 'a -> unit) (l : 'a list) : unit = iteri_from_ f 0 l
(*e: functions [[List]] iter *)

(*s: functions [[List]] map *)
(* map and the others call f in the list's order, so let y = f x comes
 * first: OCaml computes the right of :: before its left. *)
let rec map (f : 'a -> 'b) (l : 'a list) : 'b list =
  match l with [] -> [] | x :: rest -> let y = f x in y :: map f rest

let rec mapi_from_ (f : int -> 'a -> 'b) (i : int) (l : 'a list) : 'b list =
  match l with
  | [] -> []
  | x :: rest -> let y = f i x in y :: mapi_from_ f (i + 1) rest

let mapi (f : int -> 'a -> 'b) (l : 'a list) : 'b list = mapi_from_ f 0 l
(*e: functions [[List]] map *)

(*s: functions [[List]] fold *)
let rec fold_left (f : 'a -> 'b -> 'a) (acc : 'a) (l : 'b list) : 'a =
  match l with [] -> acc | x :: rest -> fold_left f (f acc x) rest

let rec fold_right (f : 'a -> 'b -> 'b) (l : 'a list) (acc : 'b) : 'b =
  match l with [] -> acc | x :: rest -> f x (fold_right f rest acc)
(*e: functions [[List]] fold *)

(*s: functions [[List]] filter *)
let rec filter (p : 'a -> bool) (l : 'a list) : 'a list =
  match l with
  | [] -> []
  | x :: rest -> if p x then x :: filter p rest else filter p rest

let rec filteri_from_ (p : int -> 'a -> bool) (i : int) (l : 'a list) : 'a list =
  match l with
  | [] -> []
  | x :: rest ->
      let keep = p i x in
      let rest = filteri_from_ p (i + 1) rest in
      if keep then x :: rest else rest

let filteri (p : int -> 'a -> bool) (l : 'a list) : 'a list = filteri_from_ p 0 l
(*e: functions [[List]] filter *)

(*s: functions [[List]] two lists *)
let rec iter2 (f : 'a -> 'b -> unit) (a : 'a list) (b : 'b list) : unit =
  match (a, b) with
  | [], [] -> ()
  | x :: ra, y :: rb -> f x y; iter2 f ra rb
  | _ -> invalid_arg "List.iter2"

let rec map2 (f : 'a -> 'b -> 'c) (a : 'a list) (b : 'b list) : 'c list =
  match (a, b) with
  | [], [] -> []
  | x :: ra, y :: rb ->
      let z = f x y in
      z :: map2 f ra rb
  | _ -> invalid_arg "List.map2"
(*e: functions [[List]] two lists *)

(*s: functions [[List]] exists and for all *)
let rec exists (p : 'a -> bool) (l : 'a list) : bool =
  match l with [] -> false | x :: rest -> p x || exists p rest

let rec for_all (p : 'a -> bool) (l : 'a list) : bool =
  match l with [] -> true | x :: rest -> p x && for_all p rest
(*e: functions [[List]] exists and for all *)

(*s: functions [[List]] membership and association *)
let rec mem (x : 'a) (l : 'a list) : bool =
  match l with [] -> false | y :: rest -> x = y || mem x rest

let rec assoc (x : 'a) (l : ('a * 'b) list) : 'b =
  match l with
  | [] -> raise Not_found
  | (k, v) :: rest -> if k = x then v else assoc x rest

let rec assoc_opt (x : 'a) (l : ('a * 'b) list) : 'b option =
  match l with
  | [] -> None
  | (k, v) :: rest -> if k = x then Some v else assoc_opt x rest

let rec mem_assoc (x : 'a) (l : ('a * 'b) list) : bool =
  match l with [] -> false | (k, _) :: rest -> k = x || mem_assoc x rest

let rec remove_assoc (x : 'a) (l : ('a * 'b) list) : ('a * 'b) list =
  match l with
  | [] -> []
  | (k, v) :: rest -> if k = x then rest else (k, v) :: remove_assoc x rest
(*e: functions [[List]] membership and association *)

(*s: function [[List.concat]] *)
let rec concat (ls : 'a list list) : 'a list =
  match ls with [] -> [] | l :: rest -> l @ concat rest
(*e: function [[List.concat]] *)

(*s: function [[List.merge]] *)
let rec merge (cmp : 'a -> 'a -> int) (a : 'a list) (b : 'a list) : 'a list =
  match (a, b) with
  | [], _ -> b
  | _, [] -> a
  | x :: ra, y :: rb ->
      if cmp x y <= 0 then x :: merge cmp ra b else y :: merge cmp a rb
(*e: function [[List.merge]] *)

(*s: function [[List.split_]] *)
(* The first n of l and the rest; front has those taken so far,
 * reversed. *)
let rec split_ (l : 'a list) (n : int) (front : 'a list) : 'a list * 'a list =
  if n == 0 then (rev front, l)
  else
    match l with
    | [] -> (rev front, [])
    | x :: rest -> split_ rest (n - 1) (x :: front)
(*e: function [[List.split_]] *)

(*s: function [[List.sort]] *)
(* A merge sort: stable, as OCaml's. *)
let rec sort (cmp : 'a -> 'a -> int) (l : 'a list) : 'a list =
  match l with
  | [] | [ _ ] -> l
  | _ ->
      let a, b = split_ l (length l / 2) [] in
      merge cmp (sort cmp a) (sort cmp b)
(*e: function [[List.sort]] *)
(*e: micro/lib/List.ml *)
