(* conditions that tiny-ml -Obranch compiles as jumps: each comparison
 * of ints and chars, negative ones too, in an if, a while and a guard;
 * && and || nested, with not, and their side effects in order *)
let says = ref []
let say s b = says := s :: !says; b

let rels a b =
  (if a < b then "<" else "") ^ (if a <= b then "<=" else "")
  ^ (if a > b then ">" else "") ^ (if a >= b then ">=" else "")
  ^ (if a = b then "=" else "") ^ (if a <> b then "<>" else "")
  ^ (if not (a < b) then "!<" else "")

let classify n =
  match n with
  | n when n < 0 && n > -10 -> "small negative"
  | n when n < 0 || n > 1000 -> "far"
  | 0 -> "zero"
  | n when not (n mod 2 = 0) -> "odd"
  | _ -> "even"

let () =
  List.iter (fun (a, b) -> print_string (rels a b); print_char ' ')
    [ (1, 2); (2, 1); (3, 3); (-5, 4); (4, -5); (-7, -7); (max_int, min_int) ];
  print_newline ();
  print_string (if 'a' < 'b' && 'z' >= 'y' then "chars" else "no");
  print_newline ();
  List.iter (fun n -> print_string (classify n); print_string ", ")
    [ -3; -30; 0; 7; 8; 2000 ];
  print_newline ();
  let i = ref 0 and s = ref 0 in
  while !i < 10 && not (!s > 20) do s := !s + !i; incr i done;
  print_int !i; print_char ' '; print_int !s; print_newline ();
  if say "a" true && (say "b" false || say "c" true) && not (say "d" false)
  then print_string "yes" else print_string "no";
  if say "e" false || say "f" false || (say "g" true && say "h" true)
  then print_string " yes" else print_string " no";
  if (say "i" true || say "j" true) && say "k" false
  then print_string " yes" else print_string " no";
  print_newline ();
  List.iter print_string (List.rev !says);
  print_newline ()
