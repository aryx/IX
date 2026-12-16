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

(* The page at a URL read in a new viewer, as a document. *)
let www (n : Cap.net) (url : string) : unit =
  let r = Http.page n url in
  let body, u = r in
  ignore (Viewers.open_text (Http.show u) (Doc.read (Html.markdown u body)) 0)

(* A word's page in Wikipedia: wp OCaml. Its REST API's HTML, the
 * article without the site's menus. *)
let wp (n : Cap.net) (word : string) : unit =
  www n ("https://en.wikipedia.org/api/rest_v1/page/html/" ^ word)
