(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * Hash tables: OCaml's Hashtbl, the functions u-IX uses.
 *)

(* Buckets of (key, value) lists, keys hashed by their contents (an int
 * or a string; a tuple or a constructor by its first field). The
 * number of buckets is fixed: a table grows by its lists. *)
type ('a, 'b) t = { buckets : ('a * 'b) list array }

let rec hash_value (x : 'a) (depth : int) : int =
  if is_int_ x then magic_ x land 0x1fffffff
  else if tag_ x == 252 then begin
    let h = ref 0 in
    for i = 0 to field_ x 0 - 1 do
      h := ((!h * 31) + byte_ (magic_ x) i) land 0xffffff
    done;
    !h
  end
  else if lt_ 0 (size_ x) && lt_ depth 4 && not (tag_ x == 247) then
    hash_value (field_ x 0) (depth + 1)
  else 0

let hash (x : 'a) : int = hash_value x 0

let create (n : int) : ('a, 'b) t = { buckets = Array.make (max n 16) [] }

let bucket (t : ('a, 'b) t) (k : 'a) : int = hash k mod Array.length t.buckets

let add (t : ('a, 'b) t) (k : 'a) (v : 'b) : unit =
  let i = bucket t k in
  t.buckets.(i) <- (k, v) :: t.buckets.(i)

let find (t : ('a, 'b) t) (k : 'a) : 'b = List.assoc k t.buckets.(bucket t k)

let mem (t : ('a, 'b) t) (k : 'a) : bool =
  List.exists (fun (k2, _) -> k2 = k) t.buckets.(bucket t k)

let replace (t : ('a, 'b) t) (k : 'a) (v : 'b) : unit =
  let i = bucket t k in
  t.buckets.(i) <- (k, v) :: List.remove_assoc k t.buckets.(i)
