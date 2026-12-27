(*s: tiny/TinyShell.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * testing:
 * tests/TinyShell_test.sh runs scripts written in rc's subset
 * both through this shell and through 9base's rc, which must
 * print the same thing.
 *)
module TSys = TinyLibSystem
open Common

(*s: constant [[TinyShell.help]] *)
(* What -h prints: the usage, what tiny-shell does, and its language by
 * example *)
let help = "usage: tiny-shell [-ei] [-v | -debug] [-c cmd | file] [arg ...]

tiny-shell runs a subset of rc's language (mini-rc is rc, faithfully). It
runs the file, the -c command, or the commands typed at a terminal, with a
prompt (-i: always with a prompt).
-e: a command that fails outside a condition ends the shell.
-v: prints each command as it runs, the files it opens, and each status
    that is a failure.

The language, by example, one line after the other at its prompt:
  x=(a b c); echo $x $#x              a b c 3 (a variable is a list)
  echo $x^.c                          a.c b.c c.c
  for(i in a b) echo $i               a, then b
  ~ b $x && echo b is in x            ~ matches; && || ! test statuses
  if(~ $#x 3) echo three
  fn greet { echo hello $1 }; greet you
  x=`{echo one two}; echo $#x         2: the words of a command's output
  { echo a; echo b } > f; cat f | wc -l
  ls /nonexistent 2> /dev/null || echo failed: $status
"
(*e: constant [[TinyShell.help]] *)

(*****************************************************************************)
(* Types *)
(*****************************************************************************)

(*s: functions [[TinyShell]] printers *)
(* (for tiny-ml, which leaves the attributes out; through mlpp, under
 * OCaml or mini-ml, the one derived after the types replaces it;
 * -debug prints each command's tree with it) *)
let show_cmd _ = "NO DERIVING"
[@@warning "-32"]

(* a file descriptor, TSys.fd, an int: written int here so that its
 * printer is derived, which the tree's printer calls *)
type fd = int [@@deriving show]
(*e: functions [[TinyShell]] printers *)

(*s: type [[TinyShell.piece]] *)
type piece =
  | Lit of string * bool     (* text, quoted *)
  | Var of string            (* $x, $1, $* *)
  | Count of string          (* $#x *)
  | Back of cmd              (* `{cmd} *)

and word = piece list        (* the pieces, joined *)
(*e: type [[TinyShell.piece]] *)

(*s: type [[TinyShell.cmd]] *)
and cmd =
  | Empty
  | Simple of word list * redir list
  | Match of word list                          (* ~ subject pattern... *)
  | Seq of cmd * cmd
  | Async of cmd
  | And of cmd * cmd | Or of cmd * cmd | Not of cmd
  | Pipe of cmd * cmd
  | Brace of cmd * redir list
  | Subshell of cmd
  | If of cmd * cmd
  | While of cmd * cmd
  | For of string * word list * cmd             (* for(x in words) *)
  | Fn of string * cmd
  | Assign of string * word list * cmd option   (* x=v, or x=v cmd *)
(*e: type [[TinyShell.cmd]] *)

(*s: types [[TinyShell]] redirections *)
(* a redirection: the fd is opened on the file the word names *)
and redir = fd * mode * word

(* < > >> *)
and mode = Read | Write | Append
[@@deriving show { with_path = false }]
(*e: types [[TinyShell]] redirections *)

type value = [%mli]

(*s: exception [[TinyShell.Exits]] *)
(* (not Exit: that is the standard library's, and tiny-ml has one space of
 * names) *)
exception Exits of string
(*e: exception [[TinyShell.Exits]] *)

(*s: exception [[TinyShell.Interrupted]] *)
(* ^C at the prompt: what runs is given up, back to the prompt *)
exception Interrupted
(*e: exception [[TinyShell.Interrupted]] *)

(* (the functions that need more say so after it: < caps; Cap.stdin; .. >) *)
type caps = [%mli]

(*****************************************************************************)
(* Lexing *)
(*****************************************************************************)

(*s: type [[TinyShell.token]] *)
type token =
  | WORD of word | BACKQ | SEMI | AMP | PIPE | ANDAND | OROR
  | CARET                       (* ^ between a word and a `{...} *)
  | LPAREN | RPAREN | LBRACE | RBRACE | REDIR of redir
  | NL | EOF
(*e: type [[TinyShell.token]] *)

(*s: type [[TinyShell.lexer]] *)
type lexer = { text : string; mutable pos : int }
(*e: type [[TinyShell.lexer]] *)

(*s: functions [[TinyShell]] characters *)
let peekc (lx : lexer) : char option =
  if lx.pos < String.length lx.text then Some lx.text.[lx.pos] else None
let skipc lx = lx.pos <- lx.pos + 1
let wordchr c = not (String.contains " \t\n#;&|`'{}()<>^$" c)
let idchr c =
  c = '_' || ('a' <= c && c <= 'z') || ('A' <= c && c <= 'Z')
  || ('0' <= c && c <= '9')
let while_ lx p =
  while (match peekc lx with Some c -> p c | None -> false) do skipc lx done
(* whether the character after the current one is c *)
let then_ lx c =
  lx.pos + 1 < String.length lx.text && lx.text.[lx.pos + 1] = c
(*e: functions [[TinyShell]] characters *)

(*s: function [[TinyShell.token]] *)
(* lexer entry point *)
let rec token (lx : lexer) : token =
  let op tok = skipc lx; tok in
  let two c tok1 tok2 = skipc lx; if peekc lx = Some c then op tok2 else tok1 in
  match peekc lx with
  | None -> EOF
  | Some (' ' | '\t') -> skipc lx; token lx
  | Some '#' -> while_ lx (( <> ) '\n'); token lx
  | Some '\\' when then_ lx '\n' ->
      lx.pos <- lx.pos + 2; token lx   (* a line continued *)
  | Some '\n' -> op NL
  | Some ';' -> op SEMI | Some '`' -> op BACKQ
  | Some '^' -> op CARET
  | Some '(' -> op LPAREN | Some ')' -> op RPAREN
  | Some '{' -> op LBRACE | Some '}' -> op RBRACE
  | Some '&' -> two '&' AMP ANDAND
  | Some '|' -> two '|' PIPE OROR
  | Some '<' -> skipc lx; redir lx 0 Read
  (* 2>file, as in sh: a token that starts with 2> (not rc's >[2]file) *)
  | Some '2' when then_ lx '>' -> lx.pos <- lx.pos + 2; redir lx 2 Write
  | Some '>' ->
      skipc lx;
      if peekc lx = Some '>' then (skipc lx; redir lx 1 Append)
      else redir lx 1 Write
  | Some _ -> WORD (word lx)
(*e: function [[TinyShell.token]] *)

(*s: function [[TinyShell.redir]] *)
(* <file >file >>file 2>file: the file is the word after the operator.
 * old: rc's >[n]file and >[n=m], for any fd n; tiny-kernel's sessions
 * and Buildfiles only ever sent the errors to a file. *)
and redir lx fd mode : token =
  match token lx with
  | WORD w -> REDIR (fd, mode, w)
  | _ -> error "redirection without a file"
(*e: function [[TinyShell.redir]] *)

(*s: function [[TinyShell.word]] (lexer) *)
and word lx : word =
  let from start = String.sub lx.text start (lx.pos - start) in
  match peekc lx with
  (*s: [[TinyShell.word()]] quoted text *)
  | Some '\'' ->
      skipc lx;
      let b = Buffer.create 16 in
      let rec quoted () =
        match peekc lx with
        | None -> error "eof in quotes"
        | Some '\'' ->
            skipc lx;
            if peekc lx = Some '\'' then
              (skipc lx; Buffer.add_char b '\''; quoted ())
        | Some c -> skipc lx; Buffer.add_char b c; quoted ()
      in
      quoted ();
      let lit = Lit (Buffer.contents b, true) in
      lit :: more lx
  (*e: [[TinyShell.word()]] quoted text *)
  (*s: [[TinyShell.word()]] variable *)
  | Some '$' ->
      skipc lx;
      let count = peekc lx = Some '#' in
      if count then skipc lx;
      let start = lx.pos in
      if peekc lx = Some '*' then skipc lx else while_ lx idchr;
      let var = if count then Count (from start) else Var (from start) in
      var :: more lx
  (*e: [[TinyShell.word()]] variable *)
  (*s: [[TinyShell.word()]] caret *)
  (* (a ^ before a `{...} ends the word; the parser joins the two) *)
  | Some '^' when then_ lx '`' -> []
  | Some '^' -> skipc lx; more lx
  (*e: [[TinyShell.word()]] caret *)
  | _ ->
      let start = lx.pos in
      while_ lx wordchr;
      let lit = Lit (from start, false) in
      lit :: more lx
(*e: function [[TinyShell.word]] (lexer) *)

(*s: function [[TinyShell.more]] *)
(* the pieces that follow, with nothing between them *)
and more lx =
  match peekc lx with
  | Some c when wordchr c || String.contains "'$^" c -> word lx
  | _ -> []
(*e: function [[TinyShell.more]] *)

(*****************************************************************************)
(* Parsing *)
(*****************************************************************************)

(*s: type [[TinyShell.parser]] *)
type parser = { lx : lexer; mutable ahead : token option }
(*e: type [[TinyShell.parser]] *)

(*s: functions [[TinyShell]] tokens *)
let peek (p : parser) : token =
  match p.ahead with
  | Some t -> t
  | None -> let t = token p.lx in p.ahead <- Some t; t
let next p = let t = peek p in p.ahead <- None; t
let skip p = ignore (next p)
let expect p t = if next p <> t then error "syntax error"
let rec skipnl p = if peek p = NL then (skip p; skipnl p)
(*e: functions [[TinyShell]] tokens *)

(*s: type [[TinyShell.keyword]] *)
type keyword = 
  | Kif | Kwhile | Kfor | Kin | Kfn
  | Ktilde | Kbang | Kat
(*e: type [[TinyShell.keyword]] *)

(*s: function [[TinyShell.keyword]] *)
let keyword p : keyword option =
  match peek p with
  | WORD [ Lit (k, false) ] ->
      List.assoc_opt k
        [ "if", Kif; "while", Kwhile; "for", Kfor; "in", Kin; "fn", Kfn;
          "!", Kbang; "@", Kat; "~", Ktilde ]
  | _ -> None
(*e: function [[TinyShell.keyword]] *)
(*s: function [[TinyShell.name]] *)
let name p what =
  match next p with
  | WORD [ Lit (x, _) ] -> x
  | _ -> error (what ^ ": a name")
(*e: function [[TinyShell.name]] *)

(*s: function [[TinyShell.assignment]] *)
(* If the word starts with x=, returns x and what follows the =. *)
let assignment (w : word) =
  match w with
  | Lit (s, false) :: rest -> (
      match String_.cut '=' s with
      | Some (x, v) when x <> "" && String.for_all idchr x ->
          let v = if v = "" then rest else Lit (v, false) :: rest in
          Some (x, v)
      | _ -> None)
  | _ -> None
(*e: function [[TinyShell.assignment]] *)

(*s: function [[TinyShell.body]] *)
(* The parser's entry point, with stop = (fun t -> t = NL || t = EOF).
 * Parses commands separated by ; & and newlines, until a token for
 * which stop is true. *)
let rec body p stop : cmd =
  let c = and_or p in
  if stop (peek p) then c
  else
    let c =
      match next p with
      | AMP -> Async c
      | SEMI | NL -> c
      | _ -> error "syntax error" in
    if stop (peek p) then c else Seq (c, body p stop)
(*e: function [[TinyShell.body]] *)

(*s: function [[TinyShell.and_or]] *)
and and_or p =
  let c = ref (pipe p) in
  while peek p = ANDAND || peek p = OROR do
    let t = next p in
    let right = operand p pipe in
    c := if t = ANDAND then And (!c, right) else Or (!c, right)
  done;
  !c
(*e: function [[TinyShell.and_or]] *)

(*s: function [[TinyShell.pipe]] *)
and pipe p =
  let c = ref (unit p) in
  while peek p = PIPE do
    skip p; c := Pipe (!c, operand p unit)
  done;
  !c
(*e: function [[TinyShell.pipe]] *)

(*s: function [[TinyShell.operand]] *)
(* what follows a | && or ||, on its line or the next ones. The text's
 * end there is an error, as in rc; at a terminal, the line is continued. *)
and operand p command =
  skipnl p; if peek p = EOF then error "syntax error"; command p
(*e: function [[TinyShell.operand]] *)

(*s: function [[TinyShell.cond]] *)
and cond p =
  expect p LPAREN; let c = body p (( = ) RPAREN) in expect p RPAREN; skipnl p; c
(*e: function [[TinyShell.cond]] *)

(*s: function [[TinyShell.block]] *)
and block p =
  expect p LBRACE; let c = body p (( = ) RBRACE) in expect p RBRACE; c
(*e: function [[TinyShell.block]] *)

(*s: function [[TinyShell.unit]] *)
(* as in rc's grammar, ! and @ take a pipe, if while and
 * for all the rest *)
and unit p : cmd =
  match keyword p, peek p with
  | Some Kbang, _ -> skip p; Not (pipe p)
  | Some Kat, _ -> skip p; Subshell (pipe p)
  | Some Kif, _ -> skip p; let c = cond p in If (c, and_or p)
  | Some Kwhile, _ -> skip p; let c = cond p in While (c, and_or p)
  (*s: [[TinyShell.unit()]] for *)
  | Some Kfor, _ ->
      skip p;
      expect p LPAREN;
      let x = name p "for" in
      if keyword p <> Some Kin then error "for: (x in words)";
      skip p;
      let list = words p in
      expect p RPAREN;
      skipnl p;
      For (x, list, and_or p)
  (*e: [[TinyShell.unit()]] for *)
  | Some Kfn, _ -> skip p; let f = name p "fn" in Fn (f, block p)
  | Some Ktilde, _ -> skip p; Match (words p)
  | _, LBRACE -> let c = block p in Brace (c, redirs p)
  (*s: [[TinyShell.unit()]] assignment *)
  | _, WORD w when assignment w <> None ->
      skip p;
      let x, v = Option.get (assignment w) in
      let value =
        match v, peek p with
        | [], LPAREN ->
            skip p; let ws = words p in expect p RPAREN; ws
        | [], BACKQ -> [ one_word p ]
        | [], _ -> []
        | v, _ -> [ rest p v ]
      in
      (match peek p with
       | WORD _ | BACKQ | REDIR _ | LBRACE -> Assign (x, value, Some (unit p))
       | _ -> Assign (x, value, None))
  (*e: [[TinyShell.unit()]] assignment *)
  | _, (WORD _ | BACKQ | REDIR _) -> let ws, rs = simple p in Simple (ws, rs)
  | _ -> Empty
(*e: function [[TinyShell.unit]] *)

(*s: function [[TinyShell.simple]] (parser) *)
(* a command's words and redirections, in any order *)
and simple p =
  let rec go ws rs =
    match peek p with
    | REDIR r -> skip p; go ws (r :: rs)
    | WORD _ | BACKQ -> go (one_word p :: ws) rs
    | _ -> List.rev ws, List.rev rs
  in
  go [] []
(*e: function [[TinyShell.simple]] (parser) *)

(*s: function [[TinyShell.redirs]] (parser) *)
and redirs p =
  match peek p with REDIR r -> skip p; r :: redirs p | _ -> []
(*e: function [[TinyShell.redirs]] (parser) *)

(*s: function [[TinyShell.one_word]] *)
(* a word; a `{cmd} is one too *)
and one_word p =
  match next p with
  | WORD w -> rest p w
  | BACKQ -> rest p [ Back (block p) ]
  | _ -> error "syntax error"
(*e: function [[TinyShell.one_word]] *)

(*s: function [[TinyShell.rest]] *)
(* Joins w to a `{cmd} after an explicit ^, as Plan 9's rc does
 * (lib/^`{basename $f}, `{cat f}^.o). The ^ marks the join, where a
 * reader could take a word and a command for two words. The lexer
 * joins the other pieces, with or without ^ ($x.o). *)
and rest p w =
  match peek p with
  | CARET -> skip p; w @ one_word p
  | _ -> w
(*e: function [[TinyShell.rest]] *)

(*s: function [[TinyShell.words]] (parser) *)
and words p =
  match peek p with
  | WORD _ | BACKQ -> let w = one_word p in w :: words p
  | _ -> []
(*e: function [[TinyShell.words]] (parser) *)

(*****************************************************************************)
(* Matching and globbing *)
(*****************************************************************************)

(*s: function [[TinyShell.escape]] *)
(* in a word being built, a character not to glob has a \000 before it *)
let escape s =
  if not (String.exists (fun c -> String.contains "*?[\000" c) s) then s
  else
    String.concat ""
      (List.map (fun c ->
         (if String.contains "*?[\000" c then "\000" else "") ^ String.make 1 c)
         (List.init (String.length s) (String.get s)))
(*e: function [[TinyShell.escape]] *)

(*s: function [[TinyShell.unescape]] *)
let unescape s =
  let b = Buffer.create (String.length s) and esc = ref false in
  String.iter (fun c ->
    if c = '\000' && not !esc then esc := true
    else (esc := false; Buffer.add_char b c)) s;
  Buffer.contents b
(*e: function [[TinyShell.unescape]] *)

(*s: function [[TinyShell.has_meta]] *)
let rec has_meta s i =
  i < String.length s
  && (if s.[i] = '\000' then has_meta s (i + 2)
      else String.contains "*?[" s.[i] || has_meta s (i + 1))
(*e: function [[TinyShell.has_meta]] *)

(*s: function [[TinyShell.matches]] *)
(* [matches pat s] matches s against an escaped pattern, with * ? [a-z]
 * and [~a-z] *)
let matches (pat : string) (s : string) : bool =
  let n = String.length pat and m = String.length s in
  let rec go i j =
    if i = n then j = m
    else match pat.[i] with
      | '*' -> go (i + 1) j || (j < m && go i (j + 1))
      | '?' -> j < m && go (i + 1) (j + 1)
      | '['
        when j < m && String.index_from_opt pat (min (i + 2) n) ']' <> None ->
          let close = String.index_from pat (i + 2) ']' in
          let neg = pat.[i + 1] = '~' in
          let rec member k =
            k < close
            && (if k + 2 < close && pat.[k + 1] = '-' then
                  (pat.[k] <= s.[j] && s.[j] <= pat.[k + 2]) || member (k + 3)
                else pat.[k] = s.[j] || member (k + 1))
          in
          member (if neg then i + 2 else i + 1) <> neg && go (close + 1) (j + 1)
      | '\000' when i + 1 < n ->
          j < m && pat.[i + 1] = s.[j] && go (i + 2) (j + 1)
      | c -> j < m && c = s.[j] && go (i + 1) (j + 1)
  in
  go 0 0
(*e: function [[TinyShell.matches]] *)

(*s: function [[TinyShell.path]] *)
(* A word as a file's path. The empty word raises Failure ('' is no
 * file), which the callers report as any file's error; Fpath.v's
 * Invalid_argument would end the shell. *)
let path (w : string) : Fpath.t =
  if w = "" then failwith "no file name" else Fpath.v w
(*e: function [[TinyShell.path]] *)

(*s: function [[TinyShell.glob]] *)
(* Returns the files a pattern names, sorted, matching one component at
 * a time, or the pattern itself when there are none. A component
 * without a wildcard after one, the g of */g, names a file only where
 * it exists. *)
let glob (caps : < Cap.open_in; Cap.readdir; .. >) (w : string) : string list =
  let rec expand dir = function
    | [] -> if TSys.exists caps (path dir) then [ dir ] else []
    | comp :: rest when not (has_meta comp 0) ->
        expand (dir ^ unescape comp ^ if rest = [] then "" else "/") rest
    | comp :: rest ->
        List.sort compare
          (TSys.readdir caps (path (if dir = "" then "." else dir)))
        |> List.filter (matches comp)
        |> List.concat_map (fun e ->
            if rest = [] then [ dir ^ e ]
            else if TSys.is_directory caps (path (dir ^ e)) then
              expand (dir ^ e ^ "/") rest
            else [])
  in
  if not (has_meta w 0) then [ unescape w ]
  else
    let comps = List.filter (( <> ) "") (String.split_on_char '/' w) in
    match expand (if w.[0] = '/' then "/" else "") comps with
    | [] -> [ unescape w ]
    | l -> l
(*e: function [[TinyShell.glob]] *)

(*****************************************************************************)
(* Values *)
(*****************************************************************************)

(*s: function [[TinyShell.join]] *)
(* joins two lists: a one-word list to each word of the other, or
 * pairwise *)
let join (a : value) (b : value) : value =
  match a, b with
  | [], _ | _, [] -> error "null list in concatenation"
  | [ x ], l -> List.map (fun y -> x ^ y) l
  | l, [ y ] -> List.map (fun x -> x ^ y) l
  | l1, l2 when List.length l1 = List.length l2 -> List.map2 ( ^ ) l1 l2
  | _ -> error "mismatched list lengths in concatenation"
(*e: function [[TinyShell.join]] *)

(*s: function [[TinyShell.to_env]] *)
(* A value in the environment, which holds strings, has its words
 * separated by \001, as rc does (a word may hold a space); of_env()
 * reads it back. *)
let to_env (v : value) : string = String.concat "\001" v
(*e: function [[TinyShell.to_env]] *)
(*s: function [[TinyShell.of_env]] *)
let of_env (s : string) : value = String.split_on_char '\001' s
(*e: function [[TinyShell.of_env]] *)

(*****************************************************************************)
(* Variables and statuses *)
(*****************************************************************************)

(*s: constants [[TinyShell]] tables *)
let vars : (string, value) Hashtbl.t = Hashtbl.create 64
let fns : (string, cmd) Hashtbl.t = Hashtbl.create 16
(*e: constants [[TinyShell]] tables *)

(*s: function [[TinyShell.get]] *)
let get (x : string) : value =
  let find x = Hashtbl.find_opt vars x ||| [] in
  match int_of_string_opt x with
  | Some n when n > 0 ->
      (match List.nth_opt (find "*") (n - 1) with Some v -> [ v ] | None -> [])
  | _ -> find x
(*e: function [[TinyShell.get]] *)

(*s: function [[TinyShell.set]] *)
let set (x : string) (v : value) : unit =
  if v = [] then Hashtbl.remove vars x else Hashtbl.replace vars x v
(*e: function [[TinyShell.set]] *)

(*s: functions [[TinyShell]] status *)
let status () : TSys.status = String.concat "" (get "status")
let set_status (s : TSys.status) = set "status" [ s ]
(*e: functions [[TinyShell]] status *)

(*s: function [[TinyShell.local]] *)
(* [local x v f] runs f with x set to v, then sets x back *)
let local (x : string) (v : value) (f : unit -> unit) : unit =
  let old = get x in
  set x v;
  Fun.protect (fun () -> set x old) f
(*e: function [[TinyShell.local]] *)

(*s: function [[TinyShell.truth]] *)
(* a status is true when all its parts are: "", "0|", "|" *)
let truth (s : TSys.status) : bool =
  String.for_all (fun c -> c = '0' || c = '|') s
(*e: function [[TinyShell.truth]] *)

(*s: function [[TinyShell.code]] *)
(* a status's exit code, as rc gives it: the leading number, or 1 *)
let code (s : TSys.status) : int =
  if truth s then 0
  else
    match int_of_string_opt (List.hd (String.split_on_char '|' s)) with
    | Some n when n > 0 -> n
    | _ -> 1
(*e: function [[TinyShell.code]] *)

(*s: function [[TinyShell.pipe_status]] *)
(* A pipe's status from its stages' statuses, as rc computes it: a|b|c
 * is (a|b)|c, where a|b's status is what a child that ran it would
 * exit with, its first number. So 1|2|3 gives 1|3. *)
let pipe_status (statuses : TSys.status list) : TSys.status =
  let exited s = let n = code s in if n = 0 then "" else string_of_int n in
  let piped acc s =
    match acc with None -> Some s | Some a -> Some (exited a ^ "|" ^ s) in
  Option.get (List.fold_left piped None statuses)
(*e: function [[TinyShell.pipe_status]] *)

(*s: constant [[TinyShell.eflag]] *)
(* -e: a failure ends the shell, outside a condition *)
let eflag = ref false
(*e: constant [[TinyShell.eflag]] *)

(*s: function [[TinyShell.check]] *)
(* [check e] is called after a command's status is set, once the fds
 * are put back (a 2> would take the message): with -v it prints a
 * failure, and with -e it ends the shell on one. *)
let check (e : bool) : unit =
  let s = status () in
  if not (truth s) then begin
    Logs.info (fun m -> m "status %s" s);
    if !eflag && e then raise (Exits s)
  end
(*e: function [[TinyShell.check]] *)

(*s: constants [[TinyShell]] interrupts *)
(* ^C at the prompt (interactive's): typed (TinyLibSystem.interrupted(),
 * which interactive() sets, where the capability is), or a child that a
 * signal ended (interrupted). A loop or a ; then goes no further
 * (stop), where it went on to the next command, and a loop of builtins
 * never ended. A script is ended by ^C itself, as rc's *)
let prompting = ref false
let interrupted = ref false
let typed : (unit -> bool) ref = ref (fun () -> false)
(*e: constants [[TinyShell]] interrupts *)

(*s: function [[TinyShell.stop]] *)
let stop () =
  if !prompting && (!typed () || !interrupted) then
    (interrupted := false; raise Interrupted)
(*e: function [[TinyShell.stop]] *)

(*s: function [[TinyShell.ending]] *)
(* how the shell, or a child, exits with a status *)
let ending (s : TSys.status) : Exit.t =
  match code s with 0 -> Exit.OK | n -> Exit.Code n
(*e: function [[TinyShell.ending]] *)

(*****************************************************************************)
(* Processes and fds *)
(*****************************************************************************)

(*s: function [[TinyShell.wait]] *)
(* waits for a child and returns its status; a child that a signal
 * ended is reported, as rc does *)
let wait (caps : < Cap.wait; Cap.stderr; .. >) (pid : TSys.pid)
    : TSys.status =
  let s = TSys.wait caps pid in
  if String.starts_with "signal" s then begin
    TSys.eprint caps (string_of_int pid ^ ": " ^ s ^ "\n");
    interrupted := true
  end;
  s
(*e: function [[TinyShell.wait]] *)

(*s: function [[TinyShell.die]] *)
let die (caps : < Cap.stderr; .. >) (m : string) : TSys.status =
  TSys.eprint caps ("tiny-shell: " ^ m ^ "\n"); "error"
(*e: function [[TinyShell.die]] *)

(*s: function [[TinyShell.fork]] *)
(* Runs f in a child, which exits with the status f leaves. When there
 * can be no child (tiny-kernel's processes or memory all taken: "try
 * again", rc's word for it), raises Error, the shell's own exception,
 * which a child's handler catches. *)
let fork (caps : < Cap.fork; Cap.stderr; .. >) (f : unit -> unit)
    : TSys.pid =
  TSys.flush caps;
  match (try TSys.fork caps with Failure m -> error m) with
  | None ->
      let st =
        try f (); status () with Exits s -> s | Error m -> die caps m in
      TSys.flush caps;
      TSys.exit caps (ending st)
  | Some pid -> pid
(*e: function [[TinyShell.fork]] *)

(*s: function [[TinyShell.environment]] *)
(* the variables, as the environment of a program run *)
let environment () : string list =
  Hashtbl.fold (fun x v acc ->
    if x = "*" then acc else (x ^ "=" ^ to_env v) :: acc)
    vars []
(*e: function [[TinyShell.environment]] *)

(*s: function [[TinyShell.candidates]] *)
(* the files a command's name can be: itself if it has a /, else the
 * name in each directory of $PATH *)
let candidates (name : string) : string list =
  if String.contains name '/' then [ name ]
  else
    List.map (fun d -> Filename.concat d name)
      (String.split_on_char ':' (String.concat "" (get "PATH")))
(*e: function [[TinyShell.candidates]] *)

(*s: function [[TinyShell.exec]] *)
(* Runs the program in place of the shell's child. It never returns:
 * when no program is found, the child exits. *)
let exec (caps : < Cap.exec; Cap.stderr; .. >) (argv : string list) : 'a =
  let name = List.hd argv in
  let why =
    List.fold_left (fun _ f ->
        TSys.exec caps (Fpath.v f) argv (environment ()))
      "not found" (candidates name) in
  TSys.eprint caps (name ^ ": " ^ why ^ "\n");
  TSys.exit caps (Exit.Code 1)
(*e: function [[TinyShell.exec]] *)

(*s: function [[TinyShell.spawn]] *)
(* [spawn caps argv] starts the program without a fork, found in $PATH
 * as exec() finds it, and returns its pid. Returns None where the
 * system has no spawn (TinyLibSystem's Unix one fails) or the program
 * is not found. *)
let spawn (caps : < Cap.open_in; Cap.fork; Cap.exec; Cap.stdout;
                    Cap.stderr; .. >) (argv : string list) : TSys.pid option =
  let exists f = TSys.exists caps (Fpath.v f) in
  let* f = List.find_opt exists (candidates (List.hd argv)) in
  TSys.flush caps;
  try TSys.spawn caps (Fpath.v f) argv with Failure _ -> None
(*e: function [[TinyShell.spawn]] *)

(*s: function [[TinyShell.launch]] *)
(* [launch caps argv] starts the program in a child and returns its pid.
 *
 * opti: it spawns the program where the system can (tiny-kernel),
 * instead of forking then exec'ing. A fork copies the shell's whole
 * partition, a megabyte and more for an ML program, only for exec to
 * throw it away; that copy was the kernel's hottest loop (k_copy) in a
 * build, where rc runs every recipe's commands
 * (plan_tiny_self_speed.md).
 *
 * The spawned child has the shell's fds as they are at the spawn, the
 * redirections included (with_fds() runs around command()), and also those
 * the library opened for itself (TinyLibSystem's private_fds), open and
 * unused, which an exec would have closed. Without a spawn, or when the
 * program is not found, it forks and execs as before: exec() reports
 * "not found", and passes the variables as the environment
 * (tiny-kernel has none).
 *
 * Windows has no fork, only CreateProcess, a spawn; fork's cost and its
 * other troubles are Baumann et al.'s "A fork() in the road" (HotOS
 * 2019).
 * old: fork caps (fun () -> exec caps argv), always *)
let launch (caps : < Cap.open_in; Cap.fork; Cap.exec; Cap.exit; Cap.stdout;
                     Cap.stderr; .. >) (argv : string list) : TSys.pid =
  match spawn caps argv with
  | Some pid -> pid
  | None -> fork caps (fun () -> exec caps argv)
(*e: function [[TinyShell.launch]] *)

(*s: function [[TinyShell.with_fds]] *)
(* [with_fds changes f] opens each fd on its file, runs f, then puts
 * each fd back *)
let with_fds (caps : < Cap.open_in; Cap.open_out; .. >)
    (changes : (TSys.fd * Fpath.t * mode) list) (f : unit -> unit) : unit =
  (* -v: printed before any fd changes, so that a 2> does not take it *)
  changes |> List.iter (fun (n, file, mode) ->
    let verb =
      match mode with
      | Read -> "reading" | Write -> "writing" | Append -> "appending" in
    Logs.info (fun m -> m "%s %s (fd %d)" verb (Fpath.to_string file) n));
  TSys.flush caps;
  let saved = List.map (fun (n, _, _) -> n, TSys.save n) changes in
  let restore () =
    TSys.flush caps;
    List.rev saved |> List.iter (fun (n, s) ->
      match s with
      | Some s -> TSys.dup2 s n; TSys.close s
      | None -> TSys.close n)
  in
  let change (n, file, mode) =
    (* (not close-on-exec, as it was: it is closed two lines down) *)
    let f =
      try
        (match mode with
         | Read -> TSys.open_in caps file
         | Write -> TSys.open_out caps file
         | Append -> TSys.open_append caps file)
      with Failure m -> error (Fpath.to_string file ^ ": " ^ m) in
    TSys.dup2 f n;
    TSys.close f
  in
  (try List.iter change changes with e -> restore (); raise e);
  Fun.protect restore f
(*e: function [[TinyShell.with_fds]] *)

(*s: function [[TinyShell.into]] *)
(* [into w r f] runs f in a child whose standard output is w, the pipe's
 * other end r closed there *)
let into (caps : < Cap.fork; Cap.stderr; .. >) (w : TSys.fd) (r : TSys.fd)
    (f : unit -> unit) : TSys.pid =
  fork caps (fun () ->
    TSys.dup2 w 1; TSys.close w; TSys.close r; f ())
(*e: function [[TinyShell.into]] *)

(*****************************************************************************)
(* Evaluation *)
(*****************************************************************************)

(*s: constant [[TinyShell.background]] *)
let background : TSys.pid list ref = ref []
(*e: constant [[TinyShell.background]] *)

(*s: constant [[TinyShell.builtins]] *)
(* The builtins: what a child could not do for the shell (cd, exit,
 * shift change the shell itself; wait waits for its own children).
 * The rest of rc's (eval, ., whatis...) are dropped (TinyShell.mli);
 * ~ is a keyword, its own node (Match) *)
let builtins = [ "cd"; "exit"; "shift"; "wait" ]
(*e: constant [[TinyShell.builtins]] *)

(*s: function [[TinyShell.builtin]] *)
(* [builtin caps b args] runs b, one of builtins, with args; a wrong
 * number of arguments is reported as rc does *)
let builtin (caps : < Cap.chdir; Cap.wait; Cap.stderr; .. >) (b : string)
    (args : string list) : unit =
  let usage u st = TSys.eprint caps ("Usage: " ^ u ^ "\n"); set_status st in
  match b, args with
  | "cd", ([] | [ _ ]) ->
      let dir =
        match args with [ d ] -> d | _ -> String.concat "" (get "HOME") in
      (try TSys.chdir caps (path dir); set_status ""
       with Failure m ->
         TSys.eprint caps ("Can't cd " ^ dir ^ ": " ^ m ^ "\n");
         set_status "can't cd")
  | "cd", _ -> usage "cd [directory]" "can't cd"
  | "exit", _ -> raise (Exits (match args with s :: _ -> s | [] -> status ()))
  | "shift", ([] | [ _ ]) ->
      let n = match args with [ n ] -> (int_of_string_opt n ||| 1) | _ -> 1 in
      set "*" (List.filteri (fun i _ -> i >= n) (get "*"));
      set_status ""
  | "shift", _ -> usage "shift [n]" "shift usage"
  | "wait", [] ->
      List.iter (fun pid -> set_status (wait caps pid)) (List.rev !background);
      background := []
  | _ -> error ("Usage: " ^ b)
(*e: function [[TinyShell.builtin]] *)

(*s: type [[TinyShell.exec_mode]] *)
(* Where a simple command's program runs. Waited: in a child, started
 * (spawned or forked) while the shell waits for it, as for a command
 * typed. In_place: in place of the current process, exec'd without a
 * fork, when that process is a child shell with nothing left to do
 * (child(), for a pipe's stage, & or @), as rc does: one process
 * instead of a child of the child that this one would only wait for. *)
type exec_mode = Waited | In_place
(*e: type [[TinyShell.exec_mode]] *)

(*s: function [[TinyShell.run]] *)
(* [run caps e c] runs c; e says whether -e applies here, which it does
 * not in a condition *)
let rec run (caps : < caps; .. >) (e : bool) (c : cmd) : unit =
  let run = run caps e and cond = run caps false and words = words caps in
  match c with
  | Simple (ws, rs) -> simple caps Waited ws rs; check e
  | Empty -> ()
  | Seq (a, b) -> run a; stop (); run b
  (*s: [[TinyShell.run()]] background *)
  | Async c ->
      let pid = fork caps (fun () -> child caps e c) in
      background := pid :: !background;
      set "apid" [ string_of_int pid ]
  (*e: [[TinyShell.run()]] background *)
  (*s: [[TinyShell.run()]] conditions *)
  | And (a, b) -> cond a; if truth (status ()) then run b
  | Or (a, b) -> cond a; if not (truth (status ())) then run b
  | Not c -> cond c; set_status (if truth (status ()) then "false" else "")
  | If (c, body) -> cond c; if truth (status ()) then run body
  (*e: [[TinyShell.run()]] conditions *)
  (*s: [[TinyShell.run()]] loops *)
  | While (c, body) ->
      let rec loop () =
        stop (); cond c; if truth (status ()) then (run body; loop ()) in
      loop ()
  | For (x, list, body) ->
      List.iter (fun v -> stop (); set x [ v ]; run body) (words list)
  (*e: [[TinyShell.run()]] loops *)
  (*s: [[TinyShell.run()]] definitions *)
  | Fn (f, body) -> Hashtbl.replace fns f body
  | Assign (x, v, None) -> set x (words v)
  | Assign (x, v, Some c) -> local x (words v) (fun () -> run c)
  (*e: [[TinyShell.run()]] definitions *)
  | Brace (c, rs) -> with_fds caps (redirs caps rs) (fun () -> run c)
  (*s: [[TinyShell.run()]] subshell *)
  | Subshell c ->
      set_status (wait caps (fork caps (fun () -> child caps e c))); check e
  (*e: [[TinyShell.run()]] subshell *)
  | Pipe _ -> set_status (pipe_status (pipeline caps e c)); check e
  (*s: [[TinyShell.run()]] matching *)
  | Match args ->
      (* ~ subject pattern ...: the words are taken as they are, NOT
       * GLOBBED; there is no redirection, since ~ writes nothing *)
      let found =
        match List.concat_map (word caps) args with
        | s :: pats -> List.exists (fun p -> matches p (unescape s)) pats
        | [] -> false in
      set_status (if found then "" else "no match")
  (*e: [[TinyShell.run()]] matching *)
(*e: function [[TinyShell.run]] *)

(*s: function [[TinyShell.pipeline]] *)
(* [pipeline caps e c] runs a pipe and returns its stages' statuses,
 * left to right. The shell forks each stage but the last, which it runs
 * itself, and each child execs its command in place (child()). So
 * a|b|c|d costs four processes, not seven (TinyShell.mli's archi:).
 * old: a|b|c, the tree Pipe (Pipe (a, b), c), ran a|b in a child
 * shell, which forked for a and for b, and so on to the left *)
and pipeline (caps : < caps; .. >) (e : bool) (c : cmd)
    : TSys.status list =
  (* a|b|c's stages, left to right: the tree is Pipe (Pipe (a, b), c) *)
  let rec stages (c : cmd) (acc : cmd list) : cmd list =
    match c with Pipe (a, b) -> stages a (b :: acc) | c -> c :: acc in
  let saved = Option.get (TSys.save 0) in
  let pids = ref [] in
  let rec go = function
    | [ last ] -> run caps e last
    | c :: rest ->
        let r, w = TSys.pipe caps in
        pids := into caps w r (fun () -> child caps e c) :: !pids;
        TSys.close w;
        TSys.dup2 r 0;
        TSys.close r;
        go rest
    | [] -> ()
  in
  (* (when a stage cannot be forked, the ones that were are waited for) *)
  (try
     Fun.protect
       (fun () -> TSys.flush caps; TSys.dup2 saved 0; TSys.close saved)
       (fun () -> go (stages c []))
   with ex ->
     List.iter (fun pid -> ignore (wait caps pid)) !pids; raise ex);
  let last = status () in
  List.map (wait caps) (List.rev !pids) @ [ last ]
(*e: function [[TinyShell.pipeline]] *)

(*s: function [[TinyShell.child]] *)
(* [child caps e c] runs c in a forked shell, as the last thing it does:
 * a program is exec'd in place (In_place) *)
and child (caps : < caps; .. >) (e : bool) (c : cmd) : unit =
  match c with
  | Simple (ws, rs) -> simple caps In_place ws rs
  | c -> run caps e c
(*e: function [[TinyShell.child]] *)

(*s: function [[TinyShell.simple]] *)
(* a simple command: its words, printed with -v as it runs (rc's -x) *)
and simple (caps : < caps; .. >) (mode : exec_mode) ws rs : unit =
  let argv : value = words caps ws in
  Logs.info (fun m -> m "run %s" (String.concat " " argv));
  with_fds caps (redirs caps rs) (fun () -> command caps mode argv)
(*e: function [[TinyShell.simple]] *)

(*s: function [[TinyShell.command]] *)
(* [command caps mode argv] runs a function, a builtin or a program *)
and command (caps : < caps; .. >) (mode : exec_mode) (argv : string list)
    : unit =
  match argv with
  | [] -> ()
  (* a function's body is no condition, even called from one *)
  | f :: args when Hashtbl.mem fns f ->
      local "*" args (fun () -> run caps true (Hashtbl.find fns f))
  | b :: args when List.mem b builtins ->
      builtin caps b args
  | _ ->
      (match mode with
       | In_place -> exec caps argv
       | Waited -> set_status (wait caps (launch caps argv)))
(*e: function [[TinyShell.command]] *)

(*s: function [[TinyShell.redirs]] *)
and redirs (caps : < caps; .. >) (rs : redir list)
    : (TSys.fd * Fpath.t * mode) list =
  rs |> List.map (fun (n, mode, w) ->
    match words caps [ w ] with
    | [ "" ] -> error "no file name"
    | [ file ] -> n, Fpath.v file, mode
    | _ -> error "a redirection needs one file")
(*e: function [[TinyShell.redirs]] *)

(*s: function [[TinyShell.word]] *)
(* a word's values, with the characters not to glob escaped *)
and word caps (w : word) : value =
  let piece = function
    | Lit (s, quoted) -> [ if quoted then escape s else s ]
    | Var x -> List.map escape (get x)
    | Count x -> [ string_of_int (List.length (get x)) ]
    (*s: [[TinyShell.word()]] output of a command *)
    | Back c ->
        let r, w = TSys.pipe caps in
        let pid = into caps w r (fun () -> child caps true c) in
        TSys.close w;
        let out = TSys.read_all r in
        TSys.close r;
        set_status (wait caps pid);
        String.split_on_char '\n' out
        |> List.concat_map (String.split_on_char ' ')
        |> List.concat_map (String.split_on_char '\t')
        |> List.filter (( <> ) "")
        |> List.map escape
    (*e: [[TinyShell.word()]] output of a command *)
  in
  match w with
  | [] -> []
  | first :: rest ->
      List.fold_left (fun acc p -> join acc (piece p)) (piece first) rest
(*e: function [[TinyShell.word]] *)

(*s: function [[TinyShell.words]] *)
and words caps (ws : word list) : value =
  List.concat_map (fun w -> List.concat_map (glob caps) (word caps w)) ws
(*e: function [[TinyShell.words]] *)

(*****************************************************************************)
(* Main *)
(*****************************************************************************)

(*s: function [[TinyShell.parsed]] *)
(* prints a parsed command's tree with -debug, and returns it *)
let parsed (c : cmd) : cmd =
  Logs.debug (fun m -> m "%s" (show_cmd c));
  c
(*e: function [[TinyShell.parsed]] *)

(*s: function [[TinyShell.source]] *)
(* runs the commands of a text, each one as soon as it is read *)
let source (caps : < caps; .. >) (text : string) : unit =
  let p : parser = { lx = { text; pos = 0 }; ahead = None } in
  let rec loop () =
    skipnl p;
    if peek p <> EOF then begin
      let cmd : cmd = body p (fun t -> t = NL || t = EOF) in
      run caps true (parsed cmd);
      loop ()
    end
  in
  loop ()
(*e: function [[TinyShell.source]] *)

(*s: function [[TinyShell.interactive]] *)
(* Runs the commands typed at a terminal, each one once it is complete.
 * A line that leaves the parser at the end of the text, inside a brace
 * or a quote, is continued on the next line, prompted by a tab. An
 * interrupt ends the program running, and the shell gives up the rest
 * of the command (stop), as rc. *)
let interactive (caps : < caps; Cap.stdin; Cap.signal; .. >) =
  TSys.catch_interrupt caps;
  typed := (fun () -> TSys.interrupted caps);
  prompting := true;
  let buf = Buffer.create 80 in
  let rec loop () =
    TSys.flush caps;
    TSys.eprint caps (if Buffer.length buf = 0 then "% " else "\t");
    match TSys.read_line caps with
    | None -> ()
    | Some line ->
        Buffer.add_string buf (line ^ "\n");
        let text = Buffer.contents buf in
        let p = { lx = { text; pos = 0 }; ahead = None } in
        (* (an error at the text's end means that the command goes on,
         * on the next line) *)
        (match
           (try Some (parsed (body p (( = ) EOF)))
            with Error m ->
              if p.lx.pos < String.length text then
                (Buffer.clear buf; set_status (die caps m));
              None)
         with
         | Some c ->
             Buffer.clear buf;
             interrupted := false; ignore (!typed ());
             (try run caps true c
              with
              | Interrupted -> ()
              | Error m -> set_status (die caps m)
              | Failure m -> set_status (die caps m))
         | None -> ());
        loop ()
  in
  loop ()
(*e: function [[TinyShell.interactive]] *)

(*s: function [[TinyShell.start]] *)
let start (caps : < caps; Cap.stdin; Cap.signal; Cap.env; .. >)
    (argv : string array) : Exit.t =

  (* the environment, with rc's lists split back *)
  TSys.environment caps
  |> List.iter (fun (k, v) -> set k (of_env v));
  set "pid" [ string_of_int (TSys.getpid caps) ];

  (*s: [[TinyShell.start()]] flags *)
  (* the flags *)
  let iflag = ref false in
  let rec flags = function
    | ("-v" | "-debug" | "-quiet" as a) :: rest ->
        ignore (TSys.logging [ a ]); flags rest
    | a :: rest
      when String.length a > 1 && a.[0] = '-'
           && String.for_all (fun c -> String.contains "-ei" c) a ->
        if String.contains a 'e' then eflag := true;
        if String.contains a 'i' then iflag := true;
        flags rest
    | "-c" :: cmd :: args -> set "*" args; Some cmd
    | file :: args ->
        Logs.info (fun m -> m "reading %s" file);
        set "*" args; Some (TSys.read_file caps (path file))
    | [] when !iflag || TSys.isatty caps -> None
    | [] -> Some (In_channel.input_all (TSys.stdin caps).ic)
  in
  (*e: [[TinyShell.start()]] flags *)

  (*s: [[TinyShell.start()]] running commands *)
  (* running commands *)
  let st =
    try
      (match flags (List.tl (Array.to_list argv)) with
       | Some text -> source caps text
       | None -> interactive caps);
      status ()
    with Exits s -> s | Error m -> die caps m | Failure m -> die caps m
  in
  (*e: [[TinyShell.start()]] running commands *)
  TSys.flush caps;
  ending st
(*e: function [[TinyShell.start]] *)

(*s: function [[TinyShell.main]] *)
let main (caps : < caps; Cap.stdin; Cap.signal; Cap.env; .. >)
    (argv : string array) : Exit.t =
  match Array.to_list argv with
  | [ _; ("-h" | "--help") ] -> TSys.print caps help; Exit.OK
  | _ -> start caps argv
(*e: function [[TinyShell.main]] *)

(*s: toplevel [[TinyShell]] *)
let () = TSys.main "tiny-shell" main
(*e: toplevel [[TinyShell]] *)
(*e: tiny/TinyShell.ml *)
