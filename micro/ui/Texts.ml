(*s: micro/ui/Texts.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The document model: a text is its characters, edited in place, and
 * every text of u-IX is one: a file's, a pane's toolbar, the log of the
 * commands, the launcher's phrases to click. Each character has a style,
 * as Oberon's Texts give each piece a font and a colour; u-IX has one
 * font, so a style is a kind, and TextView chooses how it shows
 * (plan_micro_ix.md, "Stage 7: the document model").
 *)

(*****************************************************************************)
(* The types *)
(*****************************************************************************)

(*s: type [[Texts.style]] *)
(* Oberon's looks (Texts.ChangeLooks): there a font, a colour and an
 * offset. The first five are a document's; the others are a program's,
 * which Syntax gives each character of an OCaml text to show it, and
 * which no file stores: its keywords (by kind: the others, the ones of
 * control, of loops, of exceptions, of modules), the names it defines,
 * its modules, constructors and fields, its numbers, strings and
 * characters (Literal), comments, syncweb's marks, punctuation and
 * operators; then its parameters, locals and types, which are the
 * parser's, the functions where much of the time went, from a
 * profile, and the line of the first error (Ide). *)
type style =
  | Plain | Heading | Strong | Emphasis | Code
  | Keyword | Control | Loop | Exn | Modular
  | Defined | Module | Constructor | Field
  | Number | Literal | Comment | Mark | Punctuation | Operator
  | Param | Local | Type | Hot | Warm | Error
(*e: type [[Texts.style]] *)

(*s: constant [[Texts.element_char]] *)
(* An element (Oberon's, after Szyperski's Write): a character, '\001',
 * that stands for a UI.element#, drawn in its box of the line and
 * clicked there: a calculator in a page. The text keeps with it the
 * phrase that made it, which a document stores, to make it again when
 * read (Markdown): closures cannot be written. *)
let element_char : char = '\001'
(*e: constant [[Texts.element_char]] *)

(*s: type [[Texts.t]] *)
(* The characters in one string, made anew at each edit: a text of u-IX
 * is a page or two, and a string is the simplest model. The styles are
 * a second string, a byte a character; the elements a list, in the
 * order of their characters. Since the strings are never changed, the
 * text as it was before an edit is the three values it had, which past
 * keeps for an undo. *)
type t = {
  mutable s : string;
  mutable styles : string;
  mutable elements : (string * UI.element) list;  (* with their phrase *)
  mutable past : (string * string * (string * UI.element) list) list;
}
(*e: type [[Texts.t]] *)

(*****************************************************************************)
(* The characters and their styles *)
(*****************************************************************************)

(*s: functions [[Texts]] styles and bytes *)
(* A style's byte in t.styles. opti: a match, not a list of pairs
 * searched, which made a key typed in Desktop.ml's pane, its styles
 * scanned again (Syntax), 11% slower. *)
let style_byte (l : style) : char =
  match l with
  | Plain -> 'p' | Heading -> 'h' | Strong -> 's' | Emphasis -> 'e'
  | Code -> 'c' | Keyword -> 'k' | Control -> 'i' | Loop -> 'w'
  | Exn -> 'x' | Modular -> 'o' | Defined -> 'd' | Module -> 'M'
  | Constructor -> 'C' | Field -> 'f' | Number -> 'n' | Literal -> 'l'
  | Comment -> 'r' | Mark -> 'm' | Punctuation -> 'u' | Operator -> 'a'
  | Param -> 'P' | Local -> 'L' | Type -> 'T' | Hot -> 'H' | Warm -> 'W'
  | Error -> 'E'

(* The style of each byte: an array, since a view asks it of each
 * character it draws. *)
let styles_ : style array =
  let a = Array.make 128 Plain in
  [ Heading; Strong; Emphasis; Code; Keyword; Control; Loop; Exn;
    Modular; Defined; Module; Constructor; Field; Number; Literal;
    Comment; Mark; Punctuation; Operator; Param; Local; Type; Hot; Warm;
    Error ]
  |> List.iter (fun (l : style) -> a.(Char.code (style_byte l)) <- l);
  a

let of_byte (c : char) : style = styles_.(Char.code c)
(*e: functions [[Texts]] styles and bytes *)

(*s: function [[Texts.style]] *)
let style (t : t) (i : int) : style = of_byte t.styles.[i]
(*e: function [[Texts.style]] *)

(*s: function [[Texts.create]] *)
(* A text of plain characters. *)
let create (s : string) : t =
  { s; styles = String.make (String.length s) (style_byte Plain);
    elements = []; past = [] }
(*e: function [[Texts.create]] *)

(*s: function [[Texts.replace]] *)
(* [replace t u]: t's characters, styles and elements made u's, so that
 * a view showing t shows u (a page that came, Web.www). *)
let replace (t : t) (u : t) : unit =
  t.s <- u.s;
  t.styles <- u.styles;
  t.elements <- u.elements
(*e: function [[Texts.replace]] *)

(*s: functions [[Texts]] access *)
(* The characters, without the elements'. *)
let contents (t : t) : string =
  String.concat "" (String.split_on_char element_char t.s)
let length (t : t) : int = String.length t.s
let get (t : t) (i : int) : char = t.s.[i]

(* [sub t a b]: the characters from a to b, b excluded; sub_styles their
 * styles. *)
let sub (t : t) (a : int) (b : int) : string = String.sub t.s a (b - a)
let sub_styles (t : t) (a : int) (b : int) : string =
  String.sub t.styles a (b - a)
(*e: functions [[Texts]] access *)

(*s: function [[Texts.splice]] *)
(* [splice t a b s l]: the characters from a to b, b excluded, replaced
 * by s, their styles by l. *)
let splice (t : t) (a : int) (b : int) (s : string) (l : string) : unit =
  let n = length t in
  t.s <- String.sub t.s 0 a ^ s ^ String.sub t.s b (n - b);
  t.styles <- String.sub t.styles 0 a ^ l ^ String.sub t.styles b (n - b)
(*e: function [[Texts.splice]] *)

(*s: function [[Texts.set_styles]] *)
(* [set_styles t runs]: each run (a, z, l), the characters from a to z,
 * z excluded, given the style l. All in one copy of the styles: a page's
 * thousands of runs (Markdown.read) were each a copy of the whole, and wp
 * OCaml's 81 KB page ran 547 M instructions, 305 M with one, most of
 * the difference the collector's. *)
let set_styles (t : t) (runs : (int * int * style) list) : unit =
  let b = Bytes.of_string t.styles in
  runs |> List.iter (fun ((a, z, l) : int * int * style) ->
    Bytes.fill b a (z - a) (style_byte l)
  );
  t.styles <- Bytes.to_string b
(*e: function [[Texts.set_styles]] *)

(*s: function [[Texts.insert]] *)
(* [insert t at s]: s inserted before the character at, with the style
 * of the character before it, as typing goes on in the same style. *)
let insert (t : t) (at : int) (s : string) : unit =
  let l = if at > 0 then t.styles.[at - 1] else style_byte Plain in
  splice t at at s (String.make (String.length s) l)
(*e: function [[Texts.insert]] *)

(*****************************************************************************)
(* The elements *)
(*****************************************************************************)

(*s: function [[Texts.before]] *)
(* The elements before the character at. *)
let before (t : t) (at : int) : int =
  let n = ref 0 in
  for i = 0 to at - 1 do
    if t.s.[i] = element_char then n := !n + 1
  done;
  !n
(*e: function [[Texts.before]] *)

(*s: function [[Texts.delete]] *)
(* [delete t a b]: the characters from a to b removed, the elements
 * among them too. *)
let delete (t : t) (a : int) (b : int) : unit =
  let ka = before t a in
  let kb = before t b in
  t.elements <- List.filteri (fun k _ -> k < ka || k >= kb) t.elements;
  splice t a b "" ""
(*e: function [[Texts.delete]] *)

(*s: function [[Texts.insert_element]] *)
(* [insert_element t at phrase e]: e's character inserted before at, e
 * made by phrase ("Calc.element ()"). *)
let insert_element (t : t) (at : int) (phrase : string) (e : UI.element)
    : unit =
  let e = UI.guard e in
  let k = before t at in
  t.elements <-
    List.filteri (fun j _ -> j < k) t.elements
    @ ((phrase, e) :: List.filteri (fun j _ -> j >= k) t.elements);
  insert t at (String.make 1 element_char)
(*e: function [[Texts.insert_element]] *)

(*s: function [[Texts.element]] *)
(* The element the character at stands for, if it is one. *)
let element (t : t) (at : int) : UI.element option =
  if at < length t && t.s.[at] = element_char then
    Some (snd (List.nth t.elements (before t at)))
  else None
(*e: function [[Texts.element]] *)

(*s: function [[Texts.phrase]] *)
(* The phrase that made the element at. *)
let phrase (t : t) (at : int) : string = fst (List.nth t.elements (before t at))
(*e: function [[Texts.phrase]] *)

(*s: function [[Texts.elements]] *)
let elements (t : t) : UI.element list = List.map snd t.elements
(*e: function [[Texts.elements]] *)

(*s: function [[Texts.copy]] *)
(* [copy t a b]: a new text of t's characters from a to b, b excluded,
 * with their styles and their elements. *)
let copy (t : t) (a : int) (b : int) : t =
  let ka = before t a and kb = before t b in
  { s = sub t a b; styles = sub_styles t a b;
    elements = List.filteri (fun k _ -> k >= ka && k < kb) t.elements;
    past = [] }
(*e: function [[Texts.copy]] *)

(*s: function [[Texts.paste]] *)
(* [paste t at u]: u's characters, styles and elements inserted before
 * at. *)
let paste (t : t) (at : int) (u : t) : unit =
  let k = before t at in
  t.elements <-
    List.filteri (fun j _ -> j < k) t.elements
    @ u.elements @ List.filteri (fun j _ -> j >= k) t.elements;
  splice t at at u.s u.styles
(*e: function [[Texts.paste]] *)

(*****************************************************************************)
(* Undo *)
(*****************************************************************************)

(*s: constant [[Texts.undos]] *)
(* The states a text keeps: each holds the strings of a whole text. *)
let undos : int = 20
(*e: constant [[Texts.undos]] *)

(*s: function [[Texts.mark]] *)
(* [mark t]: t as it is now kept, for undo to bring back. *)
let mark (t : t) : unit =
  t.past <-
    List.filteri (fun k _ -> k < undos) ((t.s, t.styles, t.elements) :: t.past)
(*e: function [[Texts.mark]] *)

(*s: function [[Texts.undo]] *)
(* [undo t]: t as at its last mark, which is forgotten; false when t
 * has none. *)
let undo (t : t) : bool =
  match t.past with
  | [] -> false
  | (s, l, e) :: rest ->
      t.s <- s;
      t.styles <- l;
      t.elements <- e;
      t.past <- rest;
      true
(*e: function [[Texts.undo]] *)

(*****************************************************************************)
(* The lines *)
(*****************************************************************************)

(*s: function [[Texts.span]] *)
(* [span t at stop]: the characters around at up to those where stop
 * holds: from the one after the stop before at to the stop after it,
 * excluded. *)
let span (t : t) (at : int) (stop : int -> bool) : int * int =
  let rec back (i : int) : int =
    if i > 0 && not (stop (i - 1)) then back (i - 1) else i
  in
  let rec forth (i : int) : int =
    if i < length t && not (stop i) then forth (i + 1) else i
  in
  (back at, forth at)
(*e: function [[Texts.span]] *)

(*s: function [[Texts.line]] *)
(* The line around at, without its '\n'. *)
let line (t : t) (at : int) : int * int = span t at (fun i -> t.s.[i] = '\n')
(*e: function [[Texts.line]] *)
(*e: micro/ui/Texts.ml *)
