(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Prof.mli *)

let on = ref false
let period = ref 1024
let left = ref 1024
let counts : (int, int ref) Hashtbl.t = Hashtbl.create 4096

let start ~every = on := true; period := every; left := every

(* the calls, every one (not sampled): (site, target) and how many,
 * mini-5i -prof's arcs. The instruction after a call is its target,
 * unless it is the call's next one (a conditional call not taken); a
 * call through a register is two instructions (via: the jump's
 * address, passed through, see Prof.mli). *)
let arcs : (int * int, int ref) Hashtbl.t = Hashtbl.create 4096
let call_at = ref (-1)
let via = ref (-1)

let call site ~through = call_at := site; via := through

let arrive pc =
  if pc <> !via then begin
    (if pc <> !call_at + 4 && pc <> !via + 4 then
       match Hashtbl.find_opt arcs (!call_at, pc) with Some n -> incr n | None -> Hashtbl.add arcs (!call_at, pc) (ref 1));
    call_at := -1;
    via := -1
  end

(* a countdown, not a modulo: the sampling costs a decrement and a test *)
let tick pc =
  if !call_at >= 0 then arrive pc;
  decr left;
  if !left = 0 then begin
    left := !period;
    match Hashtbl.find_opt counts pc with
    | Some n -> incr n
    | None -> Hashtbl.add counts pc (ref 1)
  end

let contents () =
  let l = Hashtbl.fold (fun pc n acc -> (pc, !n) :: acc) counts [] in
  let l = List.sort (fun (_, a) (_, b) -> compare b a) l in
  String.concat "" (List.map (fun (pc, n) -> Printf.sprintf "%x %d\n" pc n) l)
  ^ String.concat "" (Hashtbl.fold (fun (site, target) n acc -> Printf.sprintf "call %x %x %d\n" site target !n :: acc) arcs [])
