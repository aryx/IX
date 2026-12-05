(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Unused.mli *)

exception Error of int * string

(* the variables bound, the latest first, each with the line where it
 * is said; the ids of those read *)
let bound : (Scope.var * int) list ref = ref []
let read : (int, unit) Hashtbl.t = Hashtbl.create 256

(* while a binding marked [@@warning "-26"] or "-27" is walked: its
 * variables are not checked, its reads still count *)
let quiet = ref false

let rec bind loc (p : Scope.pattern) =
  match p with
  | _ when !quiet -> ()
  | Scope.Pvar v -> bound := (v, loc) :: !bound
  | Scope.Palias (p, v) -> bind loc p; bound := (v, loc) :: !bound
  | Scope.Pconstraint (p, _) -> bind loc p
  | Scope.Ptuple ps | Scope.Pcons (_, ps) -> List.iter (bind loc) ps
  | Scope.Precord fs -> List.iter (fun (_, p) -> bind loc p) fs
  (* (an or-pattern binds the same names on both sides) *)
  | Scope.Por (a, _) -> bind loc a
  | Scope.Pany | Scope.Pconst _ | Scope.Prange _ -> ()

let rec expr (e : Scope.expr) =
  match e.e with
  | Scope.Evar (Scope.Local v) -> Hashtbl.replace read v.vid ()
  | Scope.Evar _ | Scope.Econst _ -> ()
  | Scope.Elet (_, bs, b) -> binds bs; expr b
  | Scope.Efunction cs -> cases cs
  | Scope.Ematch (x, cs) | Scope.Etry (x, cs) -> expr x; cases cs
  | Scope.Eapply (f, es) -> expr f; List.iter expr es
  | Scope.Etuple es | Scope.Econs (_, es) | Scope.Earray es -> List.iter expr es
  | Scope.Erecord (_, fs) -> List.iter (fun (_, e) -> expr e) fs
  | Scope.Ewith (x, _, fs) -> expr x; List.iter (fun (_, e) -> expr e) fs
  | Scope.Efield (x, _) | Scope.Eassert x | Scope.Econstraint (x, _) -> expr x
  | Scope.Esetfield (a, _, b) | Scope.Eseq (a, b) | Scope.Ewhile (a, b) ->
      expr a; expr b
  | Scope.Eif (a, b, c) -> expr a; expr b; Option.iter expr c
  | Scope.Efor (_, a, b, _, c) -> expr a; expr b; expr c

(* (a case's variables said at its body's line) *)
and cases cs =
  List.iter (fun (p, g, (b : Scope.expr)) ->
    bind b.loc p; Option.iter expr g; expr b) cs

and binds bs =
  List.iter (fun (p, (e : Scope.expr)) -> walk e (fun () -> bind e.loc p)) bs

(* e and its binding's own variables (bind), quiet when it is marked *)
and walk (e : Scope.expr) bind =
  let q = !quiet in
  if Annotations.silenced e.span [ 26; 27 ] then quiet := true;
  bind (); expr e; quiet := q

let unit_ items =
  bound := [];
  Hashtbl.reset read;
  List.iter (fun (it : Scope.item) ->
    match it with
    | Scope.Ieval e -> expr e
    (* (a toplevel let's variables are the unit's values: not these) *)
    | Scope.Ivalue (_, bs, _) -> List.iter (fun (_, e) -> walk e ignore) bs
    | Scope.Iexception _ | Scope.Iexternal _ -> ()) items;
  match
    List.find_opt (fun ((v : Scope.var), _) ->
      not (Hashtbl.mem read v.vid)
      && not (String.length v.vname > 0 && v.vname.[0] = '_'))
      (List.rev !bound)
  with
  | None -> ()
  | Some (v, loc) -> raise (Error (loc, "unused variable " ^ v.vname))
