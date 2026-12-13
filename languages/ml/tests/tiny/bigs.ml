(* big strings (64 KB or more: never copied by the collector, in their
 * own area when the runtime has one, TinyML_test.sh's heap 64): one
 * kept and changed across many collections, others made and dropped,
 * so that the area's chunks are freed and used again *)
let sum b =
  let s = ref 0 in
  for i = 0 to Bytes.length b - 1 do
    if i mod 997 = 0 then s := !s + Char.code (Bytes.get b i)
  done;
  !s

let () =
  let a = Bytes.make 66000 'a' and b = Bytes.make 1000 'b' in
  let junk = ref [] in
  for round = 1 to 40 do
    let t = Bytes.make (65536 + (round * 100)) (Char.chr (48 + (round mod 10))) in
    Bytes.set t 12345 'x';
    if Bytes.get t 12345 <> 'x' || Bytes.get t 0 <> Char.chr (48 + (round mod 10))
    then print_endline "bad";
    Bytes.set a (round * 100) 'A';
    for i = 1 to 100 do junk := [ i; round ] :: !junk done;
    if round mod 5 = 0 then junk := []
  done;
  let d = Bytes.sub_string a 65990 10 ^ Bytes.sub_string b 0 10 in
  print_int (sum a); print_char ' ';
  print_int (sum b); print_char ' ';
  print_string d; print_char ' ';
  print_int (List.length !junk); print_newline ()
