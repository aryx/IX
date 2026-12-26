(*s: micro/lib/Hashtbl.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * Hash tables: OCaml's Hashtbl, the functions u-IX uses.
 *
 * dropped:
 * Against OCaml's Hashtbl: the resize, the bucket array never growing,
 * so a table holding many more keys than its buckets is slower, its
 * lists long; and the bindings that hide one another (add), replace
 * keeping one per key.
 *)

(*s: type [[Hashtbl.t]] *)
(* Buckets of (key, value) lists, keys hashed by their contents (an int
 * or a string; a tuple or a constructor by its first field). *)
type ('a, 'b) t = { buckets : ('a * 'b) list array }
(*e: type [[Hashtbl.t]] *)

(*s: functions [[Hashtbl]] hash *)
let rec hash_value_ (x : 'a) (depth : int) : int =
  match () with
  | _ when is_int_ x -> magic_ x land 0x1fffffff
  | _ when is_string_ x ->
      let h = ref 0 in
      for i = 0 to field_ x 0 - 1 do
        h := ((!h * 31) + byte_ (magic_ x) i) land 0xffffff
      done;
      !h
  | _ when size_ x > 0 && depth < 4 && not (is_closure_ x) ->
      hash_value_ (field_ x 0) (depth + 1)
  | _ -> 0

let hash (x : 'a) : int = hash_value_ x 0
(*e: functions [[Hashtbl]] hash *)

(*s: functions [[Hashtbl]] create and find a bucket *)
let create (n : int) : ('a, 'b) t = { buckets = Array.make (max n 16) [] }

let bucket_ (t : ('a, 'b) t) (k : 'a) : int = hash k mod Array.length t.buckets
(*e: functions [[Hashtbl]] create and find a bucket *)

(*s: functions [[Hashtbl]] operations *)
let find (t : ('a, 'b) t) (k : 'a) : 'b = List.assoc k t.buckets.(bucket_ t k)

let mem (t : ('a, 'b) t) (k : 'a) : bool =
  List.mem_assoc k t.buckets.(bucket_ t k)

let replace (t : ('a, 'b) t) (k : 'a) (v : 'b) : unit =
  let i = bucket_ t k in
  t.buckets.(i) <- (k, v) :: List.remove_assoc k t.buckets.(i)

let remove (t : ('a, 'b) t) (k : 'a) : unit =
  let i = bucket_ t k in
  t.buckets.(i) <- List.remove_assoc k t.buckets.(i)

let find_opt (t : ('a, 'b) t) (k : 'a) : 'b option =
  List.assoc_opt k t.buckets.(bucket_ t k)
(*e: functions [[Hashtbl]] operations *)

(*s: function [[Hashtbl.fold]] *)
(* fold f t init: f k v on each binding, in no order. *)
let fold (f : 'a -> 'b -> 'c -> 'c) (t : ('a, 'b) t) (init : 'c) : 'c =
  let acc = ref init in
  t.buckets |> Array.iter (fun (b : ('a * 'b) list) ->
    b |> List.iter (fun ((k, v) : 'a * 'b) -> acc := f k v !acc)
  );
  !acc
(*e: function [[Hashtbl.fold]] *)
(*e: micro/lib/Hashtbl.ml *)
