(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Common.mli *)

let ( ||| ) o default = match o with Some x -> x | None -> default

(* options in sequence: let* x = e in body is None when e is, else body
 * with its value *)
let ( let* ) = Option.bind

type blob = string

(* similar to Failure (and failwith), but Failure is more for stdlib
 * errors while Error is more for program errors (and might also
 * be more mini-analyzer -exn friendly
 *)
exception Error of string

let error s = raise (Error s)

module List_ = struct
  let split_on (sep : 'a) (xs : 'a list) : 'a list list =
    let rec go cur acc = function
      | [] -> List.rev (List.rev cur :: acc)
      | x :: rest when x = sep -> go [] (List.rev cur :: acc) rest
      | x :: rest -> go (x :: cur) acc rest in
    if xs = [] then [] else go [] [] xs
end

module String_ = struct
  let drop_prefix (s : string) (n : int) : string =
    if n >= String.length s then "" else String.sub s n (String.length s - n)

  let cut (c : char) (s : string) : (string * string) option =
    match String.index_opt s c with
    | Some i ->
        Some (String.sub s 0 i, String.sub s (i + 1) (String.length s - i - 1))
    | None -> None
end
