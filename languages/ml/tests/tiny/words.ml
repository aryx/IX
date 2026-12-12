(* a word of bytes, tiny-ml's runtime's (not OCaml's: no .out of
 * ocamlopt): aligned, one load or store inline; unaligned, the
 * runtime's; the sign from bit 30, bit 31 lost; and out of bounds *)
external get_word : bytes -> int -> int = "ml_bytes_get_word"
external set_word : bytes -> int -> int -> unit = "ml_bytes_set_word"
(* their caller checks i: within the bytes here, aligned or not *)
external unsafe_get_word : bytes -> int -> int = "ml_bytes_unsafe_get_word"
external unsafe_set_word : bytes -> int -> int -> unit
  = "ml_bytes_unsafe_set_word"

let show b =
  for i = 0 to Bytes.length b - 1 do
    print_int (Char.code (Bytes.get b i)); print_char ' '
  done;
  print_newline ()

let try_get b i =
  print_string (try string_of_int (get_word b i) with _ -> "bound");
  print_char ' '

let try_set b i w =
  print_string (try set_word b i w; "ok" with _ -> "bound");
  print_char ' '

let () =
  let b = Bytes.make 16 '\000' in
  set_word b 0 0x12345678;
  set_word b 4 (-2);
  set_word b 8 max_int;
  Bytes.set b 15 (Char.chr 0xc0);
  show b;
  List.iter (fun i -> try_get b i) [ 0; 4; 8; 12; 1; 2; 3; 13; 16; -1; -4 ];
  print_newline ();
  Bytes.set b 15 (Char.chr 0x80);
  try_get b 12;
  set_word b 12 min_int;
  try_get b 12;
  print_newline ();
  set_word b 5 0x0abbccdd;
  show b;
  List.iter (fun i -> try_set b i 7) [ 12; 13; 16; -1; -4 ];
  print_newline ();
  let c = Bytes.make 6 'a' in
  List.iter (fun i -> try_get c i) [ 0; 2; 3; 4 ];
  print_newline ();
  let d = Bytes.make 8 '\000' in
  unsafe_set_word d 4 (-5);
  unsafe_set_word d 1 0x123456;
  show d;
  List.iter (fun i -> print_int (unsafe_get_word d i); print_char ' ') [ 4; 0; 1 ];
  print_newline ()
