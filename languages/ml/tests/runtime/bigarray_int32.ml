(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* A Bigarray.Array1 of int32s, its elements unboxed, 4 bytes each:
 * Typing's big_int32s and Lower's word access at 4 times the index,
 * where the type is known; the runtime's ml_bigarray_get and set where
 * it is not (a function on any Bigarray, used on chars and on int32s).
 * Past a block's largest size (64 MB), the bounds at -1, the last index
 * and the one after, fill, and a collection in between. *)

module A = Bigarray.Array1

type words = (int32, Bigarray.int32_elt, Bigarray.c_layout) A.t
type bytes = (char, Bigarray.int8_unsigned_elt, Bigarray.c_layout) A.t

let check name f =
  match f () with
  | () -> Printf.printf "%s: no exception\n" name
  | exception Invalid_argument _ -> Printf.printf "%s: Invalid_argument\n" name

(* the kind not known here: the runtime's *)
let get_any (a : ('a, 'b, Bigarray.c_layout) A.t) (i : int) : 'a = A.get a i
let set_any (a : ('a, 'b, Bigarray.c_layout) A.t) (i : int) (v : 'a) : unit =
  A.set a i v

let sum (a : words) =
  let s = ref 0l in
  for i = 0 to A.dim a - 1 do s := Int32.add !s (A.get a i) done;
  !s

let () =
  let r : words = A.create Bigarray.int32 Bigarray.c_layout 16 in
  A.fill r 7l;
  Printf.printf "dim %d, sum %ld\n" (A.dim r) (sum r);
  A.set r 0 Int32.min_int;
  A.set r 1 (-1l);
  A.set r 15 0x12345678l;
  A.unsafe_set r 2 (Int32.add (A.get r 15) 1l);
  Printf.printf "words %ld %ld %ld %ld %ld\n" (A.get r 0) (A.get r 1)
    (A.unsafe_get r 2) (A.get r 3) (A.get r 15);
  Printf.printf "sum %ld\n" (sum r);
  set_any r 4 100l;
  Printf.printf "any %ld %ld\n" (get_any r 4) (get_any r 15);
  let c : bytes = A.create Bigarray.char Bigarray.c_layout 8 in
  A.fill c 'x';
  set_any c 3 'y';
  Printf.printf "any chars %c %c %d\n" (get_any c 0) (get_any c 3) (A.dim c);
  check "get -1" (fun () -> ignore (A.get r (-1)));
  check "get 15" (fun () -> ignore (A.get r 15));
  check "get 16" (fun () -> ignore (A.get r 16));
  check "set 16" (fun () -> A.set r 16 0l);
  check "any get 16" (fun () -> ignore (get_any r 16));
  check "any set -1" (fun () -> set_any r (-1) 0l);
  let n = 16 * 1024 * 1024 in
  let big : words = A.create Bigarray.int32 Bigarray.c_layout n in
  A.fill big 0l;
  A.set big 0 1l;
  A.set big (n / 2) 2l;
  A.set big (n - 1) (-3l);
  Gc.full_major ();
  let l = List.init 1000 (fun i -> Bytes.make 1000 (Char.chr (i land 0xff))) in
  Gc.full_major ();
  Printf.printf "big %d: %ld %ld %ld %ld, %d\n" (A.dim big) (A.get big 0)
    (A.get big (n / 2)) (A.get big (n - 1)) (sum big) (List.length l);
  check "big get n-1" (fun () -> ignore (A.get big (n - 1)));
  check "big get n" (fun () -> ignore (A.get big n))
