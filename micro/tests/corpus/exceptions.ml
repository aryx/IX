(* Exceptions: raised and caught, with arguments, through calls, again
 * raised, and the library's own. *)
exception Found of int

exception Stop

let find_first (p : int -> bool) (l : int list) : int option =
  try
    List.iter (fun x -> if p x then raise (Found x)) l;
    None
  with Found x -> Some x

let rec depth (n : int) : int = if n = 0 then raise Stop else 1 + depth (n - 1)

let safe_div (a : int) (b : int) : string =
  try string_of_int (a / b) with Division_by_zero -> "division by zero"

let classify (n : int) : string =
  try
    if n < 0 then invalid_arg "negative";
    if n > 100 then failwith "too big";
    "ok"
  with
  | Invalid_argument m -> "invalid: " ^ m
  | Failure m when m = "too big" -> "failure: " ^ m

let () =
  (match find_first (fun x -> x > 3) [ 1; 5; 2; 8 ] with
   | Some x -> print_int x
   | None -> print_string "none");
  print_newline ();
  (try ignore (depth 1000) with Stop -> print_string "stopped\n");
  print_string (safe_div 7 2 ^ " " ^ safe_div 1 0 ^ "\n");
  List.iter (fun n -> print_string (classify n ^ "\n")) [ 5; -1; 200 ];
  (try
     try raise Not_found with Not_found -> raise (Failure "again")
   with Failure m -> print_string (m ^ "\n"));
  (try ignore (List.assoc 3 [ (1, "a") ]) with Not_found -> print_string "not found\n");
  let r = ref 0 in
  (try
     for i = 1 to 10 do
       r := i;
       if i = 4 then raise Exit
     done
   with Exit -> ());
  print_int !r;
  print_newline ()
