(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Mlinternal.mli *)

let cut (parts : string option list) (s : string) : string list option =
  let n = String.length s in
  let at l i = i + String.length l <= n && String.sub s i (String.length l) = l in
  let rec find l i =
    if i + String.length l > n then None else if at l i then Some i else find l (i + 1) in
  let piece a b = String.sub s a (b - a) in
  (* pos: where the next part starts; pending: where a name started,
   * waiting for the literal that ends it *)
  let rec go parts pos pending acc =
    match parts, pending with
    | [], None -> if pos = n then Some (List.rev acc) else None
    | [], Some a -> Some (List.rev (piece a n :: acc))
    | [ Some l ], Some a ->
        let e = n - String.length l in
        if e >= a && at l e then Some (List.rev (piece a e :: acc)) else None
    | Some l :: rest, Some a -> (
        match find l a with
        | Some i -> go rest (i + String.length l) None (piece a i :: acc)
        | None -> None)
    | Some l :: rest, None ->
        if at l pos then go rest (pos + String.length l) None acc else None
    | None :: rest, None -> go rest pos (Some pos) acc
    | None :: _, Some _ -> None
  in
  go parts 0 None []

let hex n =
  let digit d = String.make 1 (String.get "0123456789abcdef" d) in
  let rec go n acc = if n = 0 then acc else go (n lsr 4) (digit (n land 15) ^ acc) in
  if n = 0 then "0" else go n ""

let quoted s = "\"" ^ String.escaped s ^ "\""

let pad left zero w s =
  let n = String.length s in
  if n >= w then s
  else if left then s ^ String.make (w - n) ' '
  else if not zero then String.make (w - n) ' ' ^ s
  else if n > 0 && s.[0] = '-'
  then "-" ^ String.make (w - n) '0' ^ String.sub s 1 (n - 1)
  else String.make (w - n) '0' ^ s
