(*s: micro/browser/Web.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The web's commands, which read a page in a pane, as a document. The
 * shell takes them as it takes Utils' (Shell). They are apart from
 * Utils because they need a screen, and Utils' commands do not, so that
 * the console's system has those. The shell lists every value of Web
 * as a command, so the helpers' names end in _ (docs/language.md, rule
 * 8), and the shell does not see them.
 *
 *     www example.com        Web.www "example.com"
 *     wp OCaml               Wikipedia's page on OCaml
 *
 * A link is followed by a middle click on its number in the text, [3],
 * or on its phrase, Web.www "...", in the list at the page's end
 * (Html; Desktop's phrase finds the one from the other). It is read in
 * the same pane, whose toolbar's Web.back goes back to the page before.
 * Its Web.copy opens a second pane of the page, to follow a link in
 * one and keep the page in the other.
 *
 * dropped:
 * Against t-IX's browser (TinyBrowser): the address bar, forward, a
 * history beyond each pane's pages, a search engine's words, the
 * pictures.
 *)

(*****************************************************************************)
(* A pane of pages *)
(*****************************************************************************)

(*s: type [[Web.page]] *)
(* A pane of pages, and the URLs it showed, the one shown first. *)
type page = {
  pane : Panes.pane;
  mutable shown : string list;
  mutable loads : int;  (* a load's thread writes only if it is the last *)
  (* The last pages read, as documents. Web.back, or a link to a page
   * seen, shows one at once, without fetching and reading it again. *)
  mutable read : (string * Texts.t) list;
}
(*e: type [[Web.page]] *)

(*s: constant [[Web.pages_]] *)
let pages_ : page list ref = ref []
(*e: constant [[Web.pages_]] *)

(*s: function [[Web.current_]] *)
(* The page of the pane the command was run from, if it is one. *)
let current_ () : page option =
  match Panes.current () with
  | None -> None
  | Some pane -> (
      match List.filter (fun (p : page) -> p.pane == pane) !pages_ with
      | p :: _ -> Some p
      | [] -> None)
(*e: function [[Web.current_]] *)

(*s: function [[Web.name_]] *)
(* [name_ url] is a page's name in its toolbar, its URL with a long
 * one's middle left out, so that the toolbar's commands stay in sight.
 * Wikipedia's URLs are some 60 characters, and the pane some 80 wide. *)
let name_ (url : string) : string =
  let u : Http.url = Http.parse url in
  let s = Http.show u in
  if String.length s <= 40 then s
  else
    match List.rev (String.split_on_char '/' u.path) with
    | last :: _ :: _ -> u.host ^ "/.../" ^ last
    | _ -> s
(*e: function [[Web.name_]] *)

(*s: function [[Web.load_]] *)
(* [load_ n p url] reads the page at url in p's pane, as a document,
 * or says why it cannot. It reads in a thread of its own (Thread), so
 * the window goes on while the page comes, and the command returns at
 * once. The pane says what is being done until the page replaces its
 * text: a page that came seconds after the command, in a pane opened
 * then, was a surprise. A page the pane read before is shown at once,
 * from p.read. *)
let load_ (n : Cap.net) (p : page) (url : string) : unit =
  let name = name_ url in
  let pane = p.pane in
  Texts.replace pane.toolbar.text
    (Texts.create (name ^ " | Web.back | Web.copy | Panes.close"));
  pane.body.org <- 0;
  pane.body.sel <- (0, 0);
  if pane.body.caret > 0 then pane.body.caret <- 0;
  p.loads <- p.loads + 1;
  let mine = p.loads in
  let show (t : Texts.t) : unit =
    if p.loads = mine then begin
      Texts.replace pane.body.text t;
      Panes.repaint ()
    end
  in
  (* In the thread, say then gives a tenth of a second to the others,
   * the window's tick that draws it, before the thread computes on. *)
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
            let kb = string_of_int (String.length body / 1024) in
            say (Texts.create ("reading " ^ name ^ ": " ^ kb ^ " KB ..."));
            let d = Markdown.read (Html.markdown u body) in
            (* Eight are kept, a wp page's document being some 100 KB. *)
            p.read <- (url, d) :: p.read
                      |> List.filteri (fun i (_ : string * Texts.t) -> i < 8);
            show d
          with
          | Failure m -> show (Texts.create m)
          (* a page past a string's 2 MB *)
          | Invalid_argument m -> show (Texts.create (name ^ ": " ^ m)))
(*e: function [[Web.load_]] *)

(*s: function [[Web.open_]] *)
(* [open_ n shown read] opens a new pane of pages, with those pages
 * shown and read, and shows the first. *)
let open_ (n : Cap.net) (shown : string list)
    (read : (string * Texts.t) list) : unit =
  let url = List.hd shown in
  let pane = Panes.open_text (name_ url) (Texts.create "") Panes.Left in
  let p = { pane; shown; loads = 0; read } in
  pages_ := p :: !pages_;
  load_ n p url
(*e: function [[Web.open_]] *)

(*****************************************************************************)
(* The commands *)
(*****************************************************************************)

(*s: function [[Web.www]] *)
(* [www n url] shows the page at url in the pane of pages the command
 * was run from (a link clicked, Html), as a browser follows a link, and
 * Web.back goes back. Run from anywhere else, it opens a new pane. *)
let www (n : Cap.net) (url : string) : unit =
  match current_ () with
  | Some p ->
      p.shown <- url :: p.shown;
      load_ n p url
  | None -> open_ n [ url ] []
(*e: function [[Web.www]] *)

(*s: function [[Web.copy]] *)
(* [copy n] opens a second pane of the page, as Oberon's System.Copy:
 * a link followed in one, the other keeps the page. The copy has the
 * pages read and shown, so it shows the page at once, and goes back the
 * same way. *)
let copy (n : Cap.net) : unit =
  match current_ () with
  | Some p -> open_ n p.shown p.read
  | None -> failwith "Web.copy: not a page's pane"
(*e: function [[Web.copy]] *)

(*s: function [[Web.back]] *)
(* [back n] shows the pane's page before, as a browser's back does. *)
let back (n : Cap.net) : unit =
  match current_ () with
  | Some p when List.length p.shown > 1 ->
      p.shown <- List.tl p.shown;
      load_ n p (List.hd p.shown)
  | _ -> failwith "Web.back: no page before"
(*e: function [[Web.back]] *)

(*s: function [[Web.wp]] *)
(* [wp n word] shows the word's page in Wikipedia: wp OCaml. It reads
 * the REST API's HTML, the article without the site's menus. *)
let wp (n : Cap.net) (word : string) : unit =
  www n ("https://en.wikipedia.org/api/rest_v1/page/html/" ^ word)
(*e: function [[Web.wp]] *)
(*e: micro/browser/Web.ml *)
