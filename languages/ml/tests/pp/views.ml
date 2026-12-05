(* mlpp's [%view f p]: the clause's value given to f, f's result matched
 * by p; when it does not match, the next clause is tried, as when a
 * pattern does not *)

(* a command line's options, each number read once, by the view (no
 * result type, which tiny-ml, which runs this file too, has not) *)
type opts = { rate : int; seed : int; ports : (int * int) list }
exception Bad of string

let rec options o args =
  match args with
  | [] -> o
  | "-rate" :: [%view int_of_string_opt (Some n)] :: rest when n > 0 && n <= 1000 ->
      options { o with rate = n } rest
  | "-seed" :: [%view int_of_string_opt (Some n)] :: rest -> options { o with seed = n } rest
  | "-forward" :: [%view String.split_on_char ':' [ a; b ]] :: rest -> (
      match int_of_string_opt a, int_of_string_opt b with
      | Some a, Some b -> options { o with ports = (a, b) :: o.ports } rest
      | _ -> raise (Bad ("bad ports: " ^ a ^ ":" ^ b)))
  | arg :: _ -> raise (Bad ("bad option: " ^ arg))

let show o args =
  try
    let o = options o args in
    Printf.sprintf "rate %d seed %d ports %s" o.rate o.seed
      (String.concat "," (List.map (fun (a, b) -> Printf.sprintf "%d:%d" a b) o.ports))
  with Bad m -> m

(* a lookup in a table, f with an argument of its own (the value is f's
 * last argument: List.assoc_opt, the key first, would not do); a
 * pattern of no name; a view in each of two places of a tuple *)
let env = Hashtbl.create 8
let () = Hashtbl.replace env "x" 1; Hashtbl.replace env "y" 2

let describe pair =
  match pair with
  | [%view Hashtbl.find_opt env (Some a)], [%view Hashtbl.find_opt env (Some b)] -> Printf.sprintf "both: %d" (a + b)
  | [%view Hashtbl.find_opt env (Some a)], _y -> Printf.sprintf "first: %d" a
  | _, [%view Hashtbl.find_opt env None] -> "second unknown"
  | _ -> "second only"

(* f called once per clause tried, its result kept for the body; the
 * guard calls the same function, which matches with a cell of its own *)
let calls = ref 0
let counted s = incr calls; int_of_string_opt s

let rec total l =
  match l with
  | [%view counted (Some n)] :: rest when total rest >= 0 -> n + total rest
  | _ :: rest -> total rest
  | [] -> 0

let () =
  let t = total [ "1"; "x"; "20" ] in
  print_endline (Printf.sprintf "total %d, f called %d times" t !calls)

let () =
  let o = { rate = 0; seed = 0; ports = [] } in
  List.iter (fun args -> print_endline (show o args))
    [ [ "-rate"; "10"; "-seed"; "3" ]; [ "-rate"; "5000" ]; [ "-seed"; "x" ];
      [ "-forward"; "80:8080"; "-forward"; "1:2" ]; [ "-forward"; "80" ] ];
  List.iter (fun p -> print_endline (describe p)) [ ("x", "y"); ("x", "z"); ("z", "w"); ("z", "y") ]
