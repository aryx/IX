(* Variants: an expression's tree, evaluated and printed; options. *)
type expr =
  | Num of int
  | Var of string
  | Add of expr * expr
  | Mul of expr * expr
  | Neg of expr
  | Let of string * expr * expr

let rec eval (env : (string * int) list) (e : expr) : int =
  match e with
  | Num n -> n
  | Var x -> List.assoc x env
  | Add (a, b) -> eval env a + eval env b
  | Mul (a, b) -> eval env a * eval env b
  | Neg a -> -eval env a
  | Let (x, a, b) -> eval ((x, eval env a) :: env) b

let rec show (e : expr) : string =
  match e with
  | Num n -> string_of_int n
  | Var x -> x
  | Add (a, b) -> "(" ^ show a ^ " + " ^ show b ^ ")"
  | Mul (a, b) -> show a ^ " * " ^ show b
  | Neg a -> "-" ^ show a
  | Let (x, a, b) -> "let " ^ x ^ " = " ^ show a ^ " in " ^ show b

let find (x : string) (env : (string * int) list) : int option =
  try Some (List.assoc x env) with Not_found -> None

type color = Red | Green | Blue

let name (c : color) : string =
  match c with Red -> "red" | Green -> "green" | Blue -> "blue"

let () =
  let e = Let ("x", Add (Num 3, Num 4), Mul (Var "x", Neg (Var "x"))) in
  print_string (show e);
  print_string " = ";
  print_int (eval [] e);
  print_newline ();
  (match find "y" [ ("y", 42) ] with
   | Some n -> print_int n
   | None -> print_string "none");
  (match find "z" [] with Some _ -> () | None -> print_string " none");
  print_newline ();
  List.iter (fun c -> print_string (name c ^ " ")) [ Red; Green; Blue ];
  print_newline ()
