(* Closures: counters with their own state, currying, partial
 * application, functions composed and returned. *)
let make_counter (start : int) : unit -> int =
  let n = ref start in
  fun () ->
    incr n;
    !n

let compose (f : 'b -> 'c) (g : 'a -> 'b) : 'a -> 'c = fun x -> f (g x)

let add3 (a : int) (b : int) (c : int) : int = a + b + c

let twice (f : 'a -> 'a) (x : 'a) : 'a = f (f x)

let () =
  let c1 = make_counter 0 and c2 = make_counter 100 in
  ignore (c1 ());
  ignore (c1 ());
  print_int (c1 () + c2 ());
  print_newline ();
  let add10 = add3 4 6 in
  print_int (add10 5);
  print_newline ();
  let inc_then_double = compose (fun x -> x * 2) (fun x -> x + 1) in
  print_int (inc_then_double 20);
  print_newline ();
  print_int (twice (twice (fun x -> x + 3)) 0);
  print_newline ();
  let fs = List.map (fun i -> fun x -> x + i) [ 1; 2; 3 ] in
  print_int (List.fold_left (fun acc f -> f acc) 0 fs);
  print_newline ();
  let k = 7 in
  let rec loop (i : int) (acc : int) : int =
    if i = 0 then acc else loop (i - 1) (acc + k)
  in
  print_int (loop 6 0);
  print_newline ()
