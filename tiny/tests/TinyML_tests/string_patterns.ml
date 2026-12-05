(* mlpp's [%s "prefix" ^ rest] (mini-ml's pp/Pp, tiny-ml's TinyML/Pp):
 * a string cut by its parts, a literal or a name; a name ends at the
 * next literal's first occurrence, or at the end when that literal is
 * the last part *)

let kind = function
  | [%s "prim:" ^ name] -> "a primitive, " ^ name
  | [%s name ^ ".ml"] -> "a unit, " ^ name
  | [%s name ^ "[" ^ locks ^ "]"] -> Printf.sprintf "%s, locks %s" name locks
  | [%s _user ^ "@" ^ host] -> "a host, " ^ host
  | [%s "<" ^ _tag ^ ">"] -> "a tag"
  | [%s "-"] -> "a dash alone"
  | s -> "other, " ^ s

(* inside another pattern, with a guard that uses a name, an int *)
let position = function
  | Some [%s file ^ ":" ^ (line : int)] when line > 0 -> Printf.sprintf "%s, line %d" file line
  | Some [%s file ^ ":" ^ _line] -> Printf.sprintf "%s, not a line" file
  | Some _ | None -> "none"

(* two in one clause, a key and its value *)
let pair = function
  | [ [%s "x=" ^ (x : int)]; [%s "y=" ^ (y : int)] ] -> Printf.sprintf "(%d, %d)" x y
  | _ -> "no pair"

(* a name between two literals, the first's first occurrence; and a
 * literal of several characters *)
let arrow = function
  | [%s a ^ " -> " ^ b ^ ";"] -> Printf.sprintf "[%s] to [%s]" a b
  | _ -> "no arrow"

let () =
  List.iter (fun s -> print_endline (kind s))
    [ "prim:caml_equal"; "Pp.ml"; "a.ml.ml"; "x.mlfoo"; "w[rw]"; "w[]x"; "pad@host"; "<p>"; "<>"; "<"; "-"; "--"; "" ];
  List.iter (fun s -> print_endline (position s)) [ Some "Pp.ml:12"; Some "Pp.ml:0"; Some "Pp.ml:x"; Some "a:b:3"; None ];
  List.iter (fun l -> print_endline (pair l)) [ [ "x=1"; "y=-2" ]; [ "x=1"; "y=" ]; [ "y=1"; "x=2" ] ];
  List.iter (fun s -> print_endline (arrow s)) [ "a -> b;"; "a -> b -> c;"; "a -> b"; " -> ;" ]
