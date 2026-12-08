(* Recursion on ints, and the printing of ints. *)
let rec fact (n : int) : int = if n = 0 then 1 else n * fact (n - 1)

let rec fib (n : int) : int = if n < 2 then n else fib (n - 1) + fib (n - 2)

let () =
  for i = 0 to 12 do
    print_int i;
    print_string "! = ";
    print_int (fact i);
    print_newline ()
  done;
  print_string "fib 20 = ";
  print_int (fib 20);
  print_newline ();
  print_int (7 / 2); print_char ' ';
  print_int (-7 / 2); print_char ' ';
  print_int (7 mod 3); print_char ' ';
  print_int (-7 mod 3); print_char ' ';
  print_int (0x10 lor 3); print_char ' ';
  print_int (12 land 10); print_char ' ';
  print_int (12 lxor 10); print_char ' ';
  print_int (1 lsl 10); print_char ' ';
  print_int (-16 asr 2); print_char ' ';
  print_int (max 3 9 - min 3 9); print_char ' ';
  print_int (abs (-5));
  print_newline ()
