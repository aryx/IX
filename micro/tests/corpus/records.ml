(* Records: fields read, mutable fields written, a copy with one field
 * changed, fields in patterns. *)
type point = { x : int; y : int }

type account = { owner : string; mutable balance : int; history : int list }

let add (p : point) (q : point) : point = { x = p.x + q.x; y = p.y + q.y }

let show (p : point) : string =
  "(" ^ string_of_int p.x ^ ", " ^ string_of_int p.y ^ ")"

let deposit (a : account) (n : int) : unit = a.balance <- a.balance + n

let on_axis (p : point) : bool =
  match p with { x = 0; _ } | { y = 0; _ } -> true | _ -> false

let () =
  let p = { x = 1; y = 2 } in
  let q = { p with y = 10 } in
  print_string (show (add p q));
  print_newline ();
  let a = { owner = "ann"; balance = 10; history = [] } in
  deposit a 5;
  deposit a 7;
  print_string a.owner;
  print_string " ";
  print_int a.balance;
  print_newline ();
  let { x; y } = q in
  print_int (x * y);
  print_newline ();
  List.iter
    (fun p -> print_string (if on_axis p then "axis " else "off "))
    [ { x = 0; y = 3 }; { x = 2; y = 0 }; { x = 1; y = 1 } ];
  print_newline ()
