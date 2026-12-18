(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* mini-netscape is Netscape Navigator's window (Mosaic Communications,
 * 1994) over an engine of today's kind. The engine fetches a page (with
 * ix's own TLS), reads it, cascades its style sheets, and lays out and
 * draws its boxes (browsers/html, css and engine). It was written for
 * ix after the first window of the author's mini-chrome. The look is
 * Netscape's: a grey toolbar with its buttons, the Location field, the
 * N, and the status bar.
 *
 *   +--------------------------------------------------------------+
 *   | [Back] [Forward] [Reload] [Bookmarks] Location: [http:] [N]  |
 *   +--------------------------------------------------------------+
 *   | [a tab] [another], when there are two or more                |
 *   +--------------------------------------------------------------+
 *   |                                                              |
 *   |   the page                                                   |
 *   |                                                              |
 *   +--------------------------------------------------------------+
 *   | the link under the mouse, or what the last load said         |
 *   +--------------------------------------------------------------+
 *
 * A browser is two things. One is its chrome (the toolbar, the field
 * and the bar, which are each browser's own), here this file. The other
 * is what turns an address into a picture of a page, which is every
 * module of browsers/ and the network's modules under them. Here is a
 * page's way, from the address to the window, and who does each step:
 *
 *   an address         typed in the Location field, a link's, a form's
 *      | Browser_url   made whole against the page's own
 *      | Http_client   its bytes asked for: HTTP on Tcp, and https the
 *      |               same inside Tls_client's TLS 1.3; or a file,
 *      |               data: or about: (Tab's fetch)
 *   bytes
 *      | Charset       to UTF-8, by what the server and the page say
 *      | Html_lexer    tags and text
 *      | Html_tree     the tree, with the page's mistakes repaired
 *   Dom.element <--.
 *      |           |   Browser_script: the page's scripts, run by
 *      |           '-- Js_eval on a copy of the tree, which they
 *      |               change; the tree is taken back when they did
 *      | Css_syntax    the style sheets read: the browser's own
 *      |               (Ua_sheet), then the page's, each one more fetch
 *      | Cascade       for each element and property, the
 *      |               declaration that wins (Selectors)
 *      | Computed      a record of values for each element; the
 *      |               inherited ones come down from its parent
 *   styles
 *      | Box_layout    CSS's boxes, each with its place and size
 *      |               (Flex_layout, Table_layout; Browser_text gives a
 *      |               word's width, and Browser_picture a picture's:
 *      |               Png, Jpeg, Gif, Svg)
 *   boxes ------------ Hit: the way back, from a point clicked to
 *      |               the link or the element there
 *      | Browser_boxes backgrounds, borders, words, pictures
 *   Playground's shapes
 *      | view, below   moved up by the scroll, scaled by the zoom,
 *      |               put under the toolbar
 *      | Playground_platform   SDL's window, or a file (the tests')
 *   pixels
 *
 * Browser_page does the middle of it in one call (read, from the bytes
 * to the shapes, with every stage kept). Tab is a page, what is still
 * to fetch for it, and the pages before it. This file is the window, a
 * program of the playground's kind: a model, an update at each frame
 * (for the keys and the mouse, a piece of the page fetched, the
 * scripts' timers), and a view from the model to shapes. mini-lynx
 * takes the same way, cut short: it goes from the tree straight to
 * lines of text (Line_mode).
 *
 * The mouse: a click on a link follows it, a click on a field gives it
 * the keys, and a click on a button sends its form. The wheel scrolls,
 * and so does the scrollbar at the right of a page longer than the
 * window (Scrollbar). In the Location field (Text_field), a click puts
 * the caret, a drag selects, and a double click selects all; Ctrl and
 * A, C, X and V work, with the desktop's clipboard (Playground_platform).
 * The keys:
 * - the arrows, Page Up and Page Down, Space, Home and End scroll;
 * - Backspace goes back;
 * - in the Location field, one types an address or words and Enter, or
 *   takes, with the arrows or a click, one of the pages the field offers
 *   as one types (from the history and the bookmarks: Places);
 * - Ctrl and D keeps the page in the bookmarks, which the Bookmarks
 *   button shows;
 * - Ctrl and T opens a tab, Ctrl and W closes it, Ctrl and Tab goes to
 *   the next one, and Ctrl and a click opens a link in a tab behind;
 * - Ctrl and + (or =), Ctrl and -, and Ctrl and the wheel zoom the
 *   page, and Ctrl and 0 brings it back to 100% (Browser_zoom: Chrome's
 *   steps, each site with its own zoom). The page is then laid out
 *   narrower and drawn scaled.
 *
 * The page is as wide as the window: the program asks the platform for
 * a screen the size of the window (Session's flag window; without a
 * window, the playground's 1000 units square), and the size is kept in
 * the profile. A page on its way is fetched one piece at a time (the
 * page and its sheets, then one picture at a time) on a worker beside
 * the window (Tab_worker), and meanwhile the status bar says which
 * piece and the N is turned white. The cursor is a hand over a link or
 * a button, and an I-beam over a field. A page's scripts run
 * (browsers/webapi over browsers/javascript: mini-chrome's engine and
 * today's DOM), and their timers run on the frame's clock. What the
 * browser does not show, such as a PDF file or a film of YouTube's, it
 * gives to a program beside it, as Mosaic's helper applications did
 * (Helpers): those of ~/.mailcap and of the profile, mini-page and
 * mpv.
 *
 * What is ours: the name gives the window's period, not the engine's
 * (plan_browser.md, decision 1). Netscape 1 had no style sheets and
 * no scripts; a Netscape faithful to it, over Mosaic's kind of layout,
 * would not show a page of today. Tabs come from Mozilla (2002), and
 * the field's offers come from Netscape 4 and Chrome, not from
 * Navigator 1. A page's work is
 * done on a worker beside the window, and Back goes to a page kept
 * whole (Tab), as in browsers of today. There is no cache, a page's
 * requests are made one after the other, and a tab that is not shown
 * waits.
 *
 * cs-history:
 * Netscape was Mosaic's authors' second browser. Marc Andreessen and
 * Eric Bina wrote Mosaic at the NCSA, University of Illinois (1993):
 * the browser with pictures in the page that made the web known. In
 * 1994 Andreessen and Jim Clark, the founder of Silicon Graphics,
 * started Mosaic Communications, hired several of Mosaic's
 * programmers, and wrote a new browser from nothing; the university
 * objected to the name, and the company and the browser became
 * Netscape (Navigator 1.0, December 1994). Within two years it brought
 * most of what a page still relies on: a page shown while it arrives,
 * several connections at once, SSL (https), cookies, tables, frames,
 * and JavaScript (Navigator 2).
 *
 * evolution:
 * Here is how the engines went from Netscape's to today's. Microsoft's
 * Internet Explorer (1995), given with Windows, took Netscape's users:
 * the browser wars. Netscape published its source in 1998 (as Mozilla,
 * its old code name) and was bought by AOL; its engine was written
 * again as Gecko, which is Firefox's (2004). The KDE project's KHTML
 * (begun in 1998) became Apple's WebKit for Safari (2003), and Google's
 * Chrome (2008) was built on WebKit, which it forked as Blink in 2013.
 * The pipeline drawn above (a tree, a cascade, boxes, then painting)
 * is the one those engines share. What they add is redoing it only for
 * the part of a page that changed, on several threads and processes,
 * with the graphics processor.
 *
 * why-study:
 * A browser is today's largest program that most people run, with tens
 * of millions of lines, and a second operating system on top of the
 * first: it loads programs from the network, isolates them from one
 * another (Cors), schedules them (Event_loop), and gives them storage
 * and a screen. A small one can be read whole, and it is where the
 * rest of ix meets: the network's stack and its cryptography, the
 * pictures' decoders, a parser and an interpreter, a layout and a
 * window.
 *
 * References: plan_browser.md (the stages, what was copied and what
 * was cut). Pavel Panchekha and Chris Harrelson, "Web Browser
 * Engineering" (browser.engineering): a browser built chapter by
 * chapter, with the same pipeline. Tali Garsiel and Paul Irish, "How
 * Browsers Work" (2011): WebKit and Gecko seen from above.
 *
 * usage: mini-netscape [-v] [address | url=address] [worker=wait|off] [scripts=off] [console=on] [strict=on] [helpers=off] [keep=off] [settle=off] [draw=all] [view=each] [profile=dir|off] [window=WxH]
 *   - a file's path is an address;
 *   - worker: with wait, the window waits for each piece of a page that
 *     the worker does (as the tests do); with off, the window does the
 *     pieces itself, where they are otherwise done beside it (see The
 *     worker, below);
 *   - console=on: what the page's scripts print, and their errors, go
 *     to standard error;
 *   - strict=on: a script that does not parse is refused whole, and a
 *     missing DOM method is a TypeError, where otherwise they are
 *     passed over with a warning;
 *   - helpers=off: no program is run for what the browser does not
 *     show;
 *   - keep=off: one connection for each request;
 *   - profile: where the cookies and the zooms are kept, and the
 *     history and the bookmarks too; ~/.config/mini-netscape if it is
 *     not given, and nowhere for off;
 *   - window: the window's size at first; the size it had last if it is
 *     not given;
 *   - -v: the files read and written, the addresses fetched and what
 *     came, and the programs run, on standard error. *)

module P = Playground

type caps = < Cap.network; Cap.open_in; Cap.open_out; Cap.env; Cap.stderr; Cap.fork; Cap.exec; Cap.wait >

(* the browser's own first page: what it does, each shown by the page
 * itself (as mini-chrome's about:netscape): a style sheet, a picture
 * floated (an SVG, in a data: address: no file), a table, a form, a
 * script that a click and a timer run *)
let home =
  "<!doctype html><title>mini-netscape</title>
<style>
body { background: rgb(255,255,240); margin: 10px 24px }
h1 { color: rgb(153,0,0); text-align: center; margin-bottom: 0 }
.sub { text-align: center; color: rgb(100,100,100) }
.box { background: white; border: 1px solid rgb(160,160,160); padding: 4px 12px; margin: 10px 0 }
.right { float: right; margin: 4px 0 4px 12px }
table { border-collapse: collapse }
th { background: rgb(0,32,128); color: white }
td, th { border: 1px solid rgb(160,160,160); padding: 2px 8px }
</style>
<h1>mini-netscape</h1>
<p class=sub>ix's web browser: all that this page needs, from the TLS to the pixels, is ix's own code
<div class=box>
<img class=right alt='[a picture]' src=\"data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' width='96' height='72'><rect width='96' height='72' fill='rgb(0,32,128)'/><circle cx='30' cy='36' r='20' fill='rgb(255,200,0)'/><polygon points='52,60 72,14 92,60' fill='rgb(200,40,40)'/></svg>\">
<p><b>The web.</b> HTTP/1.1 over ix's own TLS 1.3, gzip, cookies, a connection kept for the next file.
Type an address in the Location field and press Enter, or try
<a href='https://en.wikipedia.org/wiki/OCaml'>en.wikipedia.org/wiki/OCaml</a>,
<a href='http://example.com/'>example.com</a>,
<a href='https://news.ycombinator.com/'>news.ycombinator.com</a>.
(In m-IX's web page, the page is the proxy, and only the sites that let a page read them come: Wikipedia does.)
<p><b>Pictures.</b> GIF, PNG, JPEG and SVG; the one on the right is an SVG drawn by netscape, floated by the style sheet.
</div>
<div class=box>
<p><b>What a page may use</b>, each shown here:
<table>
<tr><th>Part<th>What it does
<tr><td>HTML<td>the tags read into a tree, as HTML5 says
<tr><td>CSS<td>the cascade, colours, borders, floats, tables (this box)
<tr><td>JavaScript<td>the DOM, events, timers, XMLHttpRequest (below)
<tr><td>Forms<td>fields that take the keys, buttons
</table>
</div>
<div class=box>
<p><b>A script.</b> <button id=more>Click me</button> clicked <b id=n>0</b> times.
Typed: <input id=field size=16> <span id=said></span>
<p>The page's clock, ticked by a timer: <b id=clock>...</b>
<script>
var n = 0;
document.getElementById('more').addEventListener('click', function () { n = n + 1; document.getElementById('n').textContent = n; });
document.getElementById('field').addEventListener('input', function () { document.getElementById('said').textContent = this.value.length + ' letters'; });
function two(v) { return (v < 10 ? '0' : '') + v; }
setInterval(function () { var d = new Date(); document.getElementById('clock').textContent = two(d.getHours()) + ':' + two(d.getMinutes()) + ':' + two(d.getSeconds()); }, 1000);
</script>
</div>
<div class=box>
<p><b>Keys.</b> The arrows, Page Up and Down, Space and the wheel scroll; Backspace goes back.
Ctrl+D keeps the page in the Bookmarks; Ctrl+T opens a tab, Ctrl+W closes it, Ctrl+Tab goes to the next, Ctrl and a click opens a link in one.
Ctrl and + or - zoom the page, Ctrl+0 back to 100%.
</div>"

(* the history and the bookmarks as the window has them now, for their
 * pages (a tab asks for an about: page by its name alone) *)
let places_now : Places.t ref = ref Places.empty

let about (name : string) : string option =
  match name with
  | "home" -> Some home
  | "blank" -> Some ""
  | "history" -> Some (Places.history_page !places_now)
  | "bookmarks" -> Some (Places.bookmarks_to_html !places_now)
  | _ -> None

(*****************************************************************************)
(* The model *)
(*****************************************************************************)

type model = {
  tab : Tab.t; (* the tab shown *)
  left : Tab.t list; (* the tabs before it, the nearest first *)
  right : Tab.t list; (* and after it *)
  blank : Tab.t; (* a tab with no page, the browser's settings: a new one *)
  places : Places.t; (* the history and the bookmarks *)
  choice : int; (* the Location field's offer chosen by the arrows, -1 none *)
  piece : int option; (* the tab's piece on the worker that the window waits for (Worker) *)
  later : (Tab.t -> Tab.t) list; (* what was done to the page meanwhile, to do when it is back, the last first *)
  location : Text_field.t; (* its text, caret and selection *)
  editing : bool; (* the Location field has the keys *)
  fresh : bool; (* just clicked: nothing typed since, nothing offered *)
  down : bool; (* the mouse's button held at the frame before *)
  pressed_at : float; (* when it last went down, for a double click *)
  selecting : bool; (* held since a press in the Location field *)
  grab : float option; (* held on the scrollbar's thumb, so far under its top *)
  marking : bool; (* held since a press in the page's field that has the keys *)
  repeat : (string * float) option; (* the key held that repeats, when next *)
  before : string list; (* the keys held at the frame before, of those below *)
  cursor : P.cursor; (* the one last asked of the platform *)
  zooms : Browser_zoom.t; (* the sites zoomed (Ctrl and +, -, 0) *)
  console : int option; (* console=on: how many of the scripts' lines were said *)
  jar : Cookie_jar.t; (* the cookies, the tab's too *)
  profile : string option; (* the directory they and the zooms are kept in, if any *)
  window : (int * int) option; (* the window's size, once it is not the playground's square *)
  kept : Browser_profile.t * int * Places.t; (* what its files have: the preferences, the jar as it was written (its changes), the places *)
}

(* the keys that do something once, when they go down *)
let once =
  [ "ArrowDown"; "ArrowUp"; "ArrowLeft"; "ArrowRight"; "PageDown"; "PageUp";
    "Home"; "End"; "Enter"; "Backspace"; "Delete"; "Escape"; "space";
    "="; "+"; "-"; "0"; "t"; "w"; "d"; "Tab"; "a"; "c"; "x"; "v" ]

(*****************************************************************************)
(* The window's places, x right and y down from its top left *)
(*****************************************************************************)

let toolbar_height = 44.
let status_height = 22.
(* (Stop: only while something is on its way, greyed otherwise, as Netscape's) *)
let buttons = [ ("Back", 8., 60.); ("Forward", 74., 84.); ("Reload", 164., 72.); ("Stop", 242., 56.); ("Bookmarks", 304., 96.) ]
let location_x = 408.
let field_x = 490.
let field_width (width : float) : float = width -. field_x -. 60.
let inside (x, y) (bx, by, bw, bh) = x >= bx && x <= bx +. bw && y >= by && y <= by +. bh
let grey = P.rgb 192 192 192
let look : Looks.t = { Browser_text.root_look with size = 13. }

(* the tabs' strip under the toolbar, when there are two or more
 * (Mozilla's way), and the page under it *)
let strip_height = 24.
let tabs (m : model) : Tab.t list = List.rev_append m.left (m.tab :: m.right)
let top (m : model) : float = if m.left = [] && m.right = [] then toolbar_height else toolbar_height +. strip_height
let tab_width (width : float) (m : model) : float = Float.min 200. (width /. float_of_int (List.length (tabs m)))
let title (t : Tab.t) : string = match Tab.page t with Some p when p.title <> "" -> p.title | _ -> Tab.url t

(* what the Location field offers under it as one types (Places), a row each *)
let offer_height = 22.
let offers (m : model) : Places.place list = if m.editing && not m.fresh then Places.matches m.places m.location.text else []

(* the Location field's text: its place, the room it has, how wide a
 * text of it is *)
let text_x = field_x +. 6.
let room (width : float) : float = field_width width -. 12.
let measure (s : string) : float = Browser_text.metrics look s

(* a rectangle and a text, by their top left and their baseline *)
let box (color : P.color) (x : float) (y : float) (w : float) (h : float) : P.shape =
  P.move (x +. (w /. 2.)) (-.(y +. (h /. 2.))) (P.rectangle color w h)

let text_in (look : Looks.t) (s : string) (x : float) (baseline : float) : P.shape list =
  Browser_draw.plain_glyphs { text = s; look; x; width = Browser_text.metrics look s; baseline; picture = None; control = None; element = Dom.element "span" [] }

let text (s : string) (x : float) (baseline : float) : P.shape list = text_in look s x baseline
let greyed : Looks.t = { look with color = (140, 140, 140) }

(* a text cut to what fits in [room], its end kept (an address typed) or its start *)
let fitted ~(keep_end : bool) (s : string) (room : float) : string =
  let rec cut s = if s = "" || Browser_text.metrics look s <= room then s else cut (if keep_end then Common.String_.drop_prefix s 1 else String.sub s 0 (String.length s - 1)) in
  cut s

(*****************************************************************************)
(* Update *)
(*****************************************************************************)

(* the address of the page shown, or, before one came, of the one asked
 * for: while a link's page is on its way, Tab.url is already its *)
let shown_url (m : model) : string = match Tab.page m.tab with Some p -> p.url | None -> Tab.url m.tab

(* the site the page is of, for its zoom; "file" for what is not from
 * the network (a file's first directory would be read as a host). The
 * page shown's: the one asked for's, the page zoomed in was drawn at
 * the other site's zoom (100%) between a click and the next page *)
let host (m : model) : string = match Url.parse (shown_url m) with Ok { scheme = Some ("http" | "https"); authority = Some a; _ } -> a.host | _ -> "file"
let zoom (m : model) : float = Browser_zoom.of_host m.zooms (host m)

(* the page laid out at the window's width divided by its zoom *)
let fitted_tab (width : float) (m : model) : model = { m with tab = Tab.resized (width /. zoom m) m.tab }

let zoomed (width : float) (change : Browser_zoom.change) (m : model) : model =
  fitted_tab width { m with zooms = Browser_zoom.with_host m.zooms (host m) (Browser_zoom.apply change (zoom m)) }

(* (the piece on the worker, if one is, given up: the tab is another, or
 * asked for another page) *)
let shown (m : model) : model = { m with location = Text_field.focused (Tab.url m.tab); editing = false; fresh = false; choice = -1; piece = None; later = [] }

(* the tab at [i] shown, the others around it *)
let select (i : int) (m : model) : model =
  let all = tabs m in
  if i < 0 || i >= List.length all then m
  else shown { m with tab = List.nth all i; left = List.rev (List.filteri (fun j _ -> j < i) all); right = List.filteri (fun j _ -> j > i) all }

(* the one after it shown, or before if it was the last; the last tab stays *)
let closed (m : model) : model =
  match (m.right, m.left) with
  | t :: right, _ -> shown { m with tab = t; right }
  | [], t :: left -> shown { m with tab = t; left }
  | [], [] -> m

(* a page come is in the history (not the browser's own, nor data:) *)
let remembered (m : model) : model =
  let url = Tab.url m.tab in
  match Tab.page m.tab with
  | Some p when (not (Tab.busy m.tab)) && not (Browser_url.starts_with "about:" url || Browser_url.starts_with "data:" url) -> (
      match m.places.history with q :: _ when q.url = url -> m | _ -> { m with places = Places.visited m.places { url; title = p.title } })
  | _ -> m

(*****************************************************************************)
(* The worker *)
(*****************************************************************************)

(* the tab's pieces done by a worker beside the window (Tab_worker),
 * the window keeping its copy: what comes back merged with it. The
 * worker's copy without the program to start (Tab.take_job): the
 * window starts it, else it comes back with the next piece (a PDF
 * given to mini-page twice) *)
let give (caps : < caps; .. >) (m : model) : model =
  { m with piece = Some (Tab_worker.give caps (snd (Tab.take_job m.tab))) }

(* the tab a piece made, the window's (a page come of another site laid
 * out at its zoom before it is drawn) *)
(* (and said, with -v, when a page is whole: the heap, what is alive
 * of it with the pages kept, which Tab.trimmed bounds) *)
let came (width : float) (m : model) (tab : Tab.t) : model =
  if Tab.busy m.tab && not (Tab.busy tab) then
    Logs.info (fun m ->
        let g : Gc.stat = Gc.stat () and mb (words : int) = float (words * (Sys.word_size / 8)) /. 1048576. in
        m "%s whole; the heap %.1f MB alive, %.1f MB (at most %.1f)" (Tab.url tab) (mb g.live_words) (mb g.heap_words) (mb g.top_heap_words));
  fitted_tab width (remembered { m with tab; location = (if m.editing then m.location else Text_field.focused (Tab.url tab)) })

(* the worker's piece, if it is done: the window's if it waits for it,
 * merged with its copy and what was kept for later done; else dropped *)
let collected (width : float) (m : model) : model =
  match Tab_worker.take () with
  | None -> m
  | Some (n, r) -> (
      match r with
      | _ when m.piece <> Some n -> m
      | Error e -> raise e
      | Ok tab -> came width { m with piece = None; later = [] } (List.fold_right (fun f t -> f t) m.later (Tab.merged ~window:m.tab tab)))

(* the piece of the tab shown, waited for: before another tab is shown
 * (given up, a piece running the page's scripts would be run again
 * when the tab is back) *)
let finished (width : float) (m : model) : model =
  if m.piece = None then m
  else
    let was = !Tab_worker.working in
    Tab_worker.working := Tab_worker.Waited;
    let m = collected width m in
    Tab_worker.working := was;
    m

(* the page's own (its scripts, its fields): now, or when the piece out is done *)
let on_page (m : model) (f : Tab.t -> Tab.t) : model = if Tab_worker.out () then { m with later = f :: m.later } else shown { m with tab = f m.tab }

(* an edit of the page's field that has the keys (Tab.edited); the
 * Location field as it was *)
let page_field (m : model) (edit : Text_field.t -> Text_field.t) : model =
  { (on_page m (fun t -> Tab.edited t edit)) with location = m.location }

(* was the window drawn (the view taken) since the last piece fetched?
 * A piece is a second sometimes, and a platform then owes several
 * updates before it draws again: without this they would each fetch
 * one, the window still and what it says old all the while *)
let seen = ref true

(* the page's scrollbar, at the window's right, in the page's units *)
let scrollbar (width : float) (height : float) (m : model) : Scrollbar.t =
  let visible = height -. top m -. status_height in
  { right = width; top = top m; height = visible; total = Tab.height m.tab;
    shown = visible /. zoom m; offset = Tab.scroll m.tab }

(* the cursor for a place of the window: a hand over what a click
 * follows or presses, the I-beam over what is typed in *)
let cursor_at (width : float) (height : float) (m : model) ((x, y) : float * float) : P.cursor =
  let z = zoom m in
  if y < toolbar_height then
    if List.exists (fun (_, bx, w) -> inside (x, y) (bx, 8., w, 28.)) buttons then P.Hand
    else if inside (x, y) (field_x, 8., field_width width, 28.) then P.Text
    else P.Arrow
  else if y < top m || inside (x, y) (field_x, toolbar_height -. 8., field_width width, offer_height *. float_of_int (List.length (offers m))) then P.Hand
  else if Scrollbar.at (scrollbar width height m) (x, y) <> None then P.Arrow
  else if y < height -. status_height then
    match Tab.under m.tab ~x:(x /. z) ~y:(((y -. top m) /. z) +. Tab.scroll m.tab) with
    | Tab.Link _ | Tab.Button -> P.Hand
    | Tab.Field -> P.Text
    | Tab.Nothing -> P.Arrow
  else P.Arrow

(* the profile's files written, if what they hold has changed: the
 * zooms at once, the cookies when the page has come (a page sets them
 * at each of its files) *)
let saved (caps : < caps; .. >) (m : model) : model =
  match m.profile with
  | None -> m
  | Some dir -> (
      let preferences, cookies, places = m.kept in
      let now : Browser_profile.t = { preferences with zooms = m.zooms; window = m.window } in
      let changes = Cookie_jar.changes m.jar in
      let wrote =
        if now <> preferences then Some (Browser_profile.save caps ~dir now, (now, cookies, places))
        else if changes <> cookies && not (Tab.busy m.tab) then Some (Browser_profile.save_cookies caps ~dir (Cookie_jar.cookies m.jar), (preferences, changes, places))
        else if m.places != places then Some (Browser_profile.save_places caps ~dir ~was:places m.places, (preferences, cookies, m.places))
        else None
      in
      match wrote with
      | None -> m
      | Some (Ok (), kept) -> { m with kept }
      | Some (Error why, _) ->
          Console.eprint caps (Printf.sprintf "mini-netscape: the profile is not kept: %s\n" why);
          { m with profile = None })

let update_window (caps : < caps; .. >) (computer : P.computer) (m : model) : model =
  let screen = computer.screen and mouse = computer.mouse and keys = computer.keyboard in
  places_now := m.places;
  let visible = screen.height -. top m -. status_height in
  (* the window's size, for the profile: once it is its own (the screen
   * follows the window, the flag window; a picture's square is not kept) *)
  let m =
    let size = (int_of_float screen.width, int_of_float screen.height) in
    if m.window = None && size = (int_of_float P.default_width, int_of_float P.default_height) then m else { m with window = Some size }
  in
  let (P.Time now) = computer.time in
  let held = List.filter (fun k -> Set_.mem k keys.keys) once in
  let went k = List.mem k held && not (List.mem k m.before) in
  (* a key held repeats, after half a second, then 30 times a second
   * (the letters typed are the platform's, which repeats them); not
   * Backspace while it goes Back *)
  let repeating =
    [ "ArrowDown"; "ArrowUp"; "ArrowLeft"; "ArrowRight"; "PageDown";
      "PageUp"; "space" ]
    @ if m.editing || Tab.focus m.tab <> None then [ "Backspace"; "Delete" ]
      else [] in
  let repeat =
    match (List.find_opt went repeating, m.repeat) with
    | Some k, _ -> Some (k, now +. 0.5)
    | None, Some (k, due) when List.mem k held && List.mem k repeating ->
        Some (k, due)
    | None, _ -> None in
  let again =
    match repeat with Some (k, due) when now >= due -> Some k | _ -> None in
  let repeat =
    match (repeat, again) with
    | Some (k, _), Some _ -> Some (k, now +. (1. /. 30.))
    | _ -> repeat in
  let pressed k = went k || again = Some k in
  let m = { m with before = held; repeat } in
  (* a piece of the page on its way, fetched: the frame before said so *)
  let control = Set_.mem "Control" keys.keys in
  (* (a page of another site has its site's zoom: its width, before it is read) *)
  let m = fitted_tab screen.width m in
  let m =
    if !Tab_worker.working = Tab_worker.Inline then
      if Tab.busy m.tab && !seen then (seen := false; came screen.width m (Tab.step caps m.tab)) else m
    else
      let m = collected screen.width m in
      (* (beside a window that runs at once with it, a domain: the next
       * piece at once; a thread, which runs when the window lets it (a
       * mini-ml thread runs its piece whole in the update's yield, and
       * a late frame owes several updates), once the window has drawn,
       * as inline: on mini-9pi the page's pieces all ran before a frame,
       * the progress bar empty for minutes on Hacker News's comments.
       * old: Beside || !seen) *)
      if Tab.busy m.tab && not (Tab_worker.out ()) && ((!Tab_worker.working = Tab_worker.Beside && Worker_spawn.parallel) || !seen) then (seen := false; collected screen.width (give caps m)) else m
  in
  (* the page's timers, on the frame's clock (not while its scripts are
   * the worker's); its Date, from the time it is *)
  let m = { m with tab = (if Tab_worker.out () then Tab.at (Float.round (now *. 1000.)) m.tab else Tab.advance (1000. /. 60.) (Tab.at (Float.round (now *. 1000.)) m.tab)) } in
  let m =
    match m.console with
    | None -> m
    | Some said ->
        let lines = Tab.console m.tab in
        List.iteri (fun i line -> if i >= said then Console.eprint caps (line ^ "\n")) lines;
        { m with console = Some (List.length lines) }
  in
  (* the mouse, in the window's coordinates *)
  let at = (mouse.mx -. screen.left, screen.top -. mouse.my) in
  let m =
    let wanted = cursor_at screen.width screen.height m at in
    if wanted = m.cursor then m
    else begin
      Playground_platform.set_cursor wanted;
      { m with cursor = wanted }
    end
  in
  let m =
    if mouse.mwheel = 0. then m
    else if control then zoomed screen.width (if mouse.mwheel > 0. then Browser_zoom.Up else Browser_zoom.Down) m
    else { m with tab = Tab.scrolled (-.mouse.mwheel *. 60. /. zoom m) ~visible:(visible /. zoom m) m.tab }
  in
  (* the button gone down (with its release in the same frame, a quick
   * click): in the Location field, the caret put there, and the
   * selection follows the pointer while it is held; a double click
   * selects all, as a click in the field at rest. On the scrollbar:
   * its thumb held, or a page up or down. The rest is done by the
   * click, the release *)
  let bar = scrollbar screen.width screen.height m in
  let scrolled (by : float) (m : model) : model =
    { m with tab = Tab.scrolled by ~visible:(visible /. zoom m) m.tab } in
  let index (f : Text_field.t) : int =
    Text_field.index_at measure f ~room:(room screen.width)
      (fst at -. text_x) in
  let m =
    if m.down || not (mouse.mdown || mouse.mclick) then m
    else
      let double = now -. m.pressed_at < 0.4 in
      let m = { m with pressed_at = now } and f = m.location in
      if inside at (field_x, 8., field_width screen.width, 28.) then
        if not m.editing then
          { m with editing = true; fresh = true;
                   location = Text_field.focused f.text }
        else if double then { m with location = Text_field.select_all f }
        else
          { m with selecting = true;
                   location = Text_field.caret_at ~select:false (index f) f }
      else
        let page = (visible -. 40.) /. zoom m in
        let px = fst at /. zoom m in
        let py = ((snd at -. top m) /. zoom m) +. Tab.scroll m.tab in
        (* the page's field that has the keys: as the Location field *)
        if Scrollbar.at bar at = None && snd at > top m
           && Tab.on_field m.tab ~x:px ~y:py then
          if double then page_field m Text_field.select_all
          else
            { (on_page m (fun t -> Tab.pointed t ~x:px ~select:false)) with
              location = m.location; marking = true }
        else
        match Scrollbar.at bar at with
        | Some (Scrollbar.Thumb g) -> { m with grab = Some g }
        | Some Scrollbar.Before -> scrolled (-.page) m
        | Some Scrollbar.After -> scrolled page m
        | None -> m
  in
  let m =
    match m.grab with
    | Some grab when mouse.mdown ->
        scrolled (Scrollbar.dragged bar ~grab (snd at) -. Tab.scroll m.tab) m
    | _ when m.marking && mouse.mdown ->
        let px = fst at /. zoom m in
        { (on_page m (fun t -> Tab.pointed t ~x:px ~select:true)) with
          location = m.location }
    | _ when m.selecting && mouse.mdown ->
        let f = m.location in
        { m with location = Text_field.caret_at ~select:true (index f) f }
    | _ -> m
  in
  let m =
    if not mouse.mclick then m
    else if snd at < toolbar_height then
      match List.find_opt (fun (_, x, w) -> inside at (x, 8., w, 28.)) buttons with
      | Some ("Back", _, _) -> shown { m with tab = Tab.back m.tab }
      | Some ("Forward", _, _) -> shown { m with tab = Tab.forward m.tab }
      | Some ("Reload", _, _) -> shown { m with tab = Tab.reload m.tab }
      | Some ("Stop", _, _) -> if Tab.busy m.tab then shown { m with tab = Tab.stop m.tab } else m
      | Some (_, _, _) -> shown { m with tab = Tab.visit m.tab "about:bookmarks" }
      | None -> if inside at (field_x, 8., field_width screen.width, 28.) then m else { m with editing = false }
    else
      (* an offer of the Location field, under it; a tab of the strip; the page *)
      let row = int_of_float ((snd at -. (toolbar_height -. 8.)) /. offer_height) in
      match List.nth_opt (offers m) (max 0 row) with
      | Some p when inside at (field_x, toolbar_height -. 8., field_width screen.width, offer_height *. float_of_int (List.length (offers m))) -> shown { m with tab = Tab.visit m.tab p.url }
      | _ ->
          if snd at < top m then select (int_of_float (fst at /. tab_width screen.width m)) (finished screen.width m)
          else if m.grab <> None || Scrollbar.at bar at <> None then m
          (* a drag from the field ended elsewhere: no click there *)
          else if m.marking
                  && not (Tab.on_field m.tab ~x:(fst at /. zoom m)
                            ~y:(((snd at -. top m) /. zoom m) +. Tab.scroll m.tab))
          then m
          else if snd at < screen.height -. status_height then
            let x = fst at /. zoom m and y = ((snd at -. top m) /. zoom m) +. Tab.scroll m.tab in
            (* Ctrl and a click: the link in a tab of its own, behind *)
            match Tab.link_at m.tab ~x ~y with
            | Some url when control -> { m with right = Tab.visit m.blank url :: m.right }
            | _ -> on_page m (fun t -> Tab.click t ~x ~y)
          else m
  in
  let m =
    if mouse.mdown then { m with down = true }
    else { m with down = false; selecting = false; grab = None; marking = false } in
  let change = if control then List.find_map (fun k -> if pressed k then Browser_zoom.key k else None) [ "="; "+"; "-"; "0" ] else None in
  let command = if control then List.find_opt pressed [ "t"; "w"; "d"; "Tab" ] else None in
  if change <> None then match change with Some c -> zoomed screen.width c m | None -> m
  else if command <> None then
    let m = if command = Some "d" then m else finished screen.width m in
    match command with
    | Some "t" -> { m with left = m.tab :: m.left; tab = Tab.visit m.blank "about:blank"; location = Text_field.focused ""; editing = true; fresh = false; choice = -1; piece = None; later = [] }
    | Some "w" -> closed m
    | Some "Tab" -> select ((List.length m.left + 1) mod List.length (tabs m)) m
    | _ -> (
        match Tab.page m.tab with
        | Some p when not (Browser_url.starts_with "about:" p.url) -> { m with places = Places.bookmarked m.places { url = p.url; title = p.title } }
        | _ -> m)
  else if m.editing then
    (* (the offers once the text is another, not when the caret moves) *)
    let edited (f : Text_field.t) : model =
      if f = m.location then m
      else { m with location = f; choice = -1;
                    fresh = m.fresh && f.text = m.location.text } in
    let m =
      if keys.typed = "" || control then m
      else edited (Text_field.typed keys.typed m.location) in
    let offered = offers m in
    (* Ctrl and A, C, X, V: the desktop's clipboard *)
    let letter =
      if control then List.find_opt pressed [ "a"; "c"; "x"; "v" ] else None in
    let commanded =
      match letter with
      | Some l ->
          Text_field.command Playground_platform.set_clipboard
            Playground_platform.clipboard l m.location
      | None -> None in
    let keyed =
      List.find_map
        (fun k ->
          if pressed k then Text_field.key ~shift:keys.kshift k m.location
          else None)
        [ "Backspace"; "Delete"; "ArrowLeft"; "ArrowRight"; "Home"; "End" ] in
    if commanded <> None then match commanded with Some f -> edited f | None -> m
    else if pressed "Enter" then
      let chosen = if m.choice >= 0 then List.nth_opt offered m.choice else None in
      shown { m with tab = Tab.visit m.tab (match chosen with Some p -> p.url | None -> Places.destination m.location.text) }
    else if pressed "ArrowDown" then { m with choice = min (m.choice + 1) (List.length offered - 1) }
    else if pressed "ArrowUp" then { m with choice = max (m.choice - 1) (-1) }
    else if keyed <> None then match keyed with Some f -> edited f | None -> m
    else if pressed "Escape" then { m with location = Text_field.focused (Tab.url m.tab); editing = false; fresh = false; choice = -1 }
    else m
  else if Tab.focus m.tab <> None then
    (* the page's field: Text_field's edits, as the Location field's *)
    let m =
      if keys.typed = "" || control then m
      else page_field m (Text_field.typed keys.typed) in
    let letter =
      if control then List.find_opt pressed [ "a"; "c"; "x"; "v" ] else None in
    let keyed =
      List.find_opt pressed
        [ "Backspace"; "Delete"; "ArrowLeft"; "ArrowRight"; "Home"; "End" ] in
    let either (o : Text_field.t option) (f : Text_field.t) =
      match o with Some g -> g | None -> f in
    if pressed "Enter" then on_page m (fun t -> Tab.key t "enter")
    else if letter <> None then
      let l = Option.get letter in
      page_field m (fun f ->
          either
            (Text_field.command Playground_platform.set_clipboard
               Playground_platform.clipboard l f)
            f)
    else if keyed <> None then
      let k = Option.get keyed in
      page_field m (fun f -> either (Text_field.key ~shift:keys.kshift k f) f)
    else if pressed "Escape" then on_page m (fun t -> Tab.key t "escape")
    else m
  else
    let by d = { m with tab = Tab.scrolled (d /. zoom m) ~visible:(visible /. zoom m) m.tab } in
    if pressed "ArrowDown" then by 40.
    else if pressed "ArrowUp" then by (-40.)
    else if pressed "PageDown" || pressed "space" then by (visible -. 40.)
    else if pressed "PageUp" then by (-.(visible -. 40.))
    else if pressed "Home" then by (-1e9)
    else if pressed "End" then by 1e9
    else if pressed "Backspace" then shown { m with tab = Tab.back m.tab }
    else if pressed "Escape" && Tab.busy m.tab then shown { m with tab = Tab.stop m.tab }
    else m

(*****************************************************************************)
(* View *)
(*****************************************************************************)

(* Netscape's N: white on the dark blue of its night sky; while a page
 * is on its way, meteors falling across it (Navigator's throbber,
 * 1994 on), at [phase], a twelfth of a second each.
 * old: inverted, dark on white, while busy: not seen as busy *)
let meteors = 18

let logo ~(phase : int option) (x : float) (y : float) : P.shape list =
  let style : Style.t = { bold = true; italic = false; underline = false; strike = false; size = 26. } in
  let sky = P.rgb 0 0 96 and white = P.rgb 255 255 255 in
  (* three on parallel paths, from the top right to the bottom left,
   * a third of the way apart, a streak along its way *)
  let falling (k : int) : P.shape list =
    List.map
      (fun i ->
        let t = float_of_int ((k + (i * meteors / 3)) mod meteors) /. float_of_int meteors in
        let along = (t *. 24.) -. 12. and aside = float_of_int ((i - 1) * 10) in
        let cx = x +. 18. +. ((aside -. along) *. 0.7) and cy = y +. 18. +. ((aside +. along) *. 0.7) in
        P.rectangle (P.rgb 255 255 200) 7. 1.5 |> P.rotate 45. |> P.move cx (-.cy))
      [ 0; 1; 2 ]
  in
  (box sky x y 36. 36. :: Stroke_text.run white style [ (x +. 9., "N") ] ~baseline:(-.(y +. 27.)))
  @ match phase with Some k -> falling k | None -> []

(* the status bar's progress: the pieces done of those known, Netscape's
 * thermometer *)
let progress_bar (x : float) (y : float) ((done_, known) : int * int) : P.shape list =
  let w = 100. and h = 10. in
  let filled = if known = 0 then 0. else w *. float_of_int done_ /. float_of_int known in
  Browser_draw.sunken x y w h @ if filled > 2. then [ box (P.rgb 0 0 128) (x +. 1.) (y +. 1.) (filled -. 2.) (h -. 2.) ] else []

(* the throbber's place in its fall, by the frame's clock, while busy *)
let phase (computer : P.computer) (m : model) : int option =
  let (P.Time now) = computer.time in
  if Tab.busy m.tab then Some (int_of_float (now *. 12.) mod meteors) else None

(* the Location field's text; being edited, its part that shows, over
 * the selection's band and the caret *)
let location_drawn (width : float) (m : model) : P.shape list =
  let f = m.location and room = room width in
  if not m.editing then text (fitted ~keep_end:false f.text room) text_x 27.
  else
    let place i = text_x +. Text_field.place measure f ~room i in
    let a = min f.anchor f.caret and b = max f.anchor f.caret in
    let from = Text_field.first_shown measure f ~room in
    let rest = String.sub f.text from (String.length f.text - from) in
    (if a < b then [ box (P.rgb 180 213 254) (place a) 12. (place b -. place a) 20. ]
     else [])
    @ [ box (P.rgb 0 0 0) (place f.caret) 12. 1. 20. ]
    @ text (fitted ~keep_end:false rest room) text_x 27.

(* the window's shapes, from all that they are made of *)
let view_simple (computer : P.computer) (m : model) (over : string option) : P.shape list =
  let screen = computer.screen in
  let width = screen.width and height = screen.height in
  let top = top m in
  let visible = height -. top -. status_height in
  let scroll = Tab.scroll m.tab and z = zoom m in
  (* the page: what of it is in the window, its top left under the toolbar *)
  let page =
    match Tab.page m.tab with
    | None -> []
    | Some p ->
        let controls = Browser_draw.controls_drawn ~value:(Browser_page.value_of p) ~focus:(Tab.focus m.tab) ~editing:(Tab.editing m.tab) p.layout in
        let seen = List.filter_map (fun (top, bottom, shape) -> if bottom > scroll && top < scroll +. (visible /. z) then Some (Browser_draw.shape_of shape) else None) (p.drawn @ controls) in
        let r, g, b = match p.background with Some c -> c | None -> (255, 255, 255) in
        (* (a shape's move is not scaled by its own scale, Playground's
         * transform being the move, then the scale: the scroll, in the
         * page's units, is z times as much in the window's. old: (P.scale
         * z (P.move 0. scroll ...)), the page scrolled by scroll / z where
         * the lines kept were those from scroll: at 250%, a band of them
         * missing at the window's top, wider as one scrolled) *)
        [ box (P.rgb r g b) 0. top width visible; P.move 0. ((scroll *. z) -. top) (P.scale z (P.group seen)) ]
  in
  let toolbar =
    box grey 0. 0. width toolbar_height
    :: box (P.rgb 96 96 96) 0. (toolbar_height -. 1.) width 1.
    :: List.concat_map
         (fun (name, x, w) ->
           let l = if name = "Stop" && not (Tab.busy m.tab) then greyed else look in
           Browser_draw.raised x 8. w 28. @ text_in l name (x +. ((w -. Browser_text.metrics look name) /. 2.)) 27.)
         buttons
    @ text "Location:" location_x 27.
    @ Browser_draw.sunken field_x 8. (field_width width) 28.
    @ [ box (P.rgb 255 255 255) (field_x +. 2.) 10. (field_width width -. 4.) 24. ]
    @ location_drawn width m
    @ logo ~phase:(phase computer m) (width -. 46.) 4.
  in
  (* the tabs, the one shown white as its page *)
  let strip =
    if top = toolbar_height then []
    else
      let w = tab_width width m in
      box grey 0. toolbar_height width strip_height
      :: List.concat
           (List.mapi
              (fun i t ->
                let x = float_of_int i *. w in
                (if i = List.length m.left then Browser_draw.sunken else Browser_draw.raised) x toolbar_height w strip_height
                @ text (fitted ~keep_end:false (title t) (w -. 12.)) (x +. 6.) (toolbar_height +. 17.))
              (tabs m))
  in
  (* the Location field's offers, the chosen one blue *)
  let offered =
    List.concat
      (List.mapi
         (fun i (p : Places.place) ->
           let y = toolbar_height -. 8. +. (float_of_int i *. offer_height) in
           box (if i = m.choice then P.rgb 200 210 255 else P.rgb 255 255 255) field_x y (field_width width) offer_height
           :: text (fitted ~keep_end:false (if p.title = "" then p.url else p.title ^ " -- " ^ p.url) (field_width width -. 12.)) (field_x +. 6.) (y +. 16.))
         (offers m))
  in
  (* the status bar: where the link under the mouse goes, or what the last load said *)
  let status =
    box grey 0. (height -. status_height) width status_height
    :: box (P.rgb 96 96 96) 0. (height -. status_height) width 1.
    :: text (fitted ~keep_end:false (match over with Some link when not (Tab.busy m.tab) -> link | _ -> Tab.said m.tab) (width -. if Tab.busy m.tab then 190. else 80.)) 8. (height -. 6.)
    @ (if Tab.busy m.tab then progress_bar (width -. 170.) (height -. 16.) (Tab.pieces m.tab) else [])
    (* the zoom, when it is not 100% *)
    @ text (Browser_zoom.label z) (width -. 50.) (height -. 6.)
  in
  let bar = Scrollbar.shapes (scrollbar width height m) in
  [ P.move screen.left screen.top (P.group (page @ bar @ toolbar @ strip @ status @ offered)) ]

(* opti: the shapes of the frame before given back, the very list,
 * when nothing they are made of has changed: the platform then draws
 * nothing (Redraw compares a frame's shapes with the last one's, and
 * two that are the same block of memory at once). A window at rest
 * on the Wikipedia article was 1.9 ms a frame, the page's shapes in
 * view listed again and compared (mini-chrome's Window_view.view).
 * old: view_simple at each frame; view=each is that way again *)
type shown = {
  page : Browser_page.t option;
  scroll : float;
  focus : Dom.element option;
  said : string;
  busy : bool;
  field : Text_field.t * bool;
  editing : Text_field.t option; (* the page's field's *)
  zoom : float;
  size : float * float * float * float;
  over : string option;
  titles : string list * int; (* the tabs', the one shown *)
  offer : Places.place list * int; (* the Location field's, the one chosen *)
  phase : int option; (* the throbber's *)
  pieces : int * int;
}

let memo : bool ref = ref true
let last : (shown * P.shape list) option ref = ref None

let view (computer : P.computer) (m : model) : P.shape list =
  seen := true;
  let screen = computer.screen in
  let z = zoom m in
  let over =
    let x = computer.mouse.mx -. screen.left and y = screen.top -. computer.mouse.my in
    if y > top m && y < screen.height -. status_height then Tab.link_at m.tab ~x:(x /. z) ~y:(((y -. top m) /. z) +. Tab.scroll m.tab) else None
  in
  let now =
    { page = Tab.page m.tab; scroll = Tab.scroll m.tab; focus = Tab.focus m.tab; said = Tab.said m.tab; busy = Tab.busy m.tab; field = (m.location, m.editing); editing = Tab.editing m.tab; zoom = z;
      size = (screen.width, screen.height, screen.left, screen.top); over;
      titles = ((if m.left = [] && m.right = [] then [] else List.map title (tabs m)), List.length m.left); offer = (offers m, m.choice); phase = phase computer m; pieces = Tab.pieces m.tab }
  in
  let same (a : shown) (b : shown) : bool =
    (match (a.page, b.page) with Some p, Some q -> p == q | None, None -> true | _ -> false)
    && (match (a.focus, b.focus) with Some e, Some f -> e == f | None, None -> true | _ -> false)
    && a.scroll = b.scroll && a.said = b.said && a.busy = b.busy && a.field = b.field && a.editing = b.editing && a.zoom = b.zoom && a.size = b.size && a.over = b.over && a.titles = b.titles && a.offer = b.offer && a.phase = b.phase && a.pieces = b.pieces
  in
  match !last with
  | Some (was, shapes) when !memo && same was now -> shapes
  | _ ->
      let shapes = view_simple computer m over in
      last := Some (now, shapes);
      shapes

(* what the tab gave a program (Helpers): the document written
 * to a file, if the program is given one, and the program started
 * beside the window *)
let helped (caps : < caps; .. >) (m : model) : model =
  match Tab.take_job m.tab with
  | None, _ -> m
  | Some (rule, url, body), tab ->
      let file =
        Option.map
          (fun bytes ->
            let dir = try CapSys.getenv caps "TMPDIR" with Not_found -> "/tmp" in
            let path = Filename.concat dir (Printf.sprintf "mini-netscape-%d-%s" (Hashtbl.hash url) (Filename.basename (fst (Browser_url.split_query (fst (Browser_url.split_fragment url)))))) in
            Logs.info (fun m -> m "writing %s, for %s" path (Helpers.name rule));
            FS.write caps (Fpath.v path) bytes;
            path)
          body
      in
      Helpers.run caps (Helpers.command rule ~url ~file);
      { m with tab }

let update (caps : < caps; .. >) (computer : P.computer) (m : model) : model =
  let m = saved caps (helped caps (update_window caps computer m)) in
  (* (mini-ml's threads: the worker's turn) *)
  if Tab_worker.out () then Thread.yield ();
  m

(*****************************************************************************)
(* Entry point *)
(*****************************************************************************)

(* the profile's directory: profile=DIR, or the user's; profile=off, none *)
let profile_dir (caps : < caps; .. >) (flags : P.flags) : string option =
  match List.assoc_opt "profile" flags with Some "off" -> None | Some dir -> Some dir | None -> Browser_profile.default_dir caps

let app (caps : < caps; .. >) (flags : P.flags) (profile : string option) ((kept, cookies, places) : Browser_profile.t * Cookie.jar * Places.t) =
  (* url=address, or the address alone (as Netscape's own command
   * line): a word with a ':', a '/' or a '.', which no flag's name has
   * (one with a '=' in it, a query's, comes as a flag cut there) *)
  let bare = List.find_map (fun (n, v) -> if String.exists (fun c -> c = ':' || c = '/' || c = '.') n then Some (if v = "" then n else n ^ "=" ^ v) else None) flags in
  let address = match (List.assoc_opt "url" flags, bare) with Some a, _ | None, Some a -> a | None, None -> "about:home" in
  let jar = Cookie_jar.create ~now:(CapUnix.gettimeofday caps) cookies in
  (* https_proxy=host:port, the requests' proxy (Http_client.proxy) *)
  (match String.split_on_char ':' (try CapSys.getenv caps "https_proxy" with Not_found -> "") with
   | [ h; p ] when int_of_string_opt p <> None -> Http_client.proxy := Some (h, int_of_string p)
   | _ -> ());
  (* the helper programs: the profile's, ~/.mailcap's, the built-in
   * ones, those on the PATH; none with helpers=off (the tests: a
   * frame dumped starts no program) *)
  let helpers =
    if List.assoc_opt "helpers" flags = Some "off" then []
    else
      Helpers.available caps (kept.helpers @ Helpers.mailcap caps @ Helpers.defaults)
  in
  let blank = Tab.with_helpers helpers (Tab.with_jar jar (Tab.with_scripts (List.assoc_opt "scripts" flags <> Some "off") (Tab.empty P.default_width about))) in
  let tab = Tab.visit blank address in
  (* console=on: and what the engine's debugging switches say, if a
   * host sets one (Js_value.say) *)
  if List.assoc_opt "keep" flags = Some "off" then Tab.keeps := false;
  if List.assoc_opt "settle" flags = Some "off" then Tab.settles := false;
  if List.assoc_opt "draw" flags = Some "all" then Browser_draw.lazily := false;
  if List.assoc_opt "view" flags = Some "each" then memo := false;
  (match List.assoc_opt "worker" flags with Some "off" -> Tab_worker.working := Inline | Some "wait" -> Tab_worker.working := Waited | _ -> ());
  if List.assoc_opt "console" flags = Some "on" then Js_value.say := (fun line -> Console.eprint caps (line ^ "\n"));
  (* strict=on: a page's script refused whole if it does not parse, a
   * DOM method this browser lacks a TypeError, as a browser has them;
   * by default both are passed over with a warning (plan_browser.md, C) *)
  if List.assoc_opt "strict" flags = Some "on" then (Browser_script.strict := true; Js_eval.lenient := false);
  P.game view (update caps)
    { tab; left = []; right = []; blank; places; choice = -1; location = Text_field.focused (Tab.url tab); editing = false; fresh = false; down = false; pressed_at = -1.; selecting = false; grab = None; marking = false; repeat = None; before = []; cursor = P.Arrow; zooms = kept.zooms;
      console = (if List.assoc_opt "console" flags = Some "on" then Some 0 else None); jar; profile; window = kept.window; kept = (kept, 0, places); piece = None; later = [] }

let () =
  Cap.main (fun caps ->
      (* (-help: the usage, and the end, Exit.ExitCode) *)
      Exit.exit caps @@ Exit.catch @@ fun () ->
      (* the traces' reporter, before the flags: -v, -debug (Session) *)
      Logging.setup caps ~name:"mini-netscape";
      let flags = Playground_platform.flags caps in
      let profile = profile_dir caps flags in
      let (kept : Browser_profile.t), cookies = match profile with Some dir -> Browser_profile.load caps ~dir | None -> (Browser_profile.empty, []) in
      let places = match profile with Some dir -> Browser_profile.load_places caps ~dir | None -> Places.empty in
      (* the screen as large as the window (Session's flag window): the
       * size it had last, if the profile says and the user does not *)
      let asked = if List.mem_assoc "window" flags then [] else [ ("window", match kept.window with Some (w, h) -> Printf.sprintf "%dx%d" w h | None -> "") ] in
      (* heap=modest: pages are kept, tens of megabytes (Plan9_loop: a
       * game's heap is eight times what is alive, a browser's halves
       * then at their largest at once; mini-page's and mini-office's) *)
      (* idle=wait: a page at rest looked at 4 times a second and not 60
       * (Plan9_loop), as mini-files. A page being loaded is not at rest:
       * the throbber turns while the tab is busy ([phase]), and a
       * script that changes the page changes the picture. On m-IX's
       * page, netscape at rest on an article took all the processor,
       * some 11 frames a second of update, view and comparison. *)
      (try Playground_platform.run_app caps ((("heap", "modest") :: ("idle", "wait") :: asked) @ flags) (app caps flags profile (kept, cookies, places))
      with Failure msg ->
        Console.eprint caps (msg ^ "\n");
        CapStdlib.exit caps 1);
      Exit.OK)
