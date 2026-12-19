(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See ../Sha1.mli. This is the host's digest, in OCaml: on
 * tiny-machine, ../Sha1.ml has the C runtime's (runtime/ml/ml.c). The
 * code is lib_crypto's Sha1.ml, cut to the four functions of the .mli. *)

type t = string

(* 32-bit arithmetic in Int32, the same result where an int has 31 bits
 * (m-ix's mini-ml on arm) and where it has 63 *)
let ( +: ) = Int32.add
let ( ^: ) = Int32.logxor
let ( &: ) = Int32.logand
let ( |: ) = Int32.logor
let rol (x : int32) (n : int) : int32 =
  Int32.shift_left x n |: Int32.shift_right_logical x (32 - n)

(* the five words h after the 64-byte blocks of b *)
let blocks (h : int32 array) (b : Bytes.t) : unit =
  let w = Array.make 80 0l in
  for blk = 0 to (Bytes.length b / 64) - 1 do
    for i = 0 to 15 do w.(i) <- Bytes.get_int32_be b ((blk * 64) + (i * 4)) done;
    for i = 16 to 79 do
      w.(i) <- rol (w.(i - 3) ^: w.(i - 8) ^: w.(i - 14) ^: w.(i - 16)) 1
    done;
    let a = ref h.(0) and b' = ref h.(1) and c = ref h.(2)
    and d = ref h.(3) and e = ref h.(4) in
    for i = 0 to 79 do
      let f, k =
        if i < 20 then ((!b' &: !c) |: (Int32.lognot !b' &: !d), 0x5a827999l)
        else if i < 40 then (!b' ^: !c ^: !d, 0x6ed9eba1l)
        else if i < 60 then
          ((!b' &: !c) |: (!b' &: !d) |: (!c &: !d), 0x8f1bbcdcl)
        else (!b' ^: !c ^: !d, 0xca62c1d6l) in
      let t = rol !a 5 +: f +: !e +: k +: w.(i) in
      e := !d; d := !c; c := rol !b' 30; b' := !a; a := t
    done;
    h.(0) <- h.(0) +: !a; h.(1) <- h.(1) +: !b'; h.(2) <- h.(2) +: !c;
    h.(3) <- h.(3) +: !d; h.(4) <- h.(4) +: !e
  done

(* the last bytes, rest, of a text of len bytes, padded, then the five
 * words as 20 bytes *)
let finish (h : int32 array) (rest : string) (len : int) : t =
  let n = String.length rest in
  let padded = (n + 9 + 63) / 64 * 64 in
  let b = Bytes.make padded '\000' in
  Bytes.blit_string rest 0 b 0 n;
  Bytes.set b n '\x80';
  Bytes.set_int64_be b (padded - 8) (Int64.of_int (len * 8));
  blocks h b;
  let out = Bytes.create 20 in
  Array.iteri (fun i x -> Bytes.set_int32_be out (i * 4) x) h;
  Bytes.to_string out

(* the whole blocks digested as they come, the rest kept for the next *)
let reads (next : unit -> string) : t =
  let h = [| 0x67452301l; 0xefcdab89l; 0x98badcfel; 0x10325476l;
             0xc3d2e1f0l |] in
  let len = ref 0 in
  let rec go rest =
    match next () with
    | "" -> finish h rest !len
    | s ->
        len := !len + String.length s;
        let s = rest ^ s in
        let whole = String.length s / 64 * 64 in
        blocks h (Bytes.unsafe_of_string (String.sub s 0 whole));
        go (String.sub s whole (String.length s - whole))
  in
  go ""

let string (s : string) : t =
  let given = ref false in
  reads (fun () -> if !given then "" else (given := true; s))

let to_hex (t : t) : string =
  String.concat ""
    (List.init 20 (fun i -> Printf.sprintf "%02x" (Char.code t.[i])))

let of_hex (s : string) : t =
  if String.length s <> 40 then invalid_arg "Sha1.of_hex";
  String.init 20 (fun i ->
    Char.chr (int_of_string ("0x" ^ String.sub s (i * 2) 2)))
