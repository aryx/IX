(* Lists and polymorphic functions, written here rather than taken
 * from List, so that the compiler's own code is what runs. *)
let rec map (f : 'a -> 'b) (l : 'a list) : 'b list =
  match l with [] -> [] | x :: rest -> f x :: map f rest

let rec fold_left (f : 'a -> 'b -> 'a) (acc : 'a) (l : 'b list) : 'a =
  match l with [] -> acc | x :: rest -> fold_left f (f acc x) rest

let rev (l : 'a list) : 'a list = fold_left (fun acc x -> x :: acc) [] l

let rec range (a : int) (b : int) : int list =
  if a > b then [] else a :: range (a + 1) b

let print_list (l : int list) : unit =
  print_string "[";
  List.iteri
    (fun i x ->
      if i > 0 then print_string "; ";
      print_int x)
    l;
  print_string "]\n"

let () =
  let l = range 1 10 in
  print_list l;
  print_list (map (fun x -> x * x) l);
  print_list (rev l);
  print_int (fold_left ( + ) 0 l);
  print_newline ();
  print_list (l @ [ 11; 12 ]);
  print_list (List.filter (fun x -> x mod 2 = 0) l);
  print_int (List.length (List.map string_of_int l));
  print_newline ();
  print_string (String.concat ", " (map string_of_int (List.rev [ 1; 2; 3 ])));
  print_newline ();
  print_list (List.sort compare [ 5; 3; 9; 1; 7 ]);
  if List.mem 3 l && not (List.exists (fun x -> x > 10) l) then
    print_string "mem and exists\n"
