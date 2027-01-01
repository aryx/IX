(* a big string (bigs.ml) made and dropped, then a list longer than what
 * the area left to the heap (TinyML_test.sh's: 45,536 words of its
 * 65,536 in each half): the area's free words go back to the heap *)
let rec numbers n acc = if n = 0 then acc else numbers (n - 1) (n :: acc)

let () =
  print_int (Bytes.length (Bytes.make 66000 'a')); print_newline ();
  let l = numbers 16000 [] in
  print_int (List.fold_left (fun s x -> (s + x) mod 10007) 0 l);
  print_newline ()
