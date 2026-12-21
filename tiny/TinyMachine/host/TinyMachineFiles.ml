(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyMachineFiles.mli *)

let in_dir (dir : Fpath.t) (name : string) : Fpath.t = Fpath.add_seg dir name

(* a name with no / in it and no . first: get's, put's and a kept
 * copy's, so that the machine reaches nothing outside dir *)
let plain (name : string) : bool =
  name <> "" && name.[0] <> '.' && not (String.contains name '/')

let document (caps : < Cap.open_in; Cap.readdir; .. >) (dir : Fpath.t)
    (helper : (string list -> (string, string) result) option)
    (out : bool) (line : string) (messages : string list -> unit) : unit =
  let file name =
    if not (plain name) then None
    else
      try Some (TinyLibSystem.read_file caps (in_dir dir name))
      with Failure _ -> None in
  (* "GET address HTTP/1.0": a web page for tiny-kernel's browser. With
   * out it is fetched by the helper; without, or when the fetch fails,
   * a kept copy in dir (OCaml.html) answers. *)
  match TinyMachinePeer.www_request line with
  | Some url ->
    let kept () =
      Option.bind (TinyMachinePeer.www_kept url) (fun name ->
        Option.map (TinyMachinePeer.www_kept_response name) (file name)) in
    let page =
      match if out then Option.map (fun f -> f [ url ]) helper else None with
      | Some (Ok answer) -> answer
      | Some (Error why) ->
          (match kept () with
           | Some answer -> answer
           | None -> TinyMachinePeer.www_failed why)
      | None ->
          match kept () with
          | Some answer -> answer
          | None ->
              TinyMachinePeer.www_failed
                ("www: " ^ url ^ ":\nno copy kept in " ^ Fpath.to_string dir
                 ^ " (with -net-out, tiny-machine fetches it)\n") in
    messages (TinyMachinePeer.messages page)
  | None ->
  (* "img w h address": a picture of a page, w by h, in the machine's
   * colours: the helper decodes it, the address's (with out) or a kept
   * copy in dir. With no helper, the empty picture. *)
  match TinyMachinePeer.www_picture_request line with
  | Some (w, h, url) ->
    let none = TinyMachinePeer.picture "" 0 0 "" in
    let decode f source =
      match f [ "-picture"; string_of_int w; string_of_int h; source ] with
      | Ok rgb when String.length rgb = 3 * w * h ->
          (* the machine's colours of the helper's red, green, blue *)
          let colour i =
            let at k = Char.code rgb.[(3 * i) + k] in
            Char.chr (TinyMachineDevices.nearest (at 0) (at 1) (at 2)) in
          Some (TinyMachinePeer.picture "" w h (String.init (w * h) colour))
      | _ -> None in
    let kept f = match TinyMachinePeer.www_picture_kept url with
      | Some name
        when CapSys.file_exists caps (Fpath.to_string (in_dir dir name)) ->
          decode f (Fpath.to_string (in_dir dir name))
      | _ -> None in
    messages
      (match helper with
       | Some f when w <> 0 ->
           (match (if out then decode f url else None) with
            | Some l -> l
            | None -> (match kept f with Some l -> l | None -> none))
       | _ -> none)
  | None ->
  (* the empty line, Gopher's menu: dir's files, a name a line *)
  if line = "" then
    messages (TinyMachinePeer.messages
      (String.concat "" (List.map (fun n -> n ^ "\n")
        (List.filter (fun n ->
             n.[0] <> '.'
             && not
                  (CapSys.is_directory caps (Fpath.to_string (in_dir dir n))))
           (List.sort compare
              (Array.to_list (CapSys.readdir caps (Fpath.to_string dir))))))))
  else
    messages (match file line with
      | Some text -> TinyMachinePeer.messages text
      | None -> [ "get: no " ^ line ^ "\n" ])

let store (caps : < Cap.open_out; .. >) (dir : Fpath.t) (name : string)
    (bytes : string) : string =
  if not (plain name) then "a name has no / and no . first"
  else
    try TinyLibSystem.write_file caps (in_dir dir name) bytes; ""
    with Sys_error why | Failure why -> why
