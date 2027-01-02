(* Strings and bytes: their length, their chars, joined, cut, built. *)
let reverse (s : string) : string =
  let n = String.length s in
  let b = Bytes.make n ' ' in
  for i = 0 to n - 1 do Bytes.set b i s.[n - 1 - i] done;
  Bytes.to_string b

let upper (s : string) : string =
  String.map
    (fun c ->
      if c >= 'a' && c <= 'z' then Char.chr (Char.code c - 32) else c)
    s

let count (c : char) (s : string) : int =
  let n = ref 0 in
  String.iter (fun d -> if d = c then incr n) s;
  !n

let () =
  let s = "hello, world" in
  print_string (reverse s ^ "\n");
  print_string (upper s ^ "\n");
  print_string (String.sub s 7 5 ^ "\n");
  print_int (String.length s);
  print_char ' ';
  print_int (count 'o' s);
  print_char ' ';
  print_int (Char.code s.[1]);
  print_newline ();
  print_int (int_of_string "1234" + 1);
  print_newline ();
  print_string (String.make 3 '*' ^ "\t|\\\"quoted\"|\n");
  print_string (string_of_int (-42) ^ "\n");
  print_string (if "abc" < "abd" && "b" > "abc" then "ordered\n" else "no\n");
  print_endline (String.concat "/" [ "usr"; "lib"; "micro" ]);
  print_int (String.index s ',');
  print_newline ()

(* the smallest integer, whose opposite does not fit in 30 bits *)
let () = print_endline (string_of_int (-536870911 - 1))
let () = print_int (int_of_string "-536870912" + 1); print_newline ()

(* between {| and |}: no escape, a quote, a bar, a new line *)
let () =
  print_endline {|a "quote", a \n that is not one, a | bar
and a second line|};
  print_int (String.length {||});
  print_newline ()
