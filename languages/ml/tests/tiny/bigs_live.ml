(* the first big string (bigs.ml), which makes the area: what was live
 * before is still there after, though enough is kept then, across
 * collections, to be written over it if it was lost *)
let rec numbers n = if n = 0 then [] else string_of_int n :: numbers (n - 1)

let () =
  let before = numbers 300 in
  let a = Bytes.make 66000 'a' in
  let after = numbers 5000 in
  for i = 1 to 100 do ignore (numbers 300) done;
  print_endline (if before = numbers 300 then "before: kept" else "before: lost");
  print_int (Bytes.length a + List.length after); print_newline ()
