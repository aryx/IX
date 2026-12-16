(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * A page of HTML to Markdown's few marks, which Doc reads into a text
 * with its looks, so that a page is shown as a document is:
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
 * too, as a footnote's (System's reference). So following a link needs
 * nothing of the viewers.
 *
 * A paragraph is one line, which the frame breaks between its words.
 * The spaces are collapsed but in pre; script, style, head and sup
 * (Wikipedia's notes) are left out; the cells of a table are put on
 * its row's line. A mark is closed at a line's end, as Doc wants. The
 * letters beyond ASCII are a ?, but for the dashes and quotes of
 * UTF-8, which are common and have an ASCII twin.
 *
 * dropped:
 * Against t-IX's TinyBrowser/Html and Layout: the tables laid out in
 * columns, the pictures, the fonts' sizes, the forms, the classes that
 * hide a part, <base>, and the page drawn as it comes.
 *)

type page = {
  base : Http.url;
  out : Buffer.t;
  mutable last : char;  (* out's last character *)
  mutable prev : char;  (* and the one before *)
  mutable look : string;  (* the mark open: "", "**", "*" or "`" *)
  mutable space : bool;  (* a space before the next word *)
  mutable skip : string;  (* the tag left out until its end, or "" *)
  mutable heading : bool;
  mutable pre : bool;
  mutable href : string;  (* the link open, or "" *)
  mutable since : int;  (* out's length at the link's start *)
  mutable links : string list;  (* the last first *)
  mutable nlinks : int;  (* links' length *)
}

let add (p : page) (s : string) : unit =
  if s <> "" then begin
    let n = String.length s in
    Buffer.add_string p.out s;
    p.prev <- (if n > 1 then String.get s (n - 2) else p.last);
    p.last <- String.get s (n - 1)
  end

(* s after the space waiting, if any. *)
let put (p : page) (s : string) : unit =
  if p.space && p.last <> '\n' && p.last <> ' ' then add p " ";
  p.space <- false;
  add p s

(* The mark m opened, the open one closed first; "" closes it. *)
let mark (p : page) (m : string) : unit =
  if not p.heading && p.look <> m then begin
    add p p.look;
    put p m;
    p.look <- m
  end

(* A new line, after an empty one when blank. *)
let newline (p : page) (blank : bool) : unit =
  mark p "";
  p.heading <- false;
  p.space <- false;
  if p.last <> '\n' then add p "\n";
  if blank && p.prev <> '\n' then add p "\n"

(* From i, where c is next in s, or s's length; with quotes, c is
 * looked for out of them only (a > in an attribute's value). *)
let rec scan (s : string) (i : int) (c : char) (quotes : bool) (q : char) : int =
  if i >= String.length s then i
  else
    let d = s.[i] in
    if d = c && q = ' ' then i
    else if quotes && (d = '"' || d = '\'') then
      scan s (i + 1) c quotes (if q = ' ' then d else if q = d then ' ' else q)
    else scan s (i + 1) c quotes q

(* opti: a tail call a character, where a loop's two refs were read and
 * written: the tags' scan, most of a page's bytes, a fifth faster.
 * old: a while over refs i and q *)
let upto (s : string) (i : int) (c : char) (quotes : bool) : int =
  scan s i c quotes ' '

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

(* What a tag does, by its name. *)
type kind =
  | Skip  (* left out until its end *)
  | Heading
  | Block  (* on lines of its own, after an empty one *)
  | Line  (* on a line of its own *)
  | Item
  | Pre
  | Cell
  | Look of string  (* its mark *)
  | Anchor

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
  add (Look "**") [ "b"; "strong" ];
  add (Look "*") [ "i"; "em" ];
  add (Look "`") [ "code"; "tt"; "kbd" ];
  add Anchor [ "a" ];
  t

(* m's characters are s's from i *)
let rec at (s : string) (i : int) (m : string) (k : int) : bool =
  k = String.length m
  || (i + k < String.length s && s.[i + k] = m.[k] && at s i m (k + 1))

(* A tag: its text between < and >. *)
let tag (p : page) (t : string) : unit =
  let closing = t <> "" && String.get t 0 = '/' in
  let t = if closing then Http.drop 1 t else t in
  let e = ref 0 in
  while !e < String.length t && String.get t !e <> ' ' && String.get t !e <> '/'
        && String.get t !e <> '\n' do incr e done;
  let name = String.sub t 0 !e in
  let look (m : string) : unit = mark p (if closing then "" else m) in
  if p.skip <> "" then (if closing && name = p.skip then p.skip <- "")
  else
    match Hashtbl.find_opt kinds name with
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
    | Some (Look m) -> look m
    | Some Anchor ->
        if closing && p.href <> "" && Buffer.length p.out = p.since then
          p.href <- ""  (* a picture's *)
        else if closing && p.href <> "" then begin
          p.links <- Http.show (Http.resolve p.base p.href) :: p.links;
          p.nlinks <- p.nlinks + 1;
          p.href <- "";
          put p ("[" ^ string_of_int p.nlinks ^ "]")
        end
        else if not closing then begin
          let h = ref 0 in
          while !h + 6 < String.length t && not (at t !h "href=\"" 0) do incr h done;
          let v = if !h + 6 < String.length t then Http.drop (!h + 6) t else "#" in
          if String.get v 0 <> '#' then p.href <- String.sub v 0 (upto v 0 '"' false);
          p.since <- Buffer.length p.out
        end

(* The character c of a text. *)
let text (p : page) (c : char) : unit =
  if p.skip <> "" then ()
  else if p.pre && c = '\n' then begin mark p ""; add p "\n" end
  else if (c = ' ' || c = '\n' || c = '\t' || c = '\r') && not p.pre then
    p.space <- true
  else begin
    (* opti: put's work for one character, without a string made for it *)
    if p.space && p.last <> '\n' && p.last <> ' ' then add p " ";
    p.space <- false;
    let c = if c = '`' then '\'' else c in
    Buffer.add_char p.out c;
    p.prev <- p.last;
    p.last <- c
  end

(* The UTF-8 letter at i of s, as ASCII: what it is, its length. *)
let utf8 (s : string) (i : int) : string * int =
  let at (k : int) : int =
    if i + k < String.length s then Char.code (String.get s (i + k)) else 0 in
  let n = if at 0 >= 0xF0 then 4 else if at 0 >= 0xE0 then 3 else 2 in
  if at 0 = 0xC2 && at 1 = 0xA0 then (" ", 2)
  else if at 0 = 0xE2 && at 1 = 0x80 then
    ((if at 2 = 0x93 || at 2 = 0x94 then "-"
      else if at 2 = 0x98 || at 2 = 0x99 then "'"
      else if at 2 = 0x9C || at 2 = 0x9D then "\"" else "?"), 3)
  else if at 0 < 0xC0 then ("", 1)
  else ("?", n)

(* The page s, from base, in Markdown. *)
let markdown (base : Http.url) (s : string) : string =
  let p =
    { base; out = Buffer.create (String.length s / 2); last = '\n'; prev = '\n'; look = "";
      space = false; skip = ""; heading = false; pre = false; href = ""; since = 0;
      links = []; nlinks = 0 } in
  let n = String.length s and i = ref 0 in
  while !i < n do
    let c = String.get s !i in
    if c = '<' && !i + 3 < n && String.sub s !i 4 = "<!--" then begin
      i := !i + 4;
      while !i + 2 < n && String.sub s !i 3 <> "-->" do incr i done;
      i := !i + 3
    end
    else if c = '<' then begin
      let e = upto s !i '>' true in
      tag p (String.sub s (!i + 1) (max 0 (e - !i - 1)));
      i := e + 1
    end
    else if c = '&' && String.contains (String.sub s !i (min 10 (n - !i))) ';'
    then begin
      let e = upto s !i ';' false in
      if p.skip = "" then put p (entity (String.sub s (!i + 1) (e - !i - 1)));
      i := e + 1
    end
    else if Char.code c >= 128 then begin
      let a, k = utf8 s !i in
      if p.skip = "" then put p a;
      i := !i + k
    end
    else begin text p c; i := !i + 1 end
  done;
  newline p true;
  if p.links <> [] then add p "# Links\n";
  List.iteri
    (fun (k : int) (u : string) ->
      add p ("[" ^ string_of_int (k + 1) ^ "] `Web.www \"" ^ u ^ "\"`\n"))
    (List.rev p.links);
  Buffer.contents p.out
