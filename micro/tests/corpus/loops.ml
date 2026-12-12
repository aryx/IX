(* while and for loops over refs. *)
let collatz (n : int) : int =
  let n = ref n and steps = ref 0 in
  while !n <> 1 do
    n := if !n mod 2 = 0 then !n / 2 else (3 * !n) + 1;
    incr steps
  done;
  !steps

let () =
  for i = 1 to 10 do
    print_int (collatz i);
    print_char ' '
  done;
  print_newline ();
  for i = 1 to 5 do print_int (6 - i) done;
  print_newline ();
  let total = ref 0 in
  for i = 1 to 100 do total := !total + i done;
  print_int !total;
  print_newline ();
  let i = ref 10 in
  decr i;
  while !i > 0 do i := !i - 3 done;
  print_int !i;
  print_newline ()
