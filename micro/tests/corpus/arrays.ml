(* Arrays: made, read, written, sorted in place. *)
let insertion_sort (a : int array) : unit =
  for i = 1 to Array.length a - 1 do
    let x = a.(i) in
    let j = ref (i - 1) in
    while !j >= 0 && a.(!j) > x do
      a.(!j + 1) <- a.(!j);
      decr j
    done;
    a.(!j + 1) <- x
  done

let print_array (a : int array) : unit =
  Array.iter (fun x -> print_int x; print_char ' ') a;
  print_newline ()

let () =
  let a = Array.of_list [ 5; 2; 9; 1; 5; 6; 0 ] in
  insertion_sort a;
  print_array a;
  let squares = Array.init 6 (fun i -> i * i) in
  print_array squares;
  let m = Array.make 3 0 in
  m.(1) <- 7;
  print_array m;
  let total = ref 0 in
  Array.iter (fun x -> total := !total + x) squares;
  print_int !total;
  print_newline ();
  print_array (Array.of_list (List.rev (Array.to_list squares)));
  print_int (Array.length (Array.of_list []));
  print_newline ()
