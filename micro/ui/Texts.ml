(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The document model: a text is its characters, edited in place, and
 * every text of u-IX is one: a file's, a viewer's menu, the log of the
 * commands, the tool of commands to click. Each character has a look,
 * as Oberon's Texts give each piece a font and a colour; u-IX has one
 * font, so a look is a kind, and Frames chooses how it shows
 * (plan_micro_ix.md, "Stage 7: the document model").
 *)

type look = Plain | Heading | Strong | Emphasis | Code

(* An element (Oberon's, after Szyperski's Write): a character, '\001',
 * that stands for an object drawn in its box of the line, and clicked
 * there: a calculator in a page. The text keeps with it the phrase
 * that made it, which a document stores, to make it again when read
 * (Doc): closures cannot be written. *)
type element = {
  size : int * int;  (* its box's width and height *)
  paint : Graphics.bitmap -> Font.t -> Graphics.rect -> unit;
  press : Graphics.rect -> int -> int -> unit;  (* the left button at x y *)
  on_key : char -> unit;  (* a key, after a click on it *)
  on_tick : unit -> bool;  (* a tenth of a second passed: draw again? *)
}

(* The characters in one string, made anew at each edit: a text of u-IX
 * is a page or two, and a string is the simplest model. The looks are
 * a second string, a byte a character; the elements a list, in the
 * order of their characters. *)
type t = {
  mutable s : string;
  mutable looks : string;
  mutable elements : (string * element) list;  (* with their phrase *)
}

let code (l : look) : char =
  match l with
  | Plain -> 'p'
  | Heading -> 'h'
  | Strong -> 's'
  | Emphasis -> 'e'
  | Code -> 'c'

(* A text of plain characters. *)
let create (s : string) : t =
  { s; looks = String.make (String.length s) 'p'; elements = [] }

(* replace t u: t's characters, looks and elements made u's, so that a
 * frame showing t shows u (a page that came, Web.www) *)
let replace (t : t) (u : t) : unit =
  t.s <- u.s;
  t.looks <- u.looks;
  t.elements <- u.elements

(* The characters, without the elements'. *)
let contents (t : t) : string =
  String.concat "" (String.split_on_char '\001' t.s)
let length (t : t) : int = String.length t.s
let get (t : t) (i : int) : char = t.s.[i]

(* sub t from to: the characters from from to to, to excluded. *)
let sub (t : t) (a : int) (b : int) : string = String.sub t.s a (b - a)

let sub_looks (t : t) (a : int) (b : int) : string = String.sub t.looks a (b - a)

let look (t : t) (i : int) : look =
  match t.looks.[i] with
  | 'h' -> Heading
  | 's' -> Strong
  | 'e' -> Emphasis
  | 'c' -> Code
  | _ -> Plain

let cut (s : string) (a : int) (b : int) : string * string =
  (String.sub s 0 a, String.sub s b (String.length s - b))

(* set_looks t runs: each run (from, to, l), the characters from from to
 * to, to excluded, given the look l. All in one copy of the looks: a
 * page's thousands of runs (Doc.read) were each a copy of the whole,
 * and wp OCaml's 81 KB page ran 547 M instructions, 305 M with one,
 * most of the difference the collector's. *)
let set_looks (t : t) (runs : (int * int * look) list) : unit =
  let b = Bytes.of_string t.looks in
  List.iter (fun ((a, z, l) : int * int * look) -> Bytes.fill b a (z - a) (code l)) runs;
  t.looks <- Bytes.to_string b

(* insert t at s: s inserted before the character at, with the look of
 * the character before it, as typing goes on in the same look. *)
let insert (t : t) (at : int) (s : string) : unit =
  let l = if at > 0 then t.looks.[at - 1] else 'p' in
  let before, after = cut t.s at at in
  t.s <- before ^ s ^ after;
  let before, after = cut t.looks at at in
  t.looks <- before ^ String.make (String.length s) l ^ after

(* The elements before the character at. *)
let before (t : t) (at : int) : int =
  let n = ref 0 in
  for i = 0 to at - 1 do
    if t.s.[i] = '\001' then n := !n + 1
  done;
  !n

(* delete t from to: the characters from from to to removed, the
 * elements among them too. *)
let delete (t : t) (a : int) (b : int) : unit =
  let ka = before t a in
  let kb = before t b in
  t.elements <- List.filteri (fun k _ -> k < ka || k >= kb) t.elements;
  let before, after = cut t.s a b in
  t.s <- before ^ after;
  let before, after = cut t.looks a b in
  t.looks <- before ^ after

(* insert_element t at phrase e: e's character inserted before at, e
 * made by phrase ("Calc.element ()"). *)
let insert_element (t : t) (at : int) (phrase : string) (e : element) : unit =
  let k = before t at in
  t.elements <-
    List.filteri (fun j _ -> j < k) t.elements
    @ ((phrase, e) :: List.filteri (fun j _ -> j >= k) t.elements);
  insert t at "\001"

(* The element the character at stands for, if it is one. *)
let element (t : t) (at : int) : element option =
  if at < length t && t.s.[at] = '\001' then
    Some (snd (List.nth t.elements (before t at)))
  else None

(* The phrase that made the element at; Not_found if none is there. *)
let phrase (t : t) (at : int) : string =
  if at < length t && t.s.[at] = '\001' then
    fst (List.nth t.elements (before t at))
  else raise Not_found

let elements (t : t) : element list = List.map snd t.elements

(* The line around at: from the character after the '\n' before it to
 * the '\n' after it, excluded. *)
let line (t : t) (at : int) : int * int =
  let rec back (i : int) : int =
    if i > 0 && t.s.[i - 1] <> '\n' then back (i - 1) else i
  in
  let rec forth (i : int) : int =
    if i < length t && t.s.[i] <> '\n' then forth (i + 1) else i
  in
  (back at, forth at)
