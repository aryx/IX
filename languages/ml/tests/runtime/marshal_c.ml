(* Marshal's two writers and readers, the runtime's C (marshal.c) and
 * lib_core's ML (Marshal.ml_to_string, Marshal.ml_from_string): the
 * same bytes for every value, each reading what the other wrote, the
 * same exceptions; values of every kind, shared ones and cycles, large
 * strings (outside the halves), many collections between *)

type t = Leaf | Int of int | Str of string | Pair of t * t | Many of t array
       | Fl of float | I64 of int64 | I32 of int32 | Floats of Float.Array.t
type cyc = { id : int; mutable next : cyc option }

let seed = ref 12345
let rand (n : int) : int =
  seed := (!seed * 1103515245 + 12345) land 0x3fffffff;
  (!seed lsr 4) mod n

let rec gen (depth : int) (pool : t array) : t =
  match if depth = 0 then rand 3 else rand 11 with
  | 0 -> Leaf
  | 1 -> Int (rand 100000 - 50000)
  | 2 -> Str (String.make (rand 300) (Char.chr (97 + rand 26)))
  | 3 | 4 -> Pair (gen (depth - 1) pool, gen (depth - 1) pool)
  | 5 -> Many (Array.init (rand 12) (fun _ -> gen (depth - 1) pool))
  | 6 -> Fl (float_of_int (rand 1000) /. 7.0)
  | 7 -> I64 (Int64.of_int (rand 1000000 - 500000))
  | 8 -> I32 (Int32.of_int (rand 1000 - 500))
  | 9 -> Floats (Float.Array.init (rand 5) (fun i -> float_of_int i *. 0.5))
  | _ -> pool.(rand (Array.length pool))

let same (v : 'a) (flags : Marshal.extern_flags list) : bool =
  let c = Marshal.to_string v flags and ml = Marshal.ml_to_string v flags in
  c = ml
  && (Marshal.from_string ml 0 : 'a) = v
  && (Marshal.ml_from_string c 0 : 'a) = v

(* the exception's text, or "none" *)
let raised (f : unit -> 'a) : string =
  match f () with
  | _ -> "none"
  | exception Failure s -> "Failure " ^ s
  | exception Invalid_argument s -> "Invalid_argument " ^ s

let () =
  (* integers of every size, this machine's largest too *)
  let ints = [ 0; 63; 64; -1; 127; -128; 128; 32767; -32769; 1 lsl 29; -(1 lsl 30); max_int; min_int ] in
  Printf.printf "ints %b\n" (List.for_all (fun n -> same n []) ints);
  let strs = List.map (fun n -> String.make n 'x') [ 0; 1; 31; 32; 255; 256; 70000 ] in
  Printf.printf "strings %b\n" (List.for_all (fun s -> same s []) strs);
  Printf.printf "floats %b\n" (same (3.5, -0.0, 1e300, [| 1.5; 2.5 |], Float.Array.make 300 0.25) []);
  Printf.printf "boxed %b\n" (same (1L, -1L, 0x1234_5678L, 7l, -7l, Int32.min_int, Int64.max_int) []);
  (* random trees whose subtrees are shared, with and without sharing *)
  let ok = ref true in
  for i = 1 to 300 do
    let pool = Array.init 8 (fun _ -> gen 3 [| Leaf |]) in
    let v = gen (2 + i mod 6) pool in
    if not (same v [] && same (v, pool) [] && same v [ Marshal.No_sharing ]) then ok := false
  done;
  Printf.printf "trees %b\n" !ok;
  (* a cycle: read back, it is a cycle again *)
  let a = { id = 1; next = None } in
  let b = { id = 2; next = Some a } in
  a.next <- Some b;
  let c = Marshal.to_string a [] in
  let a' : cyc = Marshal.from_string c 0 and a'' : cyc = Marshal.ml_from_string c 0 in
  let cycle (x : cyc) =
    match x.next with
    | Some y -> (match y.next with Some z -> z == x | None -> false)
    | None -> false in
  Printf.printf "cycle %b %b %b\n" (c = Marshal.ml_to_string a []) (cycle a') (cycle a'');
  (* a long list (no deep stack), and a large string (outside the
   * halves), read back many times between other blocks *)
  (* (by a loop: List.init's recursion is deeper than Plan 9's stack) *)
  let rec up (i : int) (acc : int list) = if i < 0 then acc else up (i - 1) (i * 3 :: acc) in
  let long = up 99999 [] in
  let big = String.make (5 * 1024 * 1024) 'b' in
  let s = Marshal.to_string (long, big) [] in
  let kept = ref [] in
  for i = 1 to 20 do
    let (l, g) = (Marshal.from_string s 0 : int list * string) in
    if i mod 5 = 0 then kept := (l, g) :: !kept;
    ignore (List.init 20000 (fun j -> j))
  done;
  Printf.printf "long %b %b %d\n" (s = Marshal.ml_to_string (long, big) [])
    (List.for_all (fun (l, g) -> l = long && g = big) !kept) (List.length !kept);
  (* the same exceptions *)
  let f = fun x -> x + 1 in
  Printf.printf "closure %b\n" (raised (fun () -> Marshal.to_string f []) = raised (fun () -> Marshal.ml_to_string f []));
  (* (not a header whose data is shorter than its values: the ML reads
   * on past it, the C says it is truncated) *)
  let bad = [ "nonsense, not marshalled"; String.sub s 0 30 ] in
  List.iter (fun b ->
    let c = raised (fun () -> (Marshal.from_string b 0 : int list))
    and m = raised (fun () -> (Marshal.ml_from_string b 0 : int list)) in
    Printf.printf "bad %b %s\n" (c = m) c) bad
