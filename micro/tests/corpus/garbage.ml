(* The collector (micro/kernel/Heap.ml) at work: a tree and an array of
 * pairs stay live while trees of garbage are made and dropped, in
 * micro-machine's 4 MiB. Scanning the array pushes its 20000 pairs at
 * once, more than the mark stack holds, so the heap is walked again for
 * what was not scanned. *)

type tree = Leaf | Node of tree * int * tree

let rec build (depth : int) (k : int) : tree =
  if depth = 0 then Leaf
  else Node (build (depth - 1) (2 * k), k, build (depth - 1) ((2 * k) + 1))

let rec sum (t : tree) : int =
  match t with Leaf -> 0 | Node (l, k, r) -> sum l + k + sum r

let keep : (int * string) array = Array.make 20000 (0, "")

let rec check (i : int) : bool =
  i = Array.length keep
  || (fst keep.(i) = i && snd keep.(i) = string_of_int i && check (i + 1))

let () =
  let t = build 12 1 in
  for i = 0 to Array.length keep - 1 do keep.(i) <- (i, string_of_int i) done;
  let total = ref 0 in
  for round = 1 to 12 do
    total := (!total + sum (build 11 round)) mod 1000000
  done;
  print_int !total;
  print_newline ();
  print_int (sum t);
  print_newline ();
  print_endline (if check 0 then "kept" else "lost")
