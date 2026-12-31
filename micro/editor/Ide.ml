(*s: micro/editor/Ide.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The editor as an IDE, for a module of u-ML in a pane: its names
 * colored by what they are (a parameter, a local, a field, a type, a
 * definition), the type of a name, where a name is defined and used,
 * and the first error, its line underlined and said in the toolbar. The
 * compiler's own parser and type checker tell it (Toplevel.notes):
 * they are in the address space of the editor, with the types of every
 * module loaded, which is what a language server builds for itself.
 * They run when a text has stayed the same for a while, not at each
 * key: meanwhile the view has Syntax's colors, from the characters.
 *
 * dropped:
 * Against a language server: the type of a local (the type checker
 * keeps only the globals'), the errors after the first, the uses in
 * other modules, renaming, completion.
 *
 * todo:
 * - Diff: a module against a snapshot (Vcs.get), its changed lines in
 *   the Log as places; blame: each line colored by the snapshot that
 *   last changed it, laid over as the heat is.
 * - Tests in the background: when a module is loaded again, its tests
 *   run in a thread, under Trap.limited, a failure said as a place.
 * - The type of a local: the type checker would keep the type of each
 *   name it binds, by the place of its note.
 * - Completion: in the shell, from Command.names; then in the editor.
 *)

(*****************************************************************************)
(* The texts watched *)
(*****************************************************************************)

(*s: type [[Ide.watched]] *)
(* A module's view, and what its text was when last looked at: for how
 * many ticks it stayed so, then its names (Command.notes) and error. *)
type watched = {
  view : TextView.t;
  file : string;
  mutable seen : string;
  mutable quiet : int;
  mutable notes : (int * int * char * int) list;
  mutable error : string;
  mutable heat : int;  (* the profile it shows (Profile.generation()) *)
}
(*e: type [[Ide.watched]] *)

(*s: variables [[Ide]] *)
let watched_ : watched list ref = ref []

(* The ticks that a text stays the same before its analysis: 0.3 s. *)
let quiet : int = 6
(*e: variables [[Ide]] *)

(*s: function [[Ide.watch]] *)
(* [watch v file]: the view v of the module file analysed from now on. *)
let watch (v : TextView.t) (file : string) : unit =
  watched_ :=
    { view = v; file; seen = ""; quiet = 0; notes = []; error = "";
      heat = 0 }
    :: !watched_
(*e: function [[Ide.watch]] *)

(*s: function [[Ide.due]] *)
(* Whether a text waits for its analysis, so that the desktop gives
 * the time (Desktop.loop): changed since, or not quiet for long enough
 * yet. *)
let due () : bool =
  List.exists (fun w -> w.quiet < quiet || w.view.text.s != w.seen)
    !watched_
(*e: function [[Ide.due]] *)

(*****************************************************************************)
(* The analysis *)
(*****************************************************************************)

(*s: function [[Ide.style]] *)
(* The style of a name's role (Parser.role#), when it has its own. *)
let style (r : char) : Texts.style option =
  match r with
  | 'p' -> Some Texts.Param
  | 'l' -> Some Texts.Local
  | 't' -> Some Texts.Type
  | 'f' -> Some Texts.Field
  | 'd' -> Some Texts.Defined
  | _ -> None
(*e: function [[Ide.style]] *)

(*s: function [[Ide.dot]] *)
(* Where the last part of the name at a, n long, starts in s: after
 * the module's, Texts in Texts.t. *)
let rec dot (s : string) (a : int) (n : int) (i : int) : int =
  if i <= a then a
  else if s.[i - 1] = '.' then i
  else dot s a n (i - 1)
(*e: function [[Ide.dot]] *)

(*s: function [[Ide.module_of]] *)
(* The module of a file: Panes for micro/ui/Panes.ml. *)
let module_of (file : string) : string =
  let base = List.nth (List.rev (String.split_on_char '/' file)) 0 in
  String.sub base 0 (String.length base - 3)
(*e: function [[Ide.module_of]] *)

(*s: function [[Ide.heat]] *)
(* The style of a function of the module m by its share of the last
 * profile's samples (Profile.shares): Hot from 10%, Warm from 2%. *)
let heat (shares : (string * int) list) (m : string) (x : string)
    : Texts.style option =
  match List.assoc_opt (m ^ "." ^ x) shares with
  | Some n when n >= 10 -> Some Texts.Hot
  | Some n when n >= 2 -> Some Texts.Warm
  | _ -> None
(*e: function [[Ide.heat]] *)

(*s: function [[Ide.line_start]] *)
(* Where the line n (from 1) of s starts; its end when it is shorter. *)
let rec line_start (s : string) (n : int) (i : int) : int =
  if n <= 1 then i
  else
    match (try Some (String.index_from s i '\n') with Not_found -> None) with
    | Some j -> line_start s (n - 1) (j + 1)
    | None -> String.length s
(*e: function [[Ide.line_start]] *)

(*s: function [[Ide.line_of]] *)
(* The line (from 1) of s where the offset i is. *)
let line_of (s : string) (i : int) : int =
  List.length (String.split_on_char '\n' (String.sub s 0 i))
(*e: function [[Ide.line_of]] *)

(*s: function [[Ide.places]] *)
(* [places file text keep]: the lines of text that keep takes, by their
 * number and their text, each a place followed by its text, as grep -n
 * says it: micro/ui/Panes.ml:42  let ... The middle button opens it. *)
let places (file : string) (text : string) (keep : int -> string -> bool)
    : string list =
  String.split_on_char '\n' text
  |> List.mapi (fun (k : int) (l : string) -> (k + 1, l))
  |> List.filter (fun ((k, l) : int * string) -> keep k l)
  |> List.map (fun ((k, l) : int * string) ->
         file ^ ":" ^ string_of_int k ^ "  " ^ String.trim l)
(*e: function [[Ide.places]] *)

(*s: function [[Ide.flag]] *)
(* [flag w out]: the line of w's error in the Error style, in out, and
 * the error at the end of its pane's toolbar after a bar, the one
 * before taken away; nothing when there is none. An error starts with
 * its line, 12: unbound value x, and none with a capital, as a command
 * does. *)
let flag (w : watched) (out : bytes) : unit =
  (match String.split_on_char ':' w.error with
   | n :: _ :: _ -> (
       try
         let a = line_start w.seen (int_of_string n) 0 in
         let z = line_start w.seen 2 a in
         Bytes.fill out a (z - a) (Texts.style_byte Texts.Error)
       with Failure _ -> ())
   | _ -> ());
  match Panes.of_view w.view with
  | None -> ()
  | Some p ->
      let bar = p.toolbar.text in
      let s = Texts.contents bar in
      (* the last bar followed by no command's module, A to Z *)
      let rec find (i : int) : int =
        if i < 0 then String.length s
        else if String.sub s i 3 = " | "
                && not (s.[i + 3] >= 'A' && s.[i + 3] <= 'Z') then i
        else find (i - 1)
      in
      Texts.delete bar (find (String.length s - 4)) (String.length s);
      if w.error <> "" then
        Texts.insert bar (Texts.length bar) (" | " ^ w.error)
(*e: function [[Ide.flag]] *)

(*s: function [[Ide.analyse]] *)
(* [analyse w]: its text's names and error, and the view's styles,
 * Syntax's with the names' laid over and the error's line (flag), but
 * on a module's part, kept while the text is the same
 * (TextView.styles); a function's name is Hot or Warm when the last
 * profile found much time there. *)
let analyse (w : watched) : unit =
  w.seen <- w.view.text.s;
  w.quiet <- quiet;
  let notes, error = Command.notes w.file w.seen in
  w.notes <- notes;
  w.error <- error;
  w.heat <- Profile.generation ();
  let shares = if w.heat = 0 then [] else Profile.shares () in
  let m = module_of w.file in
  let out = Bytes.of_string (TextView.styles w.view) in
  notes |> List.iter (fun ((a, n, r, at) : int * int * char * int) ->
    let hot =
      if r = 'd' && at = a then heat shares m (String.sub w.seen a n)
      else None in
    match (match hot with Some h -> Some h | None -> style r) with
    | Some l ->
        let b = dot w.seen a n (a + n) in
        Bytes.fill out b (a + n - b) (Texts.style_byte l)
    | None -> ()
  );
  flag w out;
  w.view.colored <- (w.seen, Bytes.to_string out)
(*e: function [[Ide.analyse]] *)

(*s: function [[Ide.tick]] *)
(* [tick ()]: each text that stayed the same for long enough analysed,
 * or again after a profile; the views whose colors changed. *)
let tick () : TextView.t list =
  watched_ := List.filter (fun w -> Panes.of_view w.view <> None) !watched_;
  !watched_
  |> List.filter (fun (w : watched) ->
         if w.view.text.s != w.seen || w.heat <> Profile.generation ()
         then begin
           w.seen <- w.view.text.s;
           w.heat <- Profile.generation ();
           w.quiet <- 0;
           false
         end
         else if w.quiet >= quiet then false
         else begin
           w.quiet <- w.quiet + 1;
           w.quiet = quiet && (analyse w; true)
         end)
  |> List.map (fun (w : watched) -> w.view)
(*e: function [[Ide.tick]] *)

(*****************************************************************************)
(* A name's type and definition *)
(*****************************************************************************)

(*s: function [[Ide.name_at]] *)
(* The view's analysis, made now if its text changed since, and the
 * name at i in it: start, length, role, and where it is bound. *)
let name_at (v : TextView.t) (i : int)
    : (watched * (int * int * char * int)) option =
  match List.filter (fun w -> w.view == v) !watched_ with
  | [] -> None
  | w :: _ -> (
      if w.seen != v.text.s || w.quiet < quiet then analyse w;
      match
        List.filter (fun ((a, n, _, _) : int * int * char * int) ->
            i >= a && i < a + n) w.notes
      with
      | x :: _ -> Some (w, x)
      | [] -> None)
(*e: function [[Ide.name_at]] *)

(*s: function [[Ide.defines]] *)
(* Whether the note of text defines x, as a name of the role r bound to
 * itself. *)
let defines (text : string) (r : char) (x : string)
    ((b, k, q, at) : int * int * char * int) : bool =
  q = r && at = b && String.sub text b k = x
(*e: function [[Ide.defines]] *)

(*s: function [[Ide.split]] *)
(* [split w name]: the module and the value of a global name: List.map;
 * a name of w's own module when the module defines it, else Stdlib's,
 * which every module sees (ref, print_string). *)
let split (w : watched) (name : string) : string * string =
  match String.split_on_char '.' name with
  | [ x ] ->
      ((if List.exists (defines w.seen 'd' x) w.notes then module_of w.file
        else "Stdlib"), x)
  | parts ->
      let x = List.nth (List.rev parts) 0 in
      (String.sub name 0 (String.length name - String.length x - 1), x)
(*e: function [[Ide.split]] *)

(*s: function [[Ide.share]] *)
(* The share of the function f in the last profile, if it has one. *)
let share (f : string) : string =
  match
    if Profile.generation () = 0 then None
    else List.assoc_opt f (Profile.shares ())
  with
  | Some n -> ", " ^ string_of_int n ^ "% of the profile's samples"
  | None -> ""
(*e: function [[Ide.share]] *)

(*s: function [[Ide.type_of]] *)
(* [type_of v i]: the name at i, and its type as the toplevel prints it
 * when it is a global value; for a parameter or a local, where it is
 * bound; a type is said to be one. *)
let type_of (v : TextView.t) (i : int) : string =
  match name_at v i with
  | None -> "no name there"
  | Some (w, (a, n, r, at)) -> (
      let name = String.sub w.seen a n in
      match r with
      | 'p' | 'l' ->
          name ^ ": " ^ (if r = 'p' then "a parameter" else "a local")
          ^ ", bound line " ^ string_of_int (line_of w.seen at)
      | 't' -> name ^ ": a type"
      | _ -> (
          let m, x = split w name in
          match List.assoc_opt x (Command.names (m ^ ".")) with
          | Some t -> m ^ "." ^ x ^ " : " ^ t ^ share (m ^ "." ^ x)
          | None -> name ^ ": no type known"))
(*e: function [[Ide.type_of]] *)

(*s: function [[Ide.global]] *)
(* [global v i]: the name at i with its module, Panes.current, when it
 * is a global's, a value that the toplevel can show. *)
let global (v : TextView.t) (i : int) : string option =
  match name_at v i with
  | Some (w, (a, n, r, _)) when r = 'g' || r = 'd' ->
      let m, x = split w (String.sub w.seen a n) in
      Some (m ^ "." ^ x)
  | _ -> None
(*e: function [[Ide.global]] *)

(*s: function [[Ide.place]] *)
(* [place s]: the file and the line of a place, micro/ui/Panes.ml:42,
 * as the compiler's errors say it; None for any other word. *)
let place (s : string) : (string * int) option =
  match String.split_on_char ':' s with
  | file :: line :: _ when String.contains file '.' && line <> "" -> (
      try Some (file, int_of_string line) with Failure _ -> None)
  | _ -> None
(*e: function [[Ide.place]] *)

(*s: function [[Ide.file_of]] *)
(* The file of the module m on the disk, "" if none. *)
let file_of (r : Cap.read) (m : string) : string =
  match
    List.filter (fun f -> f = m ^ ".ml" || String.ends_with ("/" ^ m ^ ".ml") f)
      (Files.list r)
  with
  | f :: _ -> f
  | [] -> ""
(*e: function [[Ide.file_of]] *)

(*s: function [[Ide.definition]] *)
(* [definition r v i]: where the name at i is defined, its file and the
 * place there, "" for v's own text; None when it is not known. A global
 * is looked for among the definitions of its module's file, a value's,
 * a type's or a field's as the name is: a name bound to itself. *)
let definition (r : Cap.read) (v : TextView.t) (i : int)
    : (string * int) option =
  match name_at v i with
  | None -> None
  | Some (_, (_, _, _, at)) when at >= 0 -> Some ("", at)
  | Some (w, (a, n, kind, _)) ->
      let m, x = split w (String.sub w.seen a n) in
      let own = module_of w.file = m in
      let file = if own then w.file else file_of r m in
      if file = "" then None
      else
        let text = if own then w.seen else Files.read r file in
        let notes = if own then w.notes else fst (Command.notes file text) in
        let role = if kind = 't' || kind = 'f' then kind else 'd' in
        match List.filter (defines text role x) notes with
        | (b, _, _, _) :: _ -> Some ((if own then "" else file), b)
        | [] -> None
(*e: function [[Ide.definition]] *)

(*s: function [[Ide.uses]] *)
(* [uses v i]: the lines of v's module where the name at i is used, as
 * places: the names bound to the same place, or a global by its module
 * and name (its uses are bound to no place). *)
let uses (v : TextView.t) (i : int) : string list =
  match name_at v i with
  | None -> []
  | Some (w, (a, n, r, at)) ->
      let global (b : int) (k : int) : string * string =
        split w (String.sub w.seen b k) in
      let same ((b, k, q, bt) : int * int * char * int) : bool =
        if at >= 0 && r <> 'd' then bt = at
        else (bt < 0 || q = 'd') && global b k = global a n in
      let lines =
        List.map (fun ((b, _, _, _) : int * int * char * int) ->
            line_of w.seen b) (List.filter same w.notes) in
      places w.file w.seen (fun (k : int) _ -> List.mem k lines)
(*e: function [[Ide.uses]] *)
(*e: micro/editor/Ide.ml *)
