(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Env.mli *)

open Common

type t = {
  vars : (string, string list) Hashtbl.t;
  fns : (string, Ast.cmd) Hashtbl.t;
  flags : (char, unit) Hashtbl.t;
  (* export's, until a variable or a function changes *)
  mutable exported : string array option;
}

let create () =
  { vars = Hashtbl.create 101; fns = Hashtbl.create 17; flags = Hashtbl.create 7;
    exported = None }

let get t name = Hashtbl.find_opt t.vars name ||| []

let raw_set t name v =
  t.exported <- None;
  if v = [] then Hashtbl.remove t.vars name else Hashtbl.replace t.vars name v

(* $path and $PATH are the same list, written two ways (plan9port's,
 * for Unix's programs: on Plan 9 there is $path only) *)
let set t name v =
  raw_set t name v;
  match name with
  | _ when Sys.os_type = "Plan9" -> ()
  | "path" -> raw_set t "PATH" (if v = [] then [] else [ String.concat ":" v ])
  | "PATH" -> raw_set t "path" (List.concat_map (String.split_on_char ':') v)
  | _ -> ()

let local t name v f =
  let saved = Hashtbl.find_opt t.vars name in
  set t name v;
  Fun.protect f ~finally:(fun () -> set t name (saved ||| []))

let status t = String.concat "" (get t "status")
let set_status t s = raw_set t "status" [ s ]
let ok t = String.for_all (fun c -> c = '0' || c = '|') (status t)

let fn t name = Hashtbl.find_opt t.fns name
let set_fn t name c =
  t.exported <- None;
  match c with Some c -> Hashtbl.replace t.fns name c | None -> Hashtbl.remove t.fns name
let vars t = Hashtbl.fold (fun k v acc -> (k, v) :: acc) t.vars [] |> List.sort compare

let flag t c = Hashtbl.mem t.flags c
let set_flag t c on = if on then Hashtbl.replace t.flags c () else Hashtbl.remove t.flags c

let import t (env : string array) =
  Procs.split_env env |> List.iter (fun (name, v) ->
    if String.length name > 3 && String.sub name 0 3 = "fn#" then
      (* the function's body, as whatis prints it *)
      match Parser.parse_string v with
      | c -> set_fn t (String.sub name 3 (String.length name - 3)) (Some c)
      | exception _ -> ()
    else set t name (String.split_on_char '\001' v))

(* opti: kept until a change: each command's fork and exec ask for it
 * (Eval.fork's update of /env, then the exec), and it joins every
 * variable (mk's $LOCAL is 20 KB) and prints every function: a fork's
 * heap 36% larger in self-quick, its pages each a cost of the fork
 * (plan_9pi_self_speed.md, 2026-11-30). old: made at each call *)
let rec export t : string array =
  match t.exported with
  | Some e -> e
  | None -> let e = export_now t in t.exported <- Some e; e

and export_now t =
  let vars =
    Hashtbl.fold (fun k v acc -> if v = [] then acc else (k ^ "=" ^ String.concat "\001" v) :: acc) t.vars []
  in
  (* plan9port's rc ends a function's value with a newline, and needs it *)
  let fns = Hashtbl.fold (fun k c acc -> ("fn#" ^ k ^ "=" ^ Show_ast.to_string Show_ast.cmd c ^ "\n") :: acc) t.fns [] in
  Array.of_list (List.sort compare vars @ List.sort compare fns)
