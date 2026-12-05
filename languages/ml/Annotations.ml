(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Annotations.mli *)

let tailcalls : (Ast.span, unit) Hashtbl.t = Hashtbl.create 16
let tailrecs : (Ast.span, unit) Hashtbl.t = Hashtbl.create 16
let zero_allocs : (Ast.span, unit) Hashtbl.t = Hashtbl.create 16
let inlines : (Ast.span, unit) Hashtbl.t = Hashtbl.create 16
let unboxed_floats : (Ast.span, unit) Hashtbl.t = Hashtbl.create 16
let raises : (string, string) Hashtbl.t = Hashtbl.create 16
let functions : (string * Ast.span, string) Hashtbl.t = Hashtbl.create 16
let allows : (string, int * int * string) Hashtbl.t = Hashtbl.create 16
let warnings_off : (Ast.span, int list) Hashtbl.t = Hashtbl.create 16

(* the warnings a [@@warning "..."]'s text turns off: -8, -8-11, +a-8 *)
let off (text : string) : int list =
  match String.split_on_char '-' text with
  | [] -> []
  | _ :: offs ->
      List.filter_map (fun s ->
        let n = ref 0 in
        while !n < String.length s && s.[!n] >= '0' && s.[!n] <= '9' do incr n done;
        int_of_string_opt (String.sub s 0 !n)) offs

let silenced (span : Ast.span) (ws : int list) : bool =
  match Hashtbl.find_opt warnings_off span with
  | Some off -> List.exists (fun w -> List.mem w off) ws
  | None -> false

let known =
  [ (* the checked annotations, and what the analyses read *)
    "tailrec"; "zero_alloc"; "inline"; "unboxed_float"; "raise"; "for_testing"; "no_raise"; "allow";
    (* mlpp's *)
    "deriving"; "class"; "instance";
    (* OCaml's *)
    "unboxed"; "noalloc"; "warning"; "ocaml.warning"; "immediate"; "deprecated"; "ocaml.deprecated";
    "specialise"; "untagged"; "alert"; "ocaml.alert" ]

let has (name : string) (attrs : Ast.attribute list) : bool =
  List.exists (fun (a : Ast.attribute) -> a.aname = name) attrs
