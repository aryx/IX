(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Edit.mli
 *)

let open_ (env : Cap.t) (file : string) : unit =
  let s = try Files.read env.disk file with Not_found -> "" in
  ignore (Viewers.open_ file (Texts.create s) 0)

let store (env : Cap.t) : int =
  match Viewers.current () with
  | None -> failwith "Edit.store: no viewer"
  | Some { handler = Some _; _ } -> failwith "Edit.store: an application"
  | Some v ->
      let s = Texts.contents v.body.text in
      Files.write env.disk v.name s;
      String.length s
