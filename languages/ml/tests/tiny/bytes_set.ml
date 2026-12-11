(* bytes written and read back: Bytes.set and Bytes.get, inline in
 * tiny-ml's -O3 code, at the first and the last byte, a byte above 127,
 * and an index out of bounds on either side, caught *)
let () =
  let b = Bytes.make 9 '.' in
  Bytes.set b 0 'a';
  Bytes.set b 8 'z';
  Bytes.set b 4 (Char.chr 200);
  for i = 1 to 3 do Bytes.set b i (Char.chr (Char.code 'a' + i)) done;
  print_string (Bytes.sub_string b 0 4); print_newline ();
  print_int (Char.code (Bytes.get b 4)); print_newline ();
  print_char (Bytes.get b 8); print_newline ();
  print_int (Bytes.length b); print_newline ();
  let bad i =
    try Bytes.set b i 'x'; print_string "set"
    with Invalid_argument _ -> print_string "out of bounds"
  in
  bad 9; print_newline ();
  bad (-1); print_newline ();
  bad 1000000; print_newline ();
  print_string (Bytes.sub_string b 5 4); print_newline ()
