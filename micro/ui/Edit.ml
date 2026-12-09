(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Edit.mli
 *)

let open_ (env : Cap.t) (file : string) : unit =
  let s = try Files.read env.disk file with Not_found -> "" in
  let t = if Doc.is_doc file then Doc.read s else Texts.create s in
  let v = Viewers.open_ file t 0 in
  v.body.ocaml <- Syntax.is_ocaml file

let look (l : Texts.look) : unit =
  match !Frames.selection with
  | None -> failwith "Edit.look: no selection"
  | Some f ->
      let a, z = f.sel in
      Texts.set_look f.text a z l

let insert (phrase : string) : unit =
  match !Frames.selection with
  | None -> failwith "Edit.insert: no selection"
  | Some f ->
      let e : Texts.element = Command.value phrase "Texts.element" in
      Texts.insert_element f.text (fst f.sel) { e with made = phrase }

let store (env : Cap.t) : int =
  match Viewers.current () with
  | None -> failwith "Edit.store: no viewer"
  | Some { handler = Some _; _ } -> failwith "Edit.store: an application"
  | Some v ->
      let t = v.body.text in
      let s = if Doc.is_doc v.name then Doc.write t else Texts.contents t in
      Files.write env.disk v.name s;
      String.length s
