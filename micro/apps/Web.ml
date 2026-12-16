(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The web's commands, which the shell takes as Utils' (Shell): a page
 * read in a viewer, as a document. Apart from Utils, whose commands
 * need no screen, so that the console's system has them.
 *
 *     www example.com        Web.www "example.com"
 *     wp OCaml               Wikipedia's page on OCaml
 *
 * A link is followed by a middle click on its number in the text, [3],
 * or on its phrase, Web.www "...", in the list at the page's end
 * (Html; System's phrase finds the one from the other). It is read in
 * the same viewer, whose menu's Web.back goes back to the page before.
 * Its Web.copy opens a second viewer of the page, to follow a link in
 * one and keep the page in the other.
 *
 * dropped:
 * Against t-IX's browser (TinyBrowser): the address bar, forward, a
 * history beyond each viewer's pages, a search engine's words, the
 * pictures.
 *)

(* A viewer of pages, and the URLs it showed, the one shown first. *)
type page = {
  view : Viewers.viewer;
  mutable shown : string list;
  mutable loads : int;  (* a load's thread writes only if it is the last *)
  (* the last pages read, as documents: Web.back, or a link to a page
   * seen, shows one at once, without fetching and reading it again *)
  mutable read : (string * Texts.t) list;
}

let pages_ : page list ref = ref []

(* The page of the viewer the command was run from, if it is one. *)
let current_ () : page option =
  match Viewers.current () with
  | None -> None
  | Some v -> (
      match List.filter (fun (p : page) -> p.view == v) !pages_ with
      | p :: _ -> Some p
      | [] -> None)

(* load_ n p url: the page at url read in p's viewer, as a document; or
 * why not. In a thread of its own (Thread), so the window goes on while
 * the page comes, and the command returns at once. The viewer says
 * what is being done, the page then replacing its text: a page that
 * came seconds after the command, in a viewer opened then, was a
 * surprise. A page the viewer read before is shown at once, from
 * p.read. *)
(* A page's name in its menu: its URL, a long one's middle left out, so
 * that the menu's commands stay in sight: Wikipedia's are some 60
 * characters, the viewer some 80 wide. *)
let name_ (url : string) : string =
  let u : Http.url = Http.parse url in
  let s = Http.show u in
  if String.length s <= 40 then s
  else
    match List.rev (String.split_on_char '/' u.path) with
    | last :: _ :: _ -> u.host ^ "/.../" ^ last
    | _ -> s

let load_ (n : Cap.net) (p : page) (url : string) : unit =
  let name = name_ url in
  let v = p.view in
  Texts.replace v.menu.text
    (Texts.create (name ^ " | Web.back | Web.copy | Viewers.close"));
  v.body.org <- 0;
  v.body.sel <- (0, 0);
  if v.body.caret > 0 then v.body.caret <- 0;
  p.loads <- p.loads + 1;
  let mine = p.loads in
  let show (t : Texts.t) : unit =
    if p.loads = mine then begin
      Texts.replace v.body.text t;
      Viewers.repaint ()
    end
  in
  (* in the thread: then a tenth of a second given to the others, the
   * window's tick, which draws it, before the thread computes on *)
  let say (t : Texts.t) : unit =
    show t;
    ignore (Thread.wait (fun (_ : int) -> false) 100)
  in
  match List.assoc_opt url p.read with
  | Some d -> show d
  | None ->
      show (Texts.create ("fetching " ^ name ^ " ..."));
      Thread.spawn (fun () ->
          try
            let body, u = Http.page n url in
            say (Texts.create ("reading " ^ name ^ ": "
                               ^ string_of_int (String.length body / 1024) ^ " KB ..."));
            let d = Doc.read (Html.markdown u body) in
            (* eight kept, a wp page's document being some 100 KB *)
            p.read <- List.filteri (fun i (_ : string * Texts.t) -> i < 8) ((url, d) :: p.read);
            show d
          with Failure m -> show (Texts.create m))

(* The page at a URL: in the viewer of pages the command was run from
 * (a link clicked, Html), as a browser follows a link, Web.back going
 * back; else in a new viewer. *)
let www (n : Cap.net) (url : string) : unit =
  match current_ () with
  | Some p ->
      p.shown <- url :: p.shown;
      load_ n p url
  | None ->
      let v = Viewers.open_text (name_ url) (Texts.create "") 0 in
      let p = { view = v; shown = [ url ]; loads = 0; read = [] } in
      pages_ := p :: !pages_;
      load_ n p url

(* A second viewer of the page, as Oberon's System.Copy: a link then
 * followed in one, the other keeps the page. The copy has the pages
 * read and shown, so it shows the page at once, and goes back the
 * same way. *)
let copy (n : Cap.net) : unit =
  match current_ () with
  | Some p -> (
      match p.shown with
      | url :: _ ->
          let v = Viewers.open_text (name_ url) (Texts.create "") 0 in
          let q = { view = v; shown = p.shown; loads = 0; read = p.read } in
          pages_ := q :: !pages_;
          load_ n q url
      | [] -> ())
  | None -> failwith "Web.copy: not a page's viewer"

(* The page shown before in the viewer, as a browser's back. *)
let back (n : Cap.net) : unit =
  match current_ () with
  | Some p -> (
      match p.shown with
      | _ :: before :: rest ->
          p.shown <- before :: rest;
          load_ n p before
      | _ -> failwith "Web.back: no page before")
  | None -> failwith "Web.back: not a page's viewer"

(* A word's page in Wikipedia: wp OCaml. Its REST API's HTML, the
 * article without the site's menus. *)
let wp (n : Cap.net) (word : string) : unit =
  www n ("https://en.wikipedia.org/api/rest_v1/page/html/" ^ word)
