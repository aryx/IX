(* closures of arities not known where they are called, given all
 * their arguments (tiny-ml -Oapply: their code at once when the arity
 * is that of the call, else one argument at a time): exact arities up
 * to 10, a closure of arity 1 that returns one, a partial application
 * given the rest, a closure with free variables, and tail calls
 * through closures, a million deep *)
let rec apply2 f a b = f a b  (* (rec: not inlined, f not known) *)
let rec apply3 f a b c = f a b c
let sub a b = a - b
let add3 a b c = a + b + c
let one a = fun b -> a * b
let ten a b c d e f g h i j = a + b + c + d + e + f + g + h + i + j
let rec down (k : int -> int -> int) n acc =
  if n = 0 then acc else k (n - 1) (acc + 1)
let rec loop n acc = down loop n acc

let () =
  print_int (apply2 sub 10 3); print_char ' ';
  print_int (apply3 add3 1 2 3); print_char ' ';
  print_int (apply2 one 6 7); print_char ' ';
  print_int (apply2 (add3 100) 20 3); print_char ' ';
  let base = 1000 in
  print_int (apply2 (fun a b -> base + a - b) 5 2); print_char ' ';
  let t = ten in
  print_int (t 1 2 3 4 5 6 7 8 9 10); print_char ' ';
  print_int (List.fold_left ( + ) 0 [ 1; 2; 3; 4 ]); print_char ' ';
  print_int (loop 1000000 0); print_newline ()
