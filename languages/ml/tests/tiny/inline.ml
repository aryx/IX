(* functions that tiny-ml -Oinline makes where they are called: nested
 * ones, with values below them in registers (deep blocks and calls),
 * in a tail position (a loop of a million turns), raising to the
 * caller's handler, a parameter erased, a name of the caller's that
 * a body's free name must not see, and the arguments' effects in
 * OCaml's order, the last first *)
let k = 100
let add x y = x + y
let scale x = 10 * add x 1
let both x = (add x k, scale x)
let sign n = match n with 0 -> "zero" | n when n < 0 -> "neg" | _ -> "pos"
let check x = if x < 0 then raise Exit; x * 2
let says = ref []
let say s v = says := s :: !says; v
let rec count n acc = if n = 0 then acc else next n acc
and next n acc = count (n - 1) (acc + 1)
let step n acc = if n = 0 then acc else n + acc
let rec loop n acc = if n = 0 then acc else loop (n - 1) (step 1 acc)
let first (_ : unit) x = x

let () =
  let k = 5 in
  print_int (add k k + add 1 (scale 2) * scale 3); print_newline ();
  let a, b = both 4 in
  print_int (a + b); print_newline ();
  let t = [ add 1 1; add 2 2; scale 1; scale 2; add 5 5; scale 3; add 7 7;
             scale 4; add 9 9; scale 5; add 11 11; scale 6 ] in
  List.iter (fun x -> print_int x; print_char ' ') t; print_newline ();
  print_string (String.concat "," (List.map sign [ -2; 0; 3 ]));
  print_newline ();
  print_int (try 1 + check 4 + check (-1) with Exit -> 42); print_newline ();
  print_int (1 + check 3); print_newline ();
  print_int (add (say "a" 1) (say "b" 2));
  print_string (String.concat "" !says); print_newline ();
  print_int (count 1000 0); print_newline ();
  print_int (loop 1000000 0); print_newline ();
  print_int (first () 7 + k); print_newline ()
