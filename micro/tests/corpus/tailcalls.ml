(* Deep recursion: a tail call a million times deep, which must not
 * grow the stack, and a recursion ten thousand deep, which does. *)
let rec count (n : int) (acc : int) : int =
  if n = 0 then acc else count (n - 1) (acc + 1)

let rec even (n : int) : bool = if n = 0 then true else odd (n - 1)
and odd (n : int) : bool = if n = 0 then false else even (n - 1)

let rec sum (n : int) : int = if n = 0 then 0 else n + sum (n - 1)

let () =
  print_int (count 1000000 0);
  print_newline ();
  print_string (if even 100001 then "even\n" else "odd\n");
  print_int (sum 10000);
  print_newline ()
