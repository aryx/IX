(* Bytes.make and String.make, filled a word at a time by tiny-ml's
 * runtime: every length from 0 to 13, around a word's 4 bytes and
 * the padding byte after the last, and a long one; each byte and the
 * length checked *)
let check (n : int) (c : char) : bool =
  let b = Bytes.make n c in
  let ok = ref (Bytes.length b = n) in
  for i = 0 to n - 1 do if Bytes.get b i <> c then ok := false done;
  let s = String.make n c in
  !ok && String.length s = n && Bytes.to_string b = s

let () =
  for n = 0 to 13 do
    print_string (if check n 'x' && check n (Char.chr 255) then "ok" else "bad");
    print_char ' '
  done;
  print_newline ();
  print_string (if check 10003 'q' then "ok" else "bad");
  print_newline ();
  print_string (String.make 7 '-'); print_newline ()
