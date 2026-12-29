(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* ix: the author's playground's apps/office/file_menu/File_menu.ml; its capabilities have Cap.env too (the store's directory is read in the environment) and Cap.exit (Exit, ix's item), menu_in's items are said, where they were optional (items); export, ix's (the bytes are the application's); the store is Store, every platform's here, where it was Playground_platform's (docs/plans/done/plan_office.md) *)
open Playground

(* See File_menu.mli *)

type caps = < Cap.env ; Cap.open_in ; Cap.open_out ; Cap.readdir ; Cap.exit >
type kind = { magic : string; extension : string }

type dialog =
  | Closed
  (* the name being typed *)
  | Saving_as of string
  (* the documents of this kind, and the one selected *)
  | Opening of string list * int option
  (* ix: the files of other kinds (a picture's), and the one selected *)
  | Choosing of string list * int option
  (* ix: New, Open... or Exit, asked of a document not saved *)
  | Discarding of string
  (* ix: Save As onto a name the store has: that name *)
  | Replacing of string

(* ix: [kept], the application's version of the document as last
   saved, opened or started; None with no document (a start screen) *)
type t = { name : string option; dialog : dialog; said : string; was : string list; kept : int option }

let start = { name = None; dialog = Closed; said = ""; was = []; kept = None }
let items = [ "File"; "New"; "Open..."; "Save"; "Save As..."; "Export"; "Exit" ]

type 'd result = Nothing | New | Opened of 'd | Chosen of string * string

let title t = match t.name with Some n -> n | None -> "untitled"
let said t = t.said
let busy t = t.dialog <> Closed

let with_extension kind name =
  let e = kind.extension in
  if Filename.check_suffix name e then name else name ^ e

let kept ~(version : int) t = { t with kept = Some version }
let modified ~(version : int) t = match t.kept with Some v -> v <> version | None -> false

let save (caps : caps) kind ~current ~version name t =
  let bytes = Saved.to_string ~magic:kind.magic (current ()) in
  Store.store caps name bytes;
  { t with name = Some name; dialog = Closed; said = Printf.sprintf "saved %s, %d bytes" name (String.length bytes); kept = Some version }

let open_ (caps : caps) kind name t =
  match Option.bind (Store.fetch caps name) (Saved.of_string ~magic:kind.magic) with
  (* (its version the application's to say, kept()) *)
  | Some d -> ({ t with name = Some name; dialog = Closed; said = "opened " ^ name; kept = None }, Opened d)
  | None -> ({ t with dialog = Closed; said = Printf.sprintf "%s: not a %s document" name (List.hd (String.split_on_char ' ' kind.magic)) }, Nothing)

(* the command, what is not saved already asked of *)
let carry_out (caps : caps) kind ~current ~version item t =
  match item with
  | "New" -> ({ start with said = "" }, New)
  | "Open..." ->
      let names = List.filter (fun n -> Filename.check_suffix n kind.extension) (Store.stored caps) in
      ({ t with dialog = Opening (names, None) }, Nothing)
  | "Save" -> (match t.name with Some name -> (save caps kind ~current ~version name t, Nothing) | None -> ({ t with dialog = Saving_as "" }, Nothing))
  | "Save As..." -> ({ t with dialog = Saving_as (match t.name with Some n -> Filename.remove_extension n | None -> "") }, Nothing)
  | "Export" ->
      let name = with_extension kind (title t) in
      let bytes = Saved.to_string ~magic:kind.magic (current ()) in
      Store.export caps name bytes;
      ({ t with said = Printf.sprintf "exported %s, %d bytes" name (String.length bytes) }, Nothing)
  (* ix: the program ends; the playground's menu has no Exit, a
   * browser's tab or a window's box closing its programs (the author,
   * 2026-10-09: "in the menu can you add an Exit entry") *)
  | "Exit" -> CapStdlib.exit caps 0
  | _ -> (t, Nothing)

(* ix: New, Open... and Exit ask first of a document not saved, as
   the Macintosh's (the playground's asked nothing; plan_fundamentals.md) *)
let command (caps : caps) kind ~current ~version item t =
  if List.mem item [ "New"; "Open..."; "Exit" ] && modified ~version t then ({ t with dialog = Discarding item; said = "" }, Nothing)
  else carry_out caps kind ~current ~version item t

let export (caps : caps) ~(extension : string) (bytes : string) t =
  let name = Filename.remove_extension (title t) ^ extension in
  Store.export caps name bytes;
  { t with said = Printf.sprintf "exported %s, %d bytes" name (String.length bytes) }

let choose (caps : caps) ~(extensions : string list) t =
  let wanted (n : string) = List.exists (fun (e : string) -> Filename.check_suffix (String.lowercase_ascii n) e) extensions in
  { t with dialog = Choosing (List.filter wanted (Store.stored caps), None) }

let say (said : string) t = { t with said }

let menu_in ~items (caps : caps) kind computer box ~current ~version t =
  let picked = Gui.menu_in computer box items 0 in
  if picked > 0 then command caps kind ~current ~version (List.nth items picked) t else (t, Nothing)

let autosave (caps : caps) kind ~current ~version t =
  match t.name with
  | Some name ->
      let bytes = Saved.to_string ~magic:kind.magic (current ()) in
      Store.store caps name bytes;
      { t with said = Printf.sprintf "%s, saved as it changes" name; kept = Some version }
  | None -> t

(* the panel, in the middle of the screen *)
let panel : Widget.box = { Widget.x = 0.; y = 60.; w = 460.; h = 330. }
let row y : Widget.box = { Widget.x = 0.; y = panel.y +. (panel.h /. 2.) -. y; w = panel.w -. 40.; h = 30. }
let button i label : Widget.box = { Widget.x = (if i = 0 then 90. else 190.); y = Widget.bottom panel +. 30.; w = 80.; h = snd (Gui.button_size label) }

let dialog (caps : caps) kind computer ~current ~version t =
  let k = computer.keyboard in
  let now = Set_.elements k.keys in
  let pressed key = List.mem key now && not (List.mem key t.was) in
  let t, result =
    match t.dialog with
    | Closed -> (t, Nothing)
    | Saving_as typed ->
        (* the name field takes the keys at once: there is nothing else
           in the dialog to type into *)
        let typed =
          if k.typed <> "" then typed ^ k.typed
          else if pressed "Backspace" && typed <> "" then String.sub typed 0 (String.length typed - 1)
          else typed
        in
        let ok = Gui.button_in ~enabled:true computer (button 0 "Save") "Save" || pressed "Enter" in
        let cancel = Gui.button_in ~enabled:true computer (button 1 "Cancel") "Cancel" || pressed "Escape" in
        let name = with_extension kind (String.trim typed) in
        if cancel then ({ t with dialog = Closed; said = "" }, Nothing)
        else if ok && String.trim typed <> "" then
          (* ix: another document of that name is asked of first *)
          if t.name <> Some name && List.mem name (Store.stored caps) then ({ t with dialog = Replacing name }, Nothing)
          else (save caps kind ~current ~version name t, Nothing)
        else ({ t with dialog = Saving_as typed }, Nothing)
    | Replacing name ->
        let ok = Gui.button_in ~enabled:true computer (button 0 "Replace") "Replace" in
        let cancel = Gui.button_in ~enabled:true computer (button 1 "Cancel") "Cancel" || pressed "Escape" in
        if cancel then ({ t with dialog = Closed; said = "" }, Nothing)
        else if ok then (save caps kind ~current ~version name t, Nothing)
        else (t, Nothing)
    | Discarding item ->
        (* no Enter: what is lost is chosen by the mouse only *)
        let ok = Gui.button_in ~enabled:true computer (button 0 "Discard") "Discard" in
        let cancel = Gui.button_in ~enabled:true computer (button 1 "Cancel") "Cancel" || pressed "Escape" in
        if cancel then ({ t with dialog = Closed; said = "" }, Nothing)
        else if ok then carry_out caps kind ~current ~version item { t with dialog = Closed }
        else (t, Nothing)
    | Opening (names, chosen) -> (
        let list_box = { (row 60.) with h = 200.; y = (row 60.).y -. 85. } in
        let chosen = if names = [] then None else Gui.list_in computer list_box names chosen in
        let ok = Gui.button_in ~enabled:(chosen <> None) computer (button 0 "Open") "Open" || (pressed "Enter" && chosen <> None) in
        let cancel = Gui.button_in ~enabled:true computer (button 1 "Cancel") "Cancel" || pressed "Escape" in
        if cancel then ({ t with dialog = Closed; said = "" }, Nothing)
        else
          match (ok, chosen) with
          | true, Some i -> open_ caps kind (List.nth names i) t
          | _ -> ({ t with dialog = Opening (names, chosen) }, Nothing))
    | Choosing (names, chosen) -> (
        (* as Opening, but for the file's bytes, which the application reads *)
        let list_box = { (row 60.) with h = 200.; y = (row 60.).y -. 85. } in
        let chosen = if names = [] then None else Gui.list_in computer list_box names chosen in
        let ok = Gui.button_in ~enabled:(chosen <> None) computer (button 0 "Insert") "Insert" || (pressed "Enter" && chosen <> None) in
        let cancel = Gui.button_in ~enabled:true computer (button 1 "Cancel") "Cancel" || pressed "Escape" in
        if cancel then ({ t with dialog = Closed; said = "" }, Nothing)
        else
          match (ok, chosen) with
          | true, Some i -> (
              let name = List.nth names i in
              match Store.fetch caps name with
              | Some bytes -> ({ t with dialog = Closed; said = "" }, Chosen (name, bytes))
              | None -> ({ t with dialog = Closed; said = name ^ ": not read" }, Nothing))
          | _ -> ({ t with dialog = Choosing (names, chosen) }, Nothing))
  in
  ({ t with was = now }, result)

let view t =
  let th = Gui.theme () in
  let frame =
    [
      rectangle (rgb 90 90 95) (panel.w +. 6.) (panel.h +. 6.) |> move (panel.x +. 4.) (panel.y -. 4.);
      rectangle th.face panel.w panel.h |> move panel.x panel.y;
    ]
  in
  let heading s = words th.text s |> move 0. (row 20.).y in
  match t.dialog with
  | Closed -> []
  | Saving_as typed ->
      let f = row 70. in
      let w = Widget.text_width ~size:th.text_size typed in
      frame
      @ [
          heading "Save the document as:";
          rectangle white f.w f.h |> move f.x f.y;
          (* from the field's left, the caret after the name *)
          words black typed |> move (Widget.left f +. 8. +. (w /. 2.)) f.y;
          rectangle black 2. 18. |> move (Widget.left f +. 10. +. w) f.y;
          words th.text "Enter to save, Escape to cancel" |> scale 0.8 |> move 0. (f.y -. 50.);
        ]
  | Opening (names, _) -> frame @ [ heading "Open a document:" ] @ if names = [] then [ words th.text "nothing saved yet" |> move 0. 60. ] else []
  | Choosing (names, _) -> frame @ [ heading "Insert a file:" ] @ if names = [] then [ words th.text "no such file among the documents" |> move 0. 60. ] else []
  | Discarding _ ->
      frame @ [ heading (title t ^ " has changes not saved."); words th.text "Discard them, or Cancel and Save." |> move 0. (row 70.).y ]
  | Replacing name -> frame @ [ heading (name ^ " is saved already."); words th.text "Replace it with this document?" |> move 0. (row 70.).y ]
