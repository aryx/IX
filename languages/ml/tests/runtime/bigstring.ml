(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* A Bigarray.Array1 of chars past a block's largest size (16 MB on
 * arm): Lower's BigGet and BigSet, Emit's loads and stores, the
 * runtime's bigarray.c. Its bytes and its little-endian int32s, by
 * OCaml's primitives as a program declares them (Cstruct's), at both
 * ends of 64 MB, unaligned, and the bounds at -1, the last index that
 * fits and the one after; at -O0 the runtime's (ml_bigstring_get8...).
 * A collection in between: the bytes stay. *)

module A = Bigarray.Array1

type t = (char, Bigarray.int8_unsigned_elt, Bigarray.c_layout) A.t

external get32 : t -> int -> int32 = "%caml_bigstring_get32"
external set32 : t -> int -> int32 -> unit = "%caml_bigstring_set32"

let check name f =
  match f () with
  | () -> Printf.printf "%s: no exception\n" name
  | exception Invalid_argument _ -> Printf.printf "%s: Invalid_argument\n" name

let () =
  let n = 64 * 1024 * 1024 in
  let a : t = A.create Bigarray.char Bigarray.c_layout n in
  A.fill a '\000';
  Printf.printf "dim %d\n" (A.dim a);
  A.set a 0 'a';
  A.set a (n - 1) 'z';
  A.set a (n / 2) 'm';
  Printf.printf "bytes %c %c %c %d\n" (A.get a 0) (A.get a (n / 2)) (A.get a (n - 1))
    (Char.code (A.unsafe_get a 1));
  List.iter (fun (i, v) -> set32 a i v; Printf.printf "set32 %d %ld: %ld\n" i v (get32 a i))
    [ (4, 0x12345678l); (n - 4, -1l); (n - 7, 0x7fffffffl); (17 * 1024 * 1024 + 1, 0x80000000l) ];
  Printf.printf "bytes of %d: %d %d %d %d\n" (n - 7)
    (Char.code (A.get a (n - 7))) (Char.code (A.get a (n - 6)))
    (Char.code (A.get a (n - 5))) (Char.code (A.get a (n - 4)));
  Gc.full_major ();
  let l = List.init 1000 (fun i -> Bytes.make 1000 (Char.chr (i land 0xff))) in
  Gc.full_major ();
  Printf.printf "after collections: %ld %ld %c %d\n" (get32 a 4) (get32 a (17 * 1024 * 1024 + 1))
    (A.get a (n / 2)) (List.length l);
  check "get -1" (fun () -> ignore (A.get a (-1)));
  check "get n-1" (fun () -> ignore (A.get a (n - 1)));
  check "get n" (fun () -> ignore (A.get a n));
  check "set n" (fun () -> A.set a n 'x');
  check "get32 -1" (fun () -> ignore (get32 a (-1)));
  check "get32 n-4" (fun () -> ignore (get32 a (n - 4)));
  check "get32 n-3" (fun () -> ignore (get32 a (n - 3)));
  check "set32 n-3" (fun () -> set32 a (n - 3) 0l);
  let small : t = A.create Bigarray.char Bigarray.c_layout 3 in
  A.fill small 'q';
  check "small get32 0" (fun () -> ignore (get32 small 0));
  Printf.printf "small %c %d\n" (A.get small 2) (A.dim small)
