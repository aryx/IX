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

(*****************************************************************************)
(* The types *)
(*****************************************************************************)

type look = Plain | Heading | Strong | Emphasis | Code

(* An element (Oberon's, after Szyperski's Write): a character, '\001',
 * that stands for an object drawn in its box of the line, and clicked
 * there: a calculator in a page. The text keeps with it the phrase
 * that made it, which a document stores, to make it again when read
 * (Doc): closures cannot be written. An element is told of what
 * happens to it by one function, update, as an Elm program is: what
 * it does with each event is then one match. *)
type event =
  | Press of Graphics.rect * int * int  (* the left button at x y, in r *)
  | Drag of Graphics.rect * int * int  (* moved there, the button held *)
  | Key of char  (* typed, after a click on it *)
  | Release of char  (* let go; not under t-IX (Input.event#) *)
  | Tick  (* a twentieth of a second passed (System) *)

type element = {
  size : int * int;  (* its box's width and height *)
  paint : Graphics.bitmap -> Font.t -> Graphics.rect -> unit;
  update : event -> bool;  (* draw it again? *)
}

let element_char : char = '\001'

(* The characters in one string, made anew at each edit: a text of u-IX
 * is a page or two, and a string is the simplest model. The looks are
 * a second string, a byte a character; the elements a list, in the
 * order of their characters. *)
type t = {
  mutable s : string;
  mutable looks : string;
  mutable elements : (string * element) list;  (* with their phrase *)
}

(*****************************************************************************)
(* The characters and their looks *)
(*****************************************************************************)

(* A look's byte in t.looks. *)
let look_byte (l : look) : char =
  match l with
  | Plain -> 'p'
  | Heading -> 'h'
  | Strong -> 's'
  | Emphasis -> 'e'
  | Code -> 'c'

let look (t : t) (i : int) : look =
  match t.looks.[i] with
  | 'h' -> Heading
  | 's' -> Strong
  | 'e' -> Emphasis
  | 'c' -> Code
  | _ -> Plain

(* A text of plain characters. *)
let create (s : string) : t =
  { s; looks = String.make (String.length s) (look_byte Plain);
    elements = [] }

(* [replace t u]: t's characters, looks and elements made u's, so that
 * a frame showing t shows u (a page that came, Web.www). *)
let replace (t : t) (u : t) : unit =
  t.s <- u.s;
  t.looks <- u.looks;
  t.elements <- u.elements

(* The characters, without the elements'. *)
let contents (t : t) : string =
  String.concat "" (String.split_on_char element_char t.s)
let length (t : t) : int = String.length t.s
let get (t : t) (i : int) : char = t.s.[i]

(* [sub t a b]: the characters from a to b, b excluded; sub_looks their
 * looks. *)
let sub (t : t) (a : int) (b : int) : string = String.sub t.s a (b - a)
let sub_looks (t : t) (a : int) (b : int) : string =
  String.sub t.looks a (b - a)

(* [splice t a b s l]: the characters from a to b, b excluded, replaced
 * by s, their looks by l. *)
let splice (t : t) (a : int) (b : int) (s : string) (l : string) : unit =
  let n = length t in
  t.s <- String.sub t.s 0 a ^ s ^ String.sub t.s b (n - b);
  t.looks <- String.sub t.looks 0 a ^ l ^ String.sub t.looks b (n - b)

(* [set_looks t runs]: each run (a, z, l), the characters from a to z,
 * z excluded, given the look l. All in one copy of the looks: a page's
 * thousands of runs (Doc.read) were each a copy of the whole, and wp
 * OCaml's 81 KB page ran 547 M instructions, 305 M with one, most of
 * the difference the collector's. *)
let set_looks (t : t) (runs : (int * int * look) list) : unit =
  let b = Bytes.of_string t.looks in
  runs |> List.iter (fun ((a, z, l) : int * int * look) ->
    Bytes.fill b a (z - a) (look_byte l)
  );
  t.looks <- Bytes.to_string b

(* [insert t at s]: s inserted before the character at, with the look
 * of the character before it, as typing goes on in the same look. *)
let insert (t : t) (at : int) (s : string) : unit =
  let l = if at > 0 then t.looks.[at - 1] else look_byte Plain in
  splice t at at s (String.make (String.length s) l)

(*****************************************************************************)
(* The elements *)
(*****************************************************************************)

(* An element, and the exception it raised, "" while none. *)
type guard = { inner : element; mutable raised : string }

let fail (g : guard) (x : exn) : unit = g.raised <- "exception " ^ exn_name x

(* [guarded_paint g b font r]: g's element drawn in r; once it raised,
 * its exception said there instead. *)
let guarded_paint (g : guard) (b : Graphics.bitmap) (font : Font.t)
    (r : Graphics.rect) : unit =
  if g.raised = "" then (try g.inner.paint b font r with x -> fail g x);
  if g.raised <> "" then begin
    Graphics.draw b r (Color Graphics.white) (Box r);
    Graphics.draw b r (Color Graphics.red)
      (Text (font, r.left + 4, r.top + 4, g.raised))
  end

let guarded_update (g : guard) (ev : event) : bool =
  g.raised = "" && (try g.inner.update ev with x -> fail g x; true)

(* [guard e]: e, given no event and not drawn any more once it raised,
 * its exception said in its box: so that a wrong click in one viewer
 * does not end the loop of all (System's). *)
let guard (e : element) : element =
  let g = { inner = e; raised = "" } in
  { size = e.size; paint = guarded_paint g; update = guarded_update g }

(* The elements before the character at. *)
let before (t : t) (at : int) : int =
  let n = ref 0 in
  for i = 0 to at - 1 do
    if t.s.[i] = element_char then n := !n + 1
  done;
  !n

(* [delete t a b]: the characters from a to b removed, the elements
 * among them too. *)
let delete (t : t) (a : int) (b : int) : unit =
  let ka = before t a in
  let kb = before t b in
  t.elements <- List.filteri (fun k _ -> k < ka || k >= kb) t.elements;
  splice t a b "" ""

(* [insert_element t at phrase e]: e's character inserted before at, e
 * made by phrase ("Calc.element ()"). *)
let insert_element (t : t) (at : int) (phrase : string) (e : element) : unit =
  let e = guard e in
  let k = before t at in
  t.elements <-
    List.filteri (fun j _ -> j < k) t.elements
    @ ((phrase, e) :: List.filteri (fun j _ -> j >= k) t.elements);
  insert t at (String.make 1 element_char)

(* The element the character at stands for, if it is one. *)
let element (t : t) (at : int) : element option =
  if at < length t && t.s.[at] = element_char then
    Some (snd (List.nth t.elements (before t at)))
  else None

(* The phrase that made the element at. *)
let phrase (t : t) (at : int) : string = fst (List.nth t.elements (before t at))

let elements (t : t) : element list = List.map snd t.elements

(*****************************************************************************)
(* The lines *)
(*****************************************************************************)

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

(* The line around at, without its '\n'. *)
let line (t : t) (at : int) : int * int = span t at (fun i -> t.s.[i] = '\n')
