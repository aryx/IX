(* A buffer: text built by appending, then read back. *)
let csv (rows : string list list) : string =
  let b = Buffer.create 16 in
  List.iter
    (fun row ->
      List.iteri
        (fun i cell ->
          if i > 0 then Buffer.add_char b ',';
          Buffer.add_string b cell)
        row;
      Buffer.add_char b '\n')
    rows;
  Buffer.contents b

let () =
  let s = csv [ [ "a"; "b" ]; [ "1"; "2"; "3" ]; [] ] in
  print_string s;
  print_int (String.length s);
  print_newline ()
