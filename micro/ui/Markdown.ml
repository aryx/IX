(*s: micro/ui/Markdown.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * A document's file: the styles of a text (Texts.style) stored as
 * Markdown's few marks, so that a page is still a text file that cat
 * shows and any editor edits, and no second format is needed:
 *
 *     # A heading            the line a heading
 *     **strong**, *emphasis* and `code`
 *
 * The marks do not cross a line: write() closes them at its end and
 * opens them again on the next, and read() takes a mark that does not
 * close on its line as a character. A pair of * meant as stars is read
 * as marks, as in Markdown; inside code, nothing is a mark but `. What
 * write() writes, read() reads back the same.
 *
 * An element is written as the phrase that made it, {{Calc.element ()}},
 * not Markdown's; read() runs it again through the toplevel (Command),
 * and keeps it as text when it fails.
 *
 * dropped:
 * Against t-IX's office (TinyOffice) and troff (TinyTroff): the boxes
 * placed on a page, an element here being in a line of the text; the
 * sheet in the page's file (a sheet is a file of its own, Sheet) and
 * the drawing; the pages and \newpage; the office's undo, and its marks
 * beyond Markdown's (\u{}, \large{}); and troff's PDF and HTML, a page
 * here being read in its pane, never printed.
 *)

(*****************************************************************************)
(* The files and the marks *)
(*****************************************************************************)

(*s: function [[Markdown.is_doc]] *)
(* Whether the file is a document: its name ends in .md. *)
let is_doc (file : string) : bool = String.ends_with ".md" file
(*e: function [[Markdown.is_doc]] *)

(*s: function [[Markdown.mark]] *)
let mark (l : Texts.style) : string =
  match l with
  | Texts.Strong | Texts.Heading -> "**"
  | Texts.Emphasis -> "*"
  | Texts.Code -> "`"
  (* a program's styles are a view's (Syntax), never a document's *)
  | _ -> ""
(*e: function [[Markdown.mark]] *)

(*****************************************************************************)
(* Reading *)
(*****************************************************************************)

(*s: type [[Markdown.reading]] *)
(* The characters without their marks, and the runs of styles, (from,
 * to, style), the last first. *)
type reading = {
  s : string;
  out : Buffer.t;
  mutable runs : (int * int * Texts.style) list;
  mutable style : Texts.style;  (* the current run's *)
  mutable start : int;
  mutable elements : (int * string) list;  (* {{phrase}}: its place *)
}
(*e: type [[Markdown.reading]] *)

(*s: function [[Markdown.switch]] *)
let switch (r : reading) (l : Texts.style) : unit =
  let here = Buffer.length r.out in
  r.runs <- (r.start, here, r.style) :: r.runs;
  r.start <- here;
  r.style <- l
(*e: function [[Markdown.switch]] *)

(*s: function [[Markdown.same]] *)
(* [same s i m k]: m's characters from k are s's from i + k. *)
let rec same (s : string) (i : int) (m : string) (k : int) : bool =
  k = String.length m || (s.[i + k] = m.[k] && same s i m (k + 1))
(*e: function [[Markdown.same]] *)

(*s: function [[Markdown.at]] *)
(* Whether m is at i. opti: m compared in place, where a String.sub of s
 * was made at each character and compared: Web.wp "OCaml" ran 23% fewer
 * instructions.
 * old: i + n <= String.length r.s && String.sub r.s i n = m *)
let at (r : reading) (i : int) (m : string) : bool =
  i + String.length m <= String.length r.s && same r.s i m 0
(*e: function [[Markdown.at]] *)

(*s: function [[Markdown.closed]] *)
(* Whether m is again on the line after i. *)
let rec closed (r : reading) (i : int) (m : string) : bool =
  i < String.length r.s && r.s.[i] <> '\n' && (at r i m || closed r (i + 1) m)
(*e: function [[Markdown.closed]] *)

(*s: function [[Markdown.toggle]] *)
(* The mark at i, toggled: the characters it takes. A mark opens only
 * if it closes on its line. *)
let toggle (r : reading) (i : int) : int =
  let is (m : string) (l : Texts.style) : bool =
    at r i m
    && (r.style = l
       || (r.style = Texts.Plain && closed r (i + String.length m) m))
  in
  let flip (l : Texts.style) : unit =
    switch r (if r.style = l then Texts.Plain else l)
  in
  match r.style with
  | Texts.Code when at r i "`" -> flip Texts.Code; 1
  | Texts.Heading | Texts.Code -> 0
  | _ when is "**" Texts.Strong -> flip Texts.Strong; 2
  | _ when is "*" Texts.Emphasis && not (at r i "**") ->
      flip Texts.Emphasis; 1
  | _ when is "`" Texts.Code -> flip Texts.Code; 1
  | _ -> 0
(*e: function [[Markdown.toggle]] *)

(*s: function [[Markdown.read]] *)
let read (s : string) : Texts.t =
  let r =
    { s; out = Buffer.create (String.length s); runs = []; style = Texts.Plain;
      start = 0; elements = [] }
  in
  let i = ref 0 in
  let line_start = ref true in
  while !i < String.length s do
    if !line_start && r.style = Texts.Plain && at r !i "# " then begin
      switch r Texts.Heading;
      i := !i + 2
    end;
    line_start := false;
    match s.[!i] with
    | '\n' ->
        if r.style = Texts.Heading then switch r Texts.Plain;
        Buffer.add_char r.out '\n';
        line_start := true;
        i := !i + 1
    | '{' when at r !i "{{" && closed r !i "}}" ->
        let e = ref (!i + 2) in
        while not (at r !e "}}") do e := !e + 1 done;
        let phrase = String.sub s (!i + 2) (!e - !i - 2) in
        r.elements <- (Buffer.length r.out, phrase) :: r.elements;
        Buffer.add_char r.out ' ';
        i := !e + 2
    | c ->
        (* opti: the marks tested only where one can start, not at each
         * character, which was a sixth of wp OCaml's instructions *)
        let k = if c = '*' || c = '`' then toggle r !i else 0 in
        if k = 0 then begin Buffer.add_char r.out c; i := !i + 1 end
        else i := !i + k
  done;
  switch r Texts.Plain;
  let t = Texts.create (Buffer.contents r.out) in
  Texts.set_styles t r.runs;
  (* each element made, its place a space until then; the last first,
   * so the places before stay *)
  r.elements |> List.iter (fun ((at, phrase) : int * string) ->
    Texts.delete t at (at + 1);
    try
      let e : UI.element = Command.value phrase "UI.element" in
      Texts.insert_element t at phrase e
    with _ -> Texts.insert t at ("{{" ^ phrase ^ "}}")
  );
  t
(*e: function [[Markdown.read]] *)

(*****************************************************************************)
(* Writing *)
(*****************************************************************************)

(*s: function [[Markdown.write]] *)
let write (t : Texts.t) : string =
  let out = Buffer.create (Texts.length t) in
  let opened = ref Texts.Plain in
  let close () : unit =
    if !opened <> Texts.Heading then Buffer.add_string out (mark !opened);
    opened := Texts.Plain
  in
  for i = 0 to Texts.length t - 1 do
    let c = Texts.get t i in
    let l = Texts.style t i in
    let line_start = i = 0 || Texts.get t (i - 1) = '\n' in
    match c with
    | _ when c = Texts.element_char ->
        Buffer.add_string out ("{{" ^ Texts.phrase t i ^ "}}")
    | '\n' -> close (); Buffer.add_char out c
    | _ when line_start && l = Texts.Heading ->
        Buffer.add_string out "# ";
        opened := Texts.Heading;
        Buffer.add_char out c
    | _ ->
        (* a heading's style inside a line is written as strong *)
        let l = if l = Texts.Heading then Texts.Strong else l in
        if l <> !opened && !opened <> Texts.Heading then begin
          close ();
          Buffer.add_string out (mark l);
          opened := l
        end;
        Buffer.add_char out c
  done;
  close ();
  Buffer.contents out
(*e: function [[Markdown.write]] *)
(*e: micro/ui/Markdown.ml *)
