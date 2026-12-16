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
 * A link is followed by a click on its phrase, Web.www "...", at the
 * page's end (Html).
 *
 * dropped:
 * Against t-IX's browser (TinyBrowser): the address bar, back and
 * forward, the history, a search engine's words, the pictures.
 *)

(* The page at a URL read in a new viewer, as a document; or why not.
 * In a thread of its own (Thread), so the window goes on while the page
 * comes, and the command returns at once. The viewer opens at once and
 * says what is being done, the page then replacing its text: a page
 * that came seconds after the command, in a viewer opened then, was a
 * surprise. *)
let www (n : Cap.net) (url : string) : unit =
  let name = Http.show (Http.parse url) in
  let v : Viewers.viewer =
    Viewers.open_text name (Texts.create ("fetching " ^ name ^ " ...")) 0 in
  (* the viewer's text t; then a tenth of a second given to the others,
   * the window's tick, which draws it, before the thread computes on *)
  let say (t : Texts.t) : unit =
    Texts.replace v.body.text t;
    Viewers.repaint ();
    ignore (Thread.wait (fun (_ : int) -> false) 100)
  in
  Thread.spawn (fun () ->
      try
        let body, u = Http.page n url in
        say (Texts.create ("reading " ^ name ^ ": "
                           ^ string_of_int (String.length body / 1024) ^ " KB ..."));
        say (Doc.read (Html.markdown u body))
      with Failure m -> say (Texts.create m))

(* A word's page in Wikipedia: wp OCaml. Its REST API's HTML, the
 * article without the site's menus. *)
let wp (n : Cap.net) (word : string) : unit =
  www n ("https://en.wikipedia.org/api/rest_v1/page/html/" ^ word)
