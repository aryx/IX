(* The program's last module: a stack evaluates a sum, and the shapes
 * are used by Shape's names. *)
let () =
  let s = Stack.create () in
  List.iter (Stack.push s) [ 1; 2; 3; 4 ];
  let total = ref 0 in
  while Stack.size s > 0 do total := !total + Stack.pop s done;
  print_int !total;
  print_newline ();
  (try ignore (Stack.pop s) with Stack.Empty -> print_string "empty\n");
  let shapes : Shape.named list =
    [ { name = "c"; shape = Shape.Circle 2 };
      { name = "r"; shape = Shape.Rect (3, 4) } ]
  in
  List.iter
    (fun (n : Shape.named) ->
      incr Shape.counter;
      print_string (n.name ^ "=" ^ string_of_int (Shape.area n.shape) ^ " "))
    shapes;
  print_int !Shape.counter;
  print_newline ()
