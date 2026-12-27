(*s: tiny/TinyLibRegex.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyLibRegex.mli *)

(*****************************************************************************)
(* The pattern *)
(*****************************************************************************)

(*s: type [[TinyLibRegex.node]] *)
(* A pattern is compiled into a tree, and the matcher walks the tree
 * over the text, backtracking. Each node is numbered as it is made,
 * its children first. For "(a|b)*c":
 *
 *                   Cat #6
 *                  /      \
 *             Star #4    Chr 'c' #5
 *                |
 *          Group 1 #3
 *                |
 *             Alt #2
 *             /     \
 *     Chr 'a' #0   Chr 'b' #1
 *
 * Searching "abab" for it, the matcher starts at 0: Star #4 at 0
 * takes the a, then Star #4 at 1 takes the b, and so on until Star #4
 * at 4 takes nothing more and Chr 'c' #5 at 4 fails at the text's end.
 * It then starts at 1, where Cat #6 asks Star #4 at 1 again. But that
 * pair failed already: #4 is always followed by the same rest of the
 * pattern, here c, so from 1 it would fail the same way, and it is
 * skipped. So the matcher keeps a memo, a bit per pair of a node's
 * number and a position, here 7 nodes by 5 positions, and tries each
 * pair at most once. A backtracker without it takes exponential time on
 * "(a+)*b". This is why a node has an id, and why e+ copies e (rep()): a
 * node must have one place in the tree, and so one rest. *)
type node = { id : int; kind : kind }
(*e: type [[TinyLibRegex.node]] *)

(*s: type [[TinyLibRegex.kind]] *)
and kind =
  | Chr of char
  | Any
  | In_set of (char * char) list       (* [a-z...]: its ranges *)
  | Not_in_set of (char * char) list   (* [^a-z...] *)
  | Bol
  | Eol
  | Cat of node * node
  | Alt of node * node
  | Star of node
  | Group of int * node                (* (e), \1 to \9 *)
  | Empty
(*e: type [[TinyLibRegex.kind]] *)

(*s: type [[TinyLibRegex.regex]] *)
(* A pattern compiled: its tree, and its number of nodes, since a
 * match's memo has a bit per node and position. *)
type regex = { rx_root : node; rx_nodes : int }
(*e: type [[TinyLibRegex.regex]] *)

(*s: constant [[TinyLibRegex.max_groups]] *)
(* The groups a pattern may have, \1 to \9, as sam's NSUBEXP, which is
 * 10 with the whole match. A match's captures are two positions for
 * each, the whole match's first. *)
let max_groups = 9
(*e: constant [[TinyLibRegex.max_groups]] *)
(*s: constant [[TinyLibRegex.ncaptures]] *)
let ncaptures = 2 * (max_groups + 1)
(*e: constant [[TinyLibRegex.ncaptures]] *)

(*****************************************************************************)
(* Parsing *)
(*****************************************************************************)

(*s: type [[TinyLibRegex.pchar]] *)
(* A pattern's character, as typed or after a backslash. *)
type pchar = Plain of char | Quoted of char
(*e: type [[TinyLibRegex.pchar]] *)

(*s: function [[TinyLibRegex.byte_of]] *)
let byte_of pc = match pc with Plain c -> c | Quoted c -> c
(*e: function [[TinyLibRegex.byte_of]] *)

(*s: type [[TinyLibRegex.parsing]] *)
(* What compile() works with: the pattern, the position read up to, the
 * nodes and the groups made so far, and the operator read last, which
 * an error names when an operand is missing after it, as sam's
 * messages do. *)
type parsing = {
  pattern : string;
  mutable pos : int;
  mutable ids : int;
  mutable groups : int;
  mutable after : char;
}
(*e: type [[TinyLibRegex.parsing]] *)

(*s: function [[TinyLibRegex.mk]] *)
(* Makes a node, numbered after the ones made before it. *)
let mk (ps : parsing) (kind : kind) : node =
  ps.ids <- ps.ids + 1;
  { id = ps.ids - 1; kind }
(*e: function [[TinyLibRegex.mk]] *)

(*s: function [[TinyLibRegex.at_end]] *)
let at_end (ps : parsing) : bool = ps.pos >= String.length ps.pattern
(*e: function [[TinyLibRegex.at_end]] *)

(*s: function [[TinyLibRegex.peek]] *)
let peek (ps : parsing) : char option =
  if at_end ps then None else Some ps.pattern.[ps.pos]
(*e: function [[TinyLibRegex.peek]] *)

(*s: function [[TinyLibRegex.next]] *)
(* Reads a character, and the one after a backslash; \n is a newline. *)
let next (ps : parsing) : pchar =
  let c = ps.pattern.[ps.pos] in
  ps.pos <- ps.pos + 1;
  if c = '\\' && not (at_end ps) then begin
    ps.pos <- ps.pos + 1;
    Quoted (match ps.pattern.[ps.pos - 1] with 'n' -> '\n' | c -> c)
  end
  else Plain c
(*e: function [[TinyLibRegex.next]] *)

(*s: function [[TinyLibRegex.set]] *)
(* Reads a class, after its [. Sam's rules: a ] at once closes an empty
 * class, and a - must have a byte on each side. *)
let set (ps : parsing) : kind =
  let neg = peek ps = Some '^' in
  if neg then ps.pos <- ps.pos + 1;
  let malformed () = failwith "malformed `[]'" in
  let rec ranges acc =
    if at_end ps then malformed ();
    match next ps with
    | Plain ']' -> List.rev acc
    | Plain '-' -> malformed ()
    | pc ->
        let c = byte_of pc in
        if peek ps = Some '-' then begin
          ps.pos <- ps.pos + 1;
          if at_end ps then malformed ();
          match next ps with
          | Plain ']' -> malformed ()
          | pc -> ranges ((c, byte_of pc) :: acc)
        end
        else ranges ((c, c) :: acc)
  in
  let rs = ranges [] in
  if neg then Not_in_set rs else In_set rs
(*e: function [[TinyLibRegex.set]] *)

(*s: function [[TinyLibRegex.copy]] *)
(* Makes a subtree again, with new nodes, numbered left first: each
 * pair's copies are made one after the other, the order of a
 * constructor's operands being the compiler's. *)
let rec copy (ps : parsing) (n : node) : node =
  let two a b = let a = copy ps a in let b = copy ps b in a, b in
  mk ps (match n.kind with
    | Cat (a, b) -> let a, b = two a b in Cat (a, b)
    | Alt (a, b) -> let a, b = two a b in Alt (a, b)
    | Star a -> Star (copy ps a)
    | Group (g, a) -> Group (g, copy ps a)
    | k -> k)
(*e: function [[TinyLibRegex.copy]] *)

(*s: function [[TinyLibRegex.alt]] *)
(* The four functions that follow parse Plan 9's notation by recursive
 * descent, one per level, the loosest first: alternatives, then
 * sequences, then repeats, then an atom. *)
let rec alt (ps : parsing) : node =
  let a = cat ps in
  if peek ps = Some '|' then begin
    ps.pos <- ps.pos + 1;
    ps.after <- '|';
    mk ps (Alt (a, alt ps))
  end
  else a
(*e: function [[TinyLibRegex.alt]] *)

(*s: function [[TinyLibRegex.cat]] *)
and cat (ps : parsing) : node =
  let a = rep ps in
  match peek ps with
  | None | Some ('|' | ')') -> a
  | _ -> mk ps (Cat (a, cat ps))
(*e: function [[TinyLibRegex.cat]] *)

(*s: function [[TinyLibRegex.rep]] *)
(* e+ is e then e*, and the second e is a copy, because the memo relies
 * on each node having one place in the tree. e? is e or nothing. *)
and rep (ps : parsing) : node =
  let rec go a =
    match peek ps with
    | Some '*' -> ps.pos <- ps.pos + 1; go (mk ps (Star a))
    | Some '+' ->
        ps.pos <- ps.pos + 1; go (mk ps (Cat (a, mk ps (Star (copy ps a)))))
    | Some '?' -> ps.pos <- ps.pos + 1; go (mk ps (Alt (a, mk ps Empty)))
    | _ -> a
  in
  go (atom ps)
(*e: function [[TinyLibRegex.rep]] *)

(*s: function [[TinyLibRegex.atom]] *)
and atom (ps : parsing) : node =
  let missing c = failwith ("no operand for `" ^ String.make 1 c ^ "'") in
  if at_end ps then missing ps.after;
  match next ps with
  | Quoted c -> mk ps (Chr c)
  | Plain '.' -> mk ps Any
  | Plain '^' -> mk ps Bol
  | Plain '$' -> mk ps Eol
  | Plain '(' ->
      (* A tenth group would put its captures past their array's end. *)
      if ps.groups = max_groups then failwith "too many subexpressions";
      ps.groups <- ps.groups + 1;
      ps.after <- '(';
      let g = ps.groups in
      let e = alt ps in
      if peek ps <> Some ')' then failwith "unmatched `('";
      ps.pos <- ps.pos + 1;
      mk ps (Group (g, e))
  | Plain '[' -> mk ps (set ps)
  | Plain (('*' | '+' | '?') as c) -> missing c
  | Plain ('|' | ')') -> missing ps.after
  | Plain c -> mk ps (Chr c)
(*e: function [[TinyLibRegex.atom]] *)

(*s: function [[TinyLibRegex.compile]] *)
(* Parses a whole pattern: what is left after alt() is a ) too many. *)
let compile (p : string) : regex =
  let ps = { pattern = p; pos = 0; ids = 0; groups = 0; after = ' ' } in
  (* The empty pattern matches everywhere. The editor never gives it:
   * its empty pattern is the last one. *)
  let r : node = if p = "" then mk ps Empty else alt ps in
  if not (at_end ps) then failwith "unmatched `)'";
  { rx_root = r; rx_nodes = ps.ids }
(*e: function [[TinyLibRegex.compile]] *)

(*****************************************************************************)
(* Matching *)
(*****************************************************************************)

(*s: function [[TinyLibRegex.in_ranges]] *)
(* Says whether a character is in one of a set's ranges. *)
let in_ranges (rs : (char * char) list) c =
  List.exists (fun (a, b) -> a <= c && c <= b) rs
(*e: function [[TinyLibRegex.in_ranges]] *)

(*s: function [[TinyLibRegex.memo]] *)
(* [memo nodes base lim] has a bit per pair of a node and a position
 * from base to lim, 30 bits in an int. A byte per pair, by Bytes, would
 * take eight times the memory (old: tiny-ml had no Bytes). *)
let memo nodes base lim = Array.make (((nodes * (lim - base + 1)) / 30) + 1) 0
(*e: function [[TinyLibRegex.memo]] *)

(*s: function [[TinyLibRegex.ends_in]] *)
(* [ends_in seen base root text s lim k] calls k j caps for each way
 * root matches text from s, ending at j by lim, in the order the
 * pattern prefers them, with caps the captures. A (node, position) pair
 * is tried once and marked in seen, its position counted from base: a
 * second try could only find the same ends again. *)
let ends_in seen base root (text : string) (s : int) (lim : int)
    (k : int -> int array -> unit) =
  let caps = Array.make ncaptures (-1) in
  let rec m n i k =
    let key = (n.id * (lim - base + 1)) + (i - base) in
    if (seen.(key / 30) lsr (key mod 30)) land 1 = 0 then begin
      seen.(key / 30) <- seen.(key / 30) lor (1 lsl (key mod 30));
      match n.kind with
      (*s: [[TinyLibRegex.ends_in()]] cases, a byte *)
      | Chr c -> if i < lim && text.[i] = c then k (i + 1)
      | Any -> if i < lim && text.[i] <> '\n' then k (i + 1)
      | In_set rs ->
          if i < lim && text.[i] <> '\n' && in_ranges rs text.[i] then k (i + 1)
      | Not_in_set rs ->
          if i < lim && text.[i] <> '\n' && not (in_ranges rs text.[i]) then
            k (i + 1)
      (*e: [[TinyLibRegex.ends_in()]] cases, a byte *)
      (*s: [[TinyLibRegex.ends_in()]] cases, no byte *)
      | Bol -> if i = 0 || text.[i - 1] = '\n' then k i
      | Eol -> if i = String.length text || text.[i] = '\n' then k i
      | Empty -> k i
      (*e: [[TinyLibRegex.ends_in()]] cases, no byte *)
      (*s: [[TinyLibRegex.ends_in()]] cases, operators *)
      | Cat (a, b) -> m a i (fun j -> m b j k)
      | Alt (a, b) -> m a i k; m b i k
      | Star a -> m a i (fun j -> m n j k); k i
      (*e: [[TinyLibRegex.ends_in()]] cases, operators *)
      (*s: [[TinyLibRegex.ends_in()]] cases, groups *)
      (* The group's start and end are set while the rest is tried,
       * then put back for the other ways. *)
      | Group (g, a) ->
          let o = caps.(2 * g) in
          caps.(2 * g) <- i;
          m a i (fun j ->
              let e = caps.((2 * g) + 1) in
              caps.((2 * g) + 1) <- j;
              k j;
              caps.((2 * g) + 1) <- e);
          caps.(2 * g) <- o
      (*e: [[TinyLibRegex.ends_in()]] cases, groups *)
    end
  in
  m root s (fun j -> caps.(0) <- s; caps.(1) <- j; k j caps)
(*e: function [[TinyLibRegex.ends_in]] *)

(*****************************************************************************)
(* Searching *)
(*****************************************************************************)

(*s: type [[TinyLibRegex.found]] *)
(* See TinyLibRegex.mli *)
type found = { span : int * int; groups : (int * int) option array }
(*e: type [[TinyLibRegex.found]] *)

(*s: function [[TinyLibRegex.found_of]] *)
(* Makes a match out of the matcher's captures, two positions for the
 * whole match then two for each group, -1 for a group that did not
 * match. It makes new values, since the matcher changes the captures
 * as it goes on. *)
let found_of (caps : int array) : found =
  let span g =
    let s = caps.(2 * g) and e = caps.((2 * g) + 1) in
    if s >= 0 && e >= 0 then Some (s, e) else None in
  { span = (caps.(0), caps.(1));
    groups = Array.init (max_groups + 1) span }
(*e: function [[TinyLibRegex.found_of]] *)

(*s: function [[TinyLibRegex.longest]] *)
(* Returns the longest match starting at s, with seen the search's memo
 * (positions from base). *)
let longest seen base rx text s lim : found option =
  let best = ref None in
  ends_in seen base rx.rx_root text s lim (fun j caps ->
      match !best with
      | Some (e, _) when e >= j -> ()
      | _ -> best := Some (j, found_of caps));
  match !best with Some (_, m) -> Some m | None -> None
(*e: function [[TinyLibRegex.longest]] *)

(*s: function [[TinyLibRegex.search]] *)
(* Finds the leftmost-longest match starting in [p, lim], with one memo
 * for all the starts. A node is always followed by the same rest of the
 * pattern, so a (node, position) pair that led to no match from one
 * start leads to none from another; and every start before the one
 * that matches failed whole. So each pair is tried once for the whole
 * search, and a search that fails reads the text about once. *)
let search rx text p lim : found option =
  let seen = memo rx.rx_nodes p lim in
  let rec from s =
    if s > lim then None
    else
      match longest seen p rx text s lim with
      | Some m -> Some m
      | None -> from (s + 1) in
  from p
(*e: function [[TinyLibRegex.search]] *)

(*s: function [[TinyLibRegex.matches]] *)
let matches (rx : regex) line =
  search rx line 0 (String.length line) <> None
(*e: function [[TinyLibRegex.matches]] *)

(*s: function [[TinyLibRegex.search_back]] *)
(* Searches backwards from p for the match ending nearest before p, and
 * the longest of those. Each start has a memo of its own, since all
 * starts are tried, and a match from one does not make a later one
 * fail. *)
let search_back rx text p : found option =
  let best = ref None in
  for s = 0 to p do
    ends_in (memo rx.rx_nodes s p) s rx.rx_root text s p (fun j caps ->
      let better =
        match !best with
        | None -> true
        | Some (b : found) ->
            let s0, e0 = b.span in
            e0 < j || (e0 = j && s0 > s) in
      if better then best := Some (found_of caps))
  done;
  !best
(*e: function [[TinyLibRegex.search_back]] *)
(*e: tiny/TinyLibRegex.ml *)
