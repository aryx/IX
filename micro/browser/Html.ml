(*s: micro/browser/Html.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * A page of HTML to Markdown's few marks, which ui/Markdown reads as a text
 * with its styles, so that a page is shown as a document is:
 *
 *     <h2>History</h2>               # History
 *     <p>A <b>typed</b> language,    A **typed** language, from
 *     from <a href="./ML">ML</a>     ML[1]
 *     ...
 *                                    # Links
 *                                    [1] `Web.www "https://.../ML"`
 *
 * A link is shown as Oberon shows one: its text and a number, and the
 * page's end lists the numbers with the phrase that opens each link,
 * code that a click runs; a click on the number in the text runs it
 * too, as a footnote's (Desktop's reference). So following a link needs
 * nothing of the panes.
 *
 * A paragraph is one line, which the view breaks between its words.
 * The spaces are collapsed but in pre; script, style, head and sup
 * (Wikipedia's notes) are left out; the cells of a table are put on
 * its row's line. A mark is closed at a line's end, as Markdown wants. The
 * letters beyond ASCII are a ?, but for the dashes and quotes of
 * UTF-8, which are common and have an ASCII twin.
 *
 * dropped:
 * Against t-IX's TinyBrowser/Html and Layout: the tables laid out in
 * columns, the pictures, the fonts' sizes, the forms, the classes that
 * hide a part, <base>, and the page drawn as it comes.
 *)

(*s: type [[Html.page]] *)
type page = {
  out : Buffer.t;
  mutable last : char;  (* out's last character *)
  mutable prev : char;  (* and the one before *)
  mutable skip : string;  (* the tag left out until its end, or "" *)
  (*s: [[Html.page]] fields, spaces *)
  mutable space : bool;  (* a space before the next word *)
  mutable pre : bool;  (* in a pre, whose spaces and lines are kept *)
  (*e: [[Html.page]] fields, spaces *)
  (*s: [[Html.page]] fields, styles *)
  mutable style : string;  (* the mark open: "", "**", "*" or "`" *)
  mutable heading : bool;  (* in a heading, which has no other mark *)
  (*e: [[Html.page]] fields, styles *)
  (*s: [[Html.page]] fields, links *)
  base : Http.url;  (* the page's own, which a link may be relative to *)
  mutable href : string;  (* the link open, or "" *)
  mutable since : int;  (* out's length at the link's start *)
  mutable links : string list;  (* the last first *)
  mutable nlinks : int;  (* links' length *)
  (*e: [[Html.page]] fields, links *)
}
(*e: type [[Html.page]] *)

(*****************************************************************************)
(* The output *)
(*****************************************************************************)

(*s: function [[Html.add]] *)
let add (p : page) (s : string) : unit =
  if s <> "" then begin
    let n = String.length s in
    Buffer.add_string p.out s;
    p.prev <- (if n > 1 then String.get s (n - 2) else p.last);
    p.last <- String.get s (n - 1)
  end
(*e: function [[Html.add]] *)

(*s: function [[Html.put]] *)
(* [put p s]: s after the space waiting, if any. *)
let put (p : page) (s : string) : unit =
  if p.space && p.last <> '\n' && p.last <> ' ' then add p " ";
  p.space <- false;
  add p s
(*e: function [[Html.put]] *)

(*s: function [[Html.mark]] *)
(* [mark p m]: the mark m opened, the open one closed first; "" closes
 * it. *)
let mark (p : page) (m : string) : unit =
  if not p.heading && p.style <> m then begin
    add p p.style;
    put p m;
    p.style <- m
  end
(*e: function [[Html.mark]] *)

(*s: function [[Html.newline]] *)
(* [newline p blank]: a new line, after an empty one when blank. *)
let newline (p : page) (blank : bool) : unit =
  mark p "";
  p.heading <- false;
  p.space <- false;
  if p.last <> '\n' then add p "\n";
  if blank && p.prev <> '\n' then add p "\n"
(*e: function [[Html.newline]] *)

(*****************************************************************************)
(* Tags *)
(*****************************************************************************)

(*s: function [[Html.scan]] *)
(* [scan s i c quotes q]: from i, where c is next in s, or s's length;
 * with quotes, c is looked for out of them only (a > in an attribute's
 * value), q being the quote open or ' '. *)
let rec scan (s : string) (i : int) (c : char) (quotes : bool) (q : char)
    : int =
  if i >= String.length s then i
  else
    let d = s.[i] in
    if d = c && q = ' ' then i
    else if quotes && (d = '"' || d = '\'') then
      scan s (i + 1) c quotes (if q = ' ' then d else if q = d then ' ' else q)
    else scan s (i + 1) c quotes q
(*e: function [[Html.scan]] *)

(*s: function [[Html.upto]] *)
(* opti: a tail call a character, where a loop's two refs were read and
 * written: the tags' scan, most of a page's bytes, a fifth faster.
 * old: a while over refs i and q *)
let upto (s : string) (i : int) (c : char) (quotes : bool) : int =
  scan s i c quotes ' '
(*e: function [[Html.upto]] *)

(*s: function [[Html.entity]] *)
let entity (e : string) : string =
  match e with
  | "amp" -> "&"
  | "lt" -> "<"
  | "gt" -> ">"
  | "quot" -> "\""
  | "apos" | "#39" -> "'"
  | "nbsp" -> " "
  | _ ->
      let n = try int_of_string (Http.drop 1 e) with Failure _ -> 0 in
      if n > 31 && n < 127 then String.make 1 (Char.chr n) else "?"
(*e: function [[Html.entity]] *)

(*s: type [[Html.kind]] *)
(* What a tag does, by its name. *)
type kind =
  | Skip  (* left out until its end *)
  | Heading
  | Block  (* on lines of its own, after an empty one *)
  | Line  (* on a line of its own *)
  | Item
  | Pre
  | Cell
  | Style of string  (* its mark *)
  | Anchor
(*e: type [[Html.kind]] *)

(*s: constant [[Html.kinds]] *)
(* opti: a table, where each tag's name was compared with up to 35
 * names (a <span>, Wikipedia's commonest, with all of them) *)
let kinds : (string, kind) Hashtbl.t =
  let t = Hashtbl.create 64 in
  let add (k : kind) (l : string list) : unit =
    List.iter (fun (n : string) -> Hashtbl.replace t n k) l in
  add Skip [ "script"; "style"; "head"; "sup" ];
  add Heading [ "h1"; "h2"; "h3"; "h4"; "h5"; "h6" ];
  add Block [ "p"; "table"; "ul"; "ol"; "blockquote"; "dl" ];
  add Line [ "div"; "br"; "tr"; "dt"; "dd"; "section"; "figcaption" ];
  add Item [ "li" ];
  add Pre [ "pre" ];
  add Cell [ "td"; "th" ];
  add (Style "**") [ "b"; "strong" ];
  add (Style "*") [ "i"; "em" ];
  add (Style "`") [ "code"; "tt"; "kbd" ];
  add Anchor [ "a" ];
  t
(*e: constant [[Html.kinds]] *)

(*s: function [[Html.at]] *)
(* [at s i m k]: whether m's characters from k are s's from i + k. *)
let rec at (s : string) (i : int) (m : string) (k : int) : bool =
  k = String.length m
  || (i + k < String.length s && s.[i + k] = m.[k] && at s i m (k + 1))
(*e: function [[Html.at]] *)

(*s: function [[Html.anchor]] *)
(* [anchor p closing t]: an <a>, its text t between < and >, or its
 * end. A link with no text, a picture's, is dropped. *)
let anchor (p : page) (closing : bool) (t : string) : unit =
  match () with
  | () when closing && p.href <> "" && Buffer.length p.out = p.since ->
      p.href <- ""
  | () when closing && p.href <> "" ->
      p.links <- Http.show (Http.resolve p.base p.href) :: p.links;
      p.nlinks <- p.nlinks + 1;
      p.href <- "";
      put p ("[" ^ string_of_int p.nlinks ^ "]")
  | () when closing -> ()
  | () ->
      let n = String.length t and h = ref 0 in
      while !h + 6 < n && not (at t !h "href=\"" 0) do incr h done;
      let v = if !h + 6 < n then Http.drop (!h + 6) t else "#" in
      if String.get v 0 <> '#' then
        p.href <- String.sub v 0 (upto v 0 '"' false);
      p.since <- Buffer.length p.out
(*e: function [[Html.anchor]] *)

(*s: function [[Html.tag]] *)
(* [tag p t]: a tag, its text t between < and >. *)
let tag (p : page) (t : string) : unit =
  let closing = t <> "" && String.get t 0 = '/' in
  let t = if closing then Http.drop 1 t else t in
  let e = ref 0 in
  while !e < String.length t && String.get t !e <> ' '
        && String.get t !e <> '/' && String.get t !e <> '\n' do incr e done;
  let name = String.sub t 0 !e in
  match Hashtbl.find_opt kinds name with
  | _ when p.skip <> "" -> if closing && name = p.skip then p.skip <- ""
  | None -> ()
  | Some Skip -> if not closing then p.skip <- name
  | Some Heading ->
      newline p true;
      if not closing then begin add p "# "; p.heading <- true end
  | Some Block -> newline p true
  | Some Line -> newline p false
  | Some Item -> newline p false; if not closing then put p "- "
  | Some Pre -> newline p true; p.pre <- not closing
  | Some Cell -> p.space <- true
  | Some (Style m) -> mark p (if closing then "" else m)
  (*s: [[Html.tag()]] case of a link *)
  | Some Anchor -> anchor p closing t
  (*e: [[Html.tag()]] case of a link *)
(*e: function [[Html.tag]] *)

(*****************************************************************************)
(* Text *)
(*****************************************************************************)

(*s: function [[Html.text]] *)
(* [text p c]: the character c of a text. *)
let text (p : page) (c : char) : unit =
  match c with
  | _ when p.skip <> "" -> ()
  | '\n' when p.pre -> mark p ""; add p "\n"
  | ' ' | '\n' | '\t' | '\r' when not p.pre -> p.space <- true
  | _ ->
      (* opti: put's work for one character, without a string made for it *)
      if p.space && p.last <> '\n' && p.last <> ' ' then add p " ";
      p.space <- false;
      let c = if c = '`' then '\'' else c in
      Buffer.add_char p.out c;
      p.prev <- p.last;
      p.last <- c
(*e: function [[Html.text]] *)

(*s: function [[Html.code_at]] *)
let code_at (s : string) (i : int) : int =
  if i < String.length s then Char.code (String.get s i) else 0
(*e: function [[Html.code_at]] *)

(*s: function [[Html.utf8]] *)
(* [utf8 s i]: the UTF-8 letter at i of s, as ASCII: what it is, its
 * length. *)
let utf8 (s : string) (i : int) : string * int =
  let a = code_at s i and b = code_at s (i + 1) and c = code_at s (i + 2) in
  let dash = a = 0xE2 && b = 0x80 in
  match () with
  | () when a = 0xC2 && b = 0xA0 -> (" ", 2)
  | () when dash && (c = 0x93 || c = 0x94) -> ("-", 3)
  | () when dash && (c = 0x98 || c = 0x99) -> ("'", 3)
  | () when dash && (c = 0x9C || c = 0x9D) -> ("\"", 3)
  | () when dash -> ("?", 3)
  | () when a < 0xC0 -> ("", 1)
  | () -> ("?", (if a >= 0xF0 then 4 else if a >= 0xE0 then 3 else 2))
(*e: function [[Html.utf8]] *)

(*****************************************************************************)
(* The page *)
(*****************************************************************************)

(*s: function [[Html.markdown]] *)
(* [markdown base s]: the page s, from base, in Markdown. *)
let markdown (base : Http.url) (s : string) : string =
  let p =
    {
      out = Buffer.create (String.length s / 2); last = '\n'; prev = '\n';
      skip = "";
      (*s: [[Html.markdown()]] spaces *)
      space = false; pre = false;
      (*e: [[Html.markdown()]] spaces *)
      (*s: [[Html.markdown()]] styles *)
      style = ""; heading = false;
      (*e: [[Html.markdown()]] styles *)
      (*s: [[Html.markdown()]] links *)
      base; href = ""; since = 0; links = []; nlinks = 0;
      (*e: [[Html.markdown()]] links *)
    }
  in
  let n = String.length s and i = ref 0 in
  while !i < n do
    let c = String.get s !i in
    match () with
    | () when c = '<' && at s !i "<!--" 0 ->
        i := !i + 4;
        while !i + 2 < n && not (at s !i "-->" 0) do incr i done;
        i := !i + 3
    | () when c = '<' ->
        let e = upto s !i '>' true in
        tag p (String.sub s (!i + 1) (max 0 (e - !i - 1)));
        i := e + 1
    | () when c = '&'
              && String.contains (String.sub s !i (min 10 (n - !i))) ';' ->
        let e = upto s !i ';' false in
        let name = String.sub s (!i + 1) (e - !i - 1) in
        if p.skip = "" then put p (entity name);
        i := e + 1
    | () when Char.code c >= 128 ->
        let a, k = utf8 s !i in
        if p.skip = "" then put p a;
        i := !i + k
    | () ->
        text p c;
        incr i
  done;
  newline p true;
  (*s: [[Html.markdown()]] list the links *)
  if p.links <> [] then add p "# Links\n";
  List.rev p.links |> List.iteri (fun k u ->
    add p ("[" ^ string_of_int (k + 1) ^ "] `Web.www \"" ^ u ^ "\"`\n")
  );
  (*e: [[Html.markdown()]] list the links *)
  Buffer.contents p.out
(*e: function [[Html.markdown]] *)
(*e: micro/browser/Html.ml *)
