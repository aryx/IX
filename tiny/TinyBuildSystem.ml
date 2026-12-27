(*s: tiny/TinyBuildSystem.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See TinyBuildSystem.mli
 *)
open Common
module TSys = TinyLibSystem

(*s: constant [[TinyBuildSystem.usage]] *)
let usage =
  "usage: tiny-build [-f Buildfile] [-j N] [-n] [-g] [-t]\n"
  ^ "                  [NAME=value ...] [target ...]"
(*e: constant [[TinyBuildSystem.usage]] *)

(*s: constant [[TinyBuildSystem.help]] *)
(* What -h prints: the usage, what each option does, and an example of
 * each of a Buildfile's five kinds of lines *)
let help = usage ^ {|

tiny-build remakes the targets that are out of date, following the rules
of the Buildfile (-f names another one). A target is out of date when the
contents of what it is made from changed, whatever their times: the stamps
that say so are kept in .tiny-build.
-j N: runs up to N recipes at once. A recipe sees N as $NPROC (mk's name)
      to pass it on to a build it runs: cd dir && build -j $NPROC.
-n: prints the recipes without running them.
-g: prints the graph, for dot.
-t: prints each recipe's time as it ends. At the end, it prints the times
    by kind of target (bin/*, ml/*.s) and the time spent outside recipes
    (the digests, the graph); when recipes ran in parallel, their total
    instead and how many ran at once on average. Last, it prints the
    critical path: the longest chain of recipes, each waiting for the one
    before it. No -j makes a build shorter than this chain, so to use more
    cores, make its recipes faster or drop prerequisites they do not need.
NAME=value sets a variable, over the Buildfile's value, as in mk. On the
host, tiny-build TINY=tiny- runs tiny-ml, tiny-cc... for a Buildfile that
says ${TINY}ml.

A Buildfile has five kinds of lines, and that is all its syntax:
  # a comment
  OBJS = hello.o world.o          a variable: a list of words
  SRCS = ${OBJS:%.o=%.c}          a substitution: each word changed by a
                                  pattern, in a variable's or a rule's line
  hello: $OBJS                    a rule: targets, then prerequisites
      cc -o $target $prereq       its recipe: the lines that start with a
                                  blank, run by rc -e
  %.o: %.c                        a pattern rule: % matches the stem
      cc -c $stem.c
  lib/&.o: lib/&.c                & matches a stem with no / or . in it
  <.depend                        an include, read if the file exists

tiny-build then makes hello, the first rule's target. After a comment is
added to world.c, it recompiles world.c but relinks nothing, since world.o
came out the same.
|}
(*e: constant [[TinyBuildSystem.help]] *)

(*****************************************************************************)
(* Types *)
(*****************************************************************************)

(*s: type [[TinyBuildSystem.target]] *)
(* A rule's target: an exact name, or a pattern kept as the text before
 * and after its % or its &. An & stem, as in mk, has no / or ., so it
 * matches x.o in one directory but not y/x.o. The .mli says why there
 * are both. *)
type target =
  | Exact of string
  | Pattern of string * string | Amp of string * string
(*e: type [[TinyBuildSystem.target]] *)

(*s: function [[TinyBuildSystem.target_of]] *)
let target_of (s : string) : target =
  match s with
  | [%s pre ^ "%" ^ suf] -> Pattern (pre, suf)
  | [%s pre ^ "&" ^ suf] -> Amp (pre, suf)
  | _ -> Exact s
(*e: function [[TinyBuildSystem.target_of]] *)
(*s: function [[TinyBuildSystem.show_target]] *)
let show_target = function
  | Exact s -> s
  | Pattern (pre, suf) -> pre ^ "%" ^ suf
  | Amp (pre, suf) -> pre ^ "&" ^ suf
(*e: function [[TinyBuildSystem.show_target]] *)


(*s: type [[TinyBuildSystem.rule]] *)
type rule = {
  target : target;
  prereqs : string list;
  recipe : string option;
}
(*e: type [[TinyBuildSystem.rule]] *)

(*s: types [[TinyBuildSystem]] node *)
type node = {
  name : string;
  deps : node list;
  make : make;
}
(* A node is a source, or is made by a recipe; a pattern's recipe comes
 * with its stem. *)
and make = Source | Recipe of step
and step = { text : string; stem : string }
(*e: types [[TinyBuildSystem]] node *)

(*s: type [[TinyBuildSystem.vars]] *)
(* the Buildfile's variables, each with its words *)
type vars = (string, string list) Hashtbl.t
(*e: type [[TinyBuildSystem.vars]] *)

(*s: type [[TinyBuildSystem.store]] *)
(* What tiny-build remembers, a build system's store (the word of "Build
 * Systems a la Carte"). .tiny-build keeps the first two between runs:
 * the last build's stamps, keyed by node name (they belong to nodes,
 * not files, so a target like all has one too), and the files'
 * digests with the size and date they were read at, keyed by path. The
 * third is the paths looked at in this run, each once, with the digest
 * of the file there, None when there is none (all's). *)
type store = {
  stamps : (string, Sha1.t) Hashtbl.t;
  known : (Fpath.t, int * int * Sha1.t) Hashtbl.t;
  digested : (Fpath.t, Sha1.t option) Hashtbl.t;
}
(*e: type [[TinyBuildSystem.store]] *)


type caps = [%mli]

type options = [%mli]

(*****************************************************************************)
(* Variables *)
(*****************************************************************************)

(* A variable's value is a list of words. It is expanded in a
 * Buildfile's lines as they are read, and in a recipe when it is
 * printed or stamped (expand(), keep). *)

(*s: function [[TinyBuildSystem.words]] *)
let words (s : string) : string list =
  String.split_on_char ' ' (String.map (fun c -> if c = '\t' then ' ' else c) s)
  |> List.filter (( <> ) "")
(*e: function [[TinyBuildSystem.words]] *)

(*s: function [[TinyBuildSystem.subst_word]] *)
(* [subst_word from to w] applies mk's ${X:from=to} to the word w. The %
 * in from matches any part of w, the stem, and the % in to puts it
 * back: from % and to TinyLibCore/%.tmi turn Stdlib into
 * TinyLibCore/Stdlib.tmi. A word that does not match stays as it is. *)
let subst_word (from : string) (to_ : string) (w : string) : string =
  match String_.cut '%' from with
  | None -> error ("${...:" ^ from ^ "=...}: no % in the pattern")
  | Some (pre, post) ->
      let n = String.length w and lp = String.length pre
      and ls = String.length post in
      if n >= lp + ls && String.sub w 0 lp = pre
         && String.sub w (n - ls) ls = post
      then
        let stem = String.sub w lp (n - lp - ls) in
        String.concat stem (String.split_on_char '%' to_)
      else w
(*e: function [[TinyBuildSystem.subst_word]] *)

(*s: type [[TinyBuildSystem.use]] *)
(* A use of a variable, found at a $ in a line: $X, ${X}, or
 * ${X:from=to} with its substitution. next is the index just after it. *)
type use = { var : string; subst : (string * string) option; next : int }
(*e: type [[TinyBuildSystem.use]] *)

(*s: function [[TinyBuildSystem.use_at]] *)
let use_at (s : string) (i : int) : use =
  let n = String.length s in
  let is_name c =
    c = '_' || ('a' <= c && c <= 'z') || ('A' <= c && c <= 'Z')
    || ('0' <= c && c <= '9') in
  let rec name_end j = if j < n && is_name s.[j] then name_end (j + 1) else j in
  if i + 1 < n && s.[i + 1] = '{' then begin
    let j = name_end (i + 2) in
    let name = String.sub s (i + 2) (j - i - 2) in
    match String.index_from_opt s j '}' with
    | None -> error ("${" ^ name ^ ": no closing brace")
    | Some c ->
        (* (the text between the name and the brace: "" or :from=to) *)
        let rest = String.sub s j (c - j) in
        let subst =
          match rest with
          | "" -> None
          | [%s ":" ^ from ^ "=" ^ to_] -> Some (from, to_)
          | _ -> error ("${" ^ name ^ rest ^ "}: not ${X} nor ${X:from=to}") in
        { var = name; subst; next = c + 1 }
  end
  else
    let j = name_end (i + 1) in
    { var = String.sub s (i + 1) (j - i - 1); subst = None; next = j }
(*e: function [[TinyBuildSystem.use_at]] *)

(*s: function [[TinyBuildSystem.expand]] *)
(* Replaces $X and ${X} by the value of X, and ${X:from=to} by X's words,
 * each changed by the pattern (subst_word()). An unknown X is an error,
 * except when a recipe is printed (keep): then it is left for the
 * shell, as a substitution is. *)
let expand (keep : bool) (vars : vars) (s : string) : string =
  let b = Buffer.create (String.length s) and n = String.length s in
  let rec go i =
    if i < n then
      if s.[i] = '$' && i + 1 < n then begin
        let u = use_at s i in
        let as_written () = String.sub s i (u.next - i) in
        Buffer.add_string b
          (match Hashtbl.find_opt vars u.var, u.subst with
           | Some v, None -> String.concat " " v
           (* (a recipe is printed as the shell will run it: as in mk,
            * substitutions are done in rules and variables, not in
            * recipes) *)
           | Some _, Some _ when keep -> as_written ()
           | Some v, Some (from, to_) ->
               String.concat " " (List.map (subst_word from to_) v)
           | None, _ when keep -> as_written ()
           | None, _ -> error ("undefined variable $" ^ u.var));
        go u.next
      end
      else (Buffer.add_char b s.[i]; go (i + 1)) in
  go 0;
  Buffer.contents b
(*e: function [[TinyBuildSystem.expand]] *)

(*****************************************************************************)
(* Parsing a Buildfile *)
(*****************************************************************************)

(* ----------------------------------------------------------------*)
(* a line's kind and parts *)
(* ----------------------------------------------------------------*)

(*s: function [[TinyBuildSystem.is_recipe]] *)
(* a recipe's line starts with a blank *)
let is_recipe (l : string) : bool = l <> "" && (l.[0] = '\t' || l.[0] = ' ')
(*e: function [[TinyBuildSystem.is_recipe]] *)

(*s: function [[TinyBuildSystem.strip]] *)
(* removes a line's comment *)
let strip (l : string) : string =
  match l with [%s code ^ "#" ^ _comment] -> code | _ -> l
(*e: function [[TinyBuildSystem.strip]] *)

(*s: function [[TinyBuildSystem.outside]] *)
(* The index of the first c in l outside any ${...}: a ${X:from=to}
 * contains both = and :, which must not split the line. *)
let outside (c : char) (l : string) : int option =
  let n = String.length l in
  let rec go i depth =
    if i >= n then None
    else
      match l.[i] with
      | '{' when i > 0 && l.[i - 1] = '$' -> go (i + 1) (depth + 1)
      | '}' when depth > 0 -> go (i + 1) (depth - 1)
      | ch when ch = c && depth = 0 -> Some i
      | _ -> go (i + 1) depth in
  go 0 0
(*e: function [[TinyBuildSystem.outside]] *)

(*s: type [[TinyBuildSystem.split]] *)
(* Where a line splits: at its = for a variable, or at its : for a
 * rule, whichever comes first. *)
type split = Var_at of int | Rule_at of int | Neither
(*e: type [[TinyBuildSystem.split]] *)

(*s: function [[TinyBuildSystem.split_of]] *)
let split_of (l : string) : split =
  match outside '=' l, outside ':' l with
  | Some i, Some j when i < j -> Var_at i
  | Some i, None -> Var_at i
  | _, Some j -> Rule_at j
  | None, None -> Neither
(*e: function [[TinyBuildSystem.split_of]] *)

(* ----------------------------------------------------------------*)
(* reading the lines *)
(* ----------------------------------------------------------------*)

(*s: function [[TinyBuildSystem.lines]] *)
(* Splits the text into lines numbered from 1. A backslash at the end of
 * a line joins the next line to it, as ocamldep breaks its long lines;
 * the joined line keeps the first one's number. *)
let lines (text : string) : (int * string) list =
  let ends_continued l = l <> "" && l.[String.length l - 1] = '\\' in
  (* joins to l the lines it continues; returns the joined line, how
   * many lines it took, and the lines after them *)
  let rec joined l k = function
    | next :: rest when ends_continued l ->
        joined (String.sub l 0 (String.length l - 1) ^ " " ^ next) (k + 1)
          rest
    | rest -> l, k, rest in
  let rec go n acc = function
    | [] -> List.rev acc
    | l :: rest ->
        let l, k, rest = joined l 1 rest in
        go (n + k) ((n, l) :: acc) rest in
  go 1 [] (String.split_on_char '\n' text)
(*e: function [[TinyBuildSystem.lines]] *)

(*s: function [[TinyBuildSystem.recipe_of]] *)
(* Takes the recipe at the head of the lines, with its lines trimmed.
 * Returns it (None when there is none) and the lines after it. *)
let recipe_of (ls : (int * string) list)
    : string option * (int * string) list =
  let rec go acc = function
    | (_, r) :: rs when is_recipe r -> go (String.trim r :: acc) rs
    | rs -> String.concat "\n" (List.rev acc), rs in
  let body, rest = go [] ls in
  (if body = "" then None else Some body), rest
(*e: function [[TinyBuildSystem.recipe_of]] *)

(*s: type [[TinyBuildSystem.reading]] *)
(* What parse() works with: the command line's variables, which the
 * Buildfile cannot change, then the variables and the rules read so
 * far, the last rule first. *)
type reading = {
  given : (string * string list) list;
  vars : vars;
  mutable rules : rule list;
}
(*e: type [[TinyBuildSystem.reading]] *)

(*s: function [[TinyBuildSystem.line]] *)
(* [line r l rest] reads the line l; rest holds the lines after it.
 * Returns the lines left to read, without its recipe if l is a rule,
 * and the file to include if l is <file. *)
let line (r : reading) (l : string) (rest : (int * string) list)
    : (int * string) list * Fpath.t option =
  match l with
  | _ when is_recipe l -> error ("a recipe line with no rule: " ^ l)
  | [%s "<" ^ file] when file <> "" ->
      let file = String.trim (expand false r.vars file) in
      rest, Some (Fpath.v file)
  | _ ->
      let l = strip l in
      (* the words of l from a to b, expanded *)
      let words_in a b = words (expand false r.vars (String.sub l a (b - a))) in
      match split_of l with
      | Var_at i ->
          let name = String.trim (String.sub l 0 i) in
          if not (List.mem_assoc name r.given) then
            Hashtbl.replace r.vars name (words_in (i + 1) (String.length l));
          rest, None
      | Rule_at j ->
          let recipe, rest = recipe_of rest in
          let prereqs = words_in (j + 1) (String.length l) in
          words_in 0 j |> List.iter (fun t ->
            r.rules <- { target = target_of t; prereqs; recipe } :: r.rules);
          rest, None
      | Neither ->
          if String.trim l <> "" then
            error ("not a rule nor a variable: " ^ l);
          rest, None
(*e: function [[TinyBuildSystem.line]] *)

(*s: function [[TinyBuildSystem.read_lines]] *)
(* Reads the lines of chan, reporting an error with its file and line.
 * An included file is read the same way, if it exists: a generated
 * .depend may not exist yet. *)
let rec read_lines (caps : < Cap.open_in; .. >) (r : reading) (chan : Chan.i)
    : unit =
  let rec go = function
    | [] -> ()
    | (n, l) :: rest ->
        let rest, include_ =
          try line r l rest
          with Error e ->
            error (Chan.origin chan ^ ":" ^ string_of_int n ^ ": " ^ e) in
        include_ |> Option.iter (fun file ->
          if TSys.exists caps file then
            TSys.with_open_in caps (read_lines caps r) file);
        go rest in
  go (lines (In_channel.input_all chan.ic))
(*e: function [[TinyBuildSystem.read_lines]] *)

(*s: function [[TinyBuildSystem.parse]] *)
(* [parse caps fixed chan] returns the Buildfile's rules, in order, and
 * its variables. fixed holds the command line's NAME=value: they are
 * set first and the file cannot change them, as in mk, so tiny-build
 * TINY=tiny- picks the host's tools. *)
let parse (caps : < Cap.open_in; .. >) (fixed : (string * string list) list)
    (chan : Chan.i) : rule list * vars =
  let r = { given = fixed; vars = Hashtbl.create 17; rules = [] } in
  List.iter (fun (k, v) -> Hashtbl.replace r.vars k v) fixed;
  read_lines caps r chan;
  List.rev r.rules, r.vars
(*e: function [[TinyBuildSystem.parse]] *)

(*****************************************************************************)
(* The graph *)
(*****************************************************************************)

(*s: function [[TinyBuildSystem.matches]] *)
(* Does t match name? If so, returns the stem, "" for an exact target. *)
let matches (t : target) (name : string) : string option =
  let around pre suf =
    let n = String.length name and np = String.length pre
    and ns = String.length suf in
    if np + ns <= n && String.sub name 0 np = pre
       && String.sub name (n - ns) ns = suf
    then Some (String.sub name np (n - np - ns)) else None
  in
  match t with
  | Exact s -> if s = name then Some "" else None
  | Pattern (pre, suf) -> around pre suf
  | Amp (pre, suf) ->
      (match around pre suf with
       | Some stem
         when not (String.contains stem '/' || String.contains stem '.') ->
           Some stem
       | _ -> None)
(*e: function [[TinyBuildSystem.matches]] *)

(*s: function [[TinyBuildSystem.subst]] *)
(* replaces the % and & of a prerequisite by the stem *)
let subst (stem : string) (p : string) : string =
  String.concat stem
    (List.map (fun q -> String.concat stem (String.split_on_char '&' q))
       (String.split_on_char '%' p))
(*e: function [[TinyBuildSystem.subst]] *)

(*s: type [[TinyBuildSystem.graphing]] *)
(* What graph() works with: the rules, split into exact and pattern
 * rules, exists, which asks the system whether a file exists (a name
 * becomes an Fpath.t only to call it), and the nodes made so far. *)
type graphing = {
  exact : rule list;
  patterns : rule list;
  exists : Fpath.t -> bool;
  memo : (string, node) Hashtbl.t;
}
(*e: type [[TinyBuildSystem.graphing]] *)

(*s: function [[TinyBuildSystem.along]] *)
(* The pattern rules used on the way to a prerequisite, so that a chain
 * does not apply one twice (%: %.gz would make x.gz.gz...). Only a
 * prerequisite written with % or & carries them. A name given as it is,
 * by an exact rule (a .depend line) or by a pattern ($LIB's), starts
 * afresh, as in GNU make: x.o is made by %.o, then the y.tmi of its
 * .depend line by %.tmi, then y.o by %.o again. *)
let along (r : rule) (used : rule list) (p : string) : rule list =
  if String.contains p '%' || String.contains p '&' then r :: used else []
(*e: function [[TinyBuildSystem.along]] *)

(*s: function [[TinyBuildSystem.applies]] *)
(* Can the pattern rule r, matched with stem, be applied: can all its
 * prerequisites be made? *)
let rec applies (g : graphing) (path : string list) (used : rule list)
    (r : rule) (stem : string) : bool =
  List.for_all (fun p -> makeable g path (along r used p) (subst stem p))
    r.prereqs
(*e: function [[TinyBuildSystem.applies]] *)

(*s: function [[TinyBuildSystem.makeable]] *)
(* Can name be made? Yes if it is a file, the target of an exact rule,
 * or matched by a pattern whose prerequisites can be made. *)
and makeable (g : graphing) (path : string list) (used : rule list)
    (name : string) : bool =
  g.exists (Fpath.v name)
  || List.exists (fun r -> r.target = Exact name) g.exact
  || List.exists (fun r ->
       not (List.memq r used) && not (List.mem name path)
       && match matches r.target name with
          | Some stem -> applies g (name :: path) used r stem
          | None -> false) g.patterns
(*e: function [[TinyBuildSystem.makeable]] *)

(*s: function [[TinyBuildSystem.by_pattern]] *)
(* How name is made when no exact rule has a recipe: by the one pattern
 * rule that matches it and can be applied, which also gives the
 * prerequisites it adds, each with its used rules. With no such rule,
 * name is a source. *)
let by_pattern (g : graphing) (path : string list) (used : rule list)
    (name : string) : make * (string * rule list) list =
  let candidates =
    g.patterns |> List.filter_map (fun r ->
      match matches r.target name with
      | Some stem when not (List.memq r used) && applies g path used r stem ->
          Some (r, stem)
      | _ -> None) in
  match candidates with
  | [] -> Source, []
  | [ (r, stem) ] ->
      (match r.recipe with Some text -> Recipe { text; stem } | None -> Source),
      List.map (fun p -> subst stem p, along r used p) r.prereqs
  | _ -> error ("ambiguous: several patterns make " ^ name)
(*e: function [[TinyBuildSystem.by_pattern]] *)

(*s: function [[TinyBuildSystem.node_of]] *)
(* Makes name's node, or returns the one already made. The rules naming
 * it exactly are merged, and at most one of them may have a recipe. If
 * none has, by_pattern() chooses how it is made. path holds the names
 * on the way to it, to find cycles. *)
let rec node_of (g : graphing) (path : string list) (used : rule list)
    (name : string) : node =
  match Hashtbl.find_opt g.memo name with
  | Some n -> n
  | None ->
      if List.mem name path then
        error ("cycle: " ^ String.concat " -> " (List.rev (name :: path)));
      let mine = List.filter (fun r -> r.target = Exact name) g.exact in
      let prereqs = List.concat_map (fun r -> r.prereqs) mine in
      let make, extra =
        match List.filter_map (fun (r : rule) -> r.recipe) mine with
        | [ text ] -> Recipe { text; stem = "" }, []
        | _ :: _ :: _ -> error ("two recipes for " ^ name)
        | [] -> by_pattern g path used name in
      let path = name :: path in
      let n =
        { name; make;
          deps = List.map (node_of g path []) prereqs
                 @ List.map (fun (p, used) -> node_of g path used p) extra } in
      if make = Source && n.deps = [] && not (g.exists (Fpath.v name)) then
        error ("don't know how to make " ^ name);
      Hashtbl.replace g.memo name n;
      n
(*e: function [[TinyBuildSystem.node_of]] *)

(*s: function [[TinyBuildSystem.graph]] *)
(* Returns the target's node, with the nodes under it. *)
let graph (rules : rule list) (exists : Fpath.t -> bool) (target : string) :
    node =
  let exact, patterns =
    List.partition
      (fun r -> match r.target with Exact _ -> true | _ -> false) rules in
  node_of { exact; patterns; exists; memo = Hashtbl.create 101 } [] [] target
(*e: function [[TinyBuildSystem.graph]] *)

(*s: function [[TinyBuildSystem.order]] *)
(* Returns the nodes under root, each once, prerequisites first: a
 * depth-first search that lists a node after its prerequisites (in
 * post-order), which is a topological order. build() then runs Kahn's
 * loop over this list. *)
let order (root : node) : node list =
  let seen = Hashtbl.create 101 and out = ref [] in
  let rec go n =
    if not (Hashtbl.mem seen n.name) then begin
      Hashtbl.replace seen n.name ();
      List.iter go n.deps;
      out := n :: !out
    end
  in
  go root;
  List.rev !out
(*e: function [[TinyBuildSystem.order]] *)

(*****************************************************************************)
(* The outside world *)
(*****************************************************************************)

(*s: function [[TinyBuildSystem.path_of]] *)
(* A node's name is a string, not an Fpath.t: a name need *not* be a
 * file (all), and the rules match names as text (matches()). It becomes
 * a path only where its file is looked for, and the store's tables of
 * files are keyed by that path. *)
let path_of (n : node) : Fpath.t = Fpath.v n.name
(*e: function [[TinyBuildSystem.path_of]] *)

(*s: function [[TinyBuildSystem.digest_file]] *)
(* A file's digest is the SHA-1 of its bytes. It is computed at most
 * once in a run (store#digested), and not at all when the file's size
 * and date are those .tiny-build recorded with its digest
 * (store#known). This is what git's index does, where make trusts the
 * date alone. A digest is recorded only for a file dated before the
 * second it was read in: a file written again within that second, at
 * the same size, would keep its date but have another digest (git's
 * "racy" files). The file is digested as it is read, 4 KB at a time:
 * read whole, boot.img (8 MB) would make tiny-build, which has 16 MB on
 * tiny-kernel, run out of memory. *)
let digest_file (caps : < Cap.open_in; Cap.readdir; .. >) (s : store)
    (path : Fpath.t) : Sha1.t option =
  match Hashtbl.find_opt s.digested path with
  | Some d -> d
  | None ->
      let d =
        if TSys.exists caps path && not (TSys.is_directory caps path)
        then begin
          let (st : TSys.stat) = TSys.stat caps path
          and date = TSys.mtime caps path in
          let size = st.st_size in
          match Hashtbl.find_opt s.known path with
          | Some (s, t, d) when s = size && t = date -> Some d
          | _ ->
              let now = TSys.time caps in
              (* (read a piece at a time: the file need not fit in the
               * heap) *)
              let b = Bytes.make 4096 ' ' in
              let d =
                TSys.with_open_in caps (fun (c : Chan.i) ->
                    Sha1.reads (fun () ->
                      Bytes.sub_string b 0 (In_channel.input c.ic b 0 4096)))
                  path in
              if date < now then Hashtbl.replace s.known path (size, date, d)
              else Hashtbl.remove s.known path;
              Some d
        end
        else None in
      Hashtbl.replace s.digested path d;
      d
(*e: function [[TinyBuildSystem.digest_file]] *)

(*****************************************************************************)
(* .tiny-build *)
(*****************************************************************************)

(*s: constants [[TinyBuildSystem]] stamp file *)
let stampfile = Fpath.v ".tiny-build"

(* .tiny-build holds magic, then the stamps and known, marshalled. A
 * file without magic gives no stamps, since tiny-ml's Marshal stops on
 * bytes it cannot read. old: a text file, a line per stamp, read back
 * by hand *)
let magic = "tiny-build 2\n"  (* (version 1: digests in hexadecimal) *)
(*e: constants [[TinyBuildSystem]] stamp file *)

(*s: function [[TinyBuildSystem.load]] *)
(* Returns the store of the last build: its stamps and the digests it
 * knew, with none digested yet in this run. *)
let load (caps : < Cap.open_in; .. >) : store =
  let n = String.length magic in
  let s =
    if TSys.exists caps stampfile then TSys.read_file caps stampfile else "" in
  let digested = Hashtbl.create 101 in
  if String.length s >= n && String.sub s 0 n = magic then begin
    let ((stamps, known)
         : (string, Sha1.t) Hashtbl.t * (Fpath.t, int * int * Sha1.t) Hashtbl.t)
      = Marshal.from_string s n in
    { stamps; known; digested }
  end
  else { stamps = Hashtbl.create 101; known = Hashtbl.create 101; digested }
(*e: function [[TinyBuildSystem.load]] *)

(*s: function [[TinyBuildSystem.save]] *)
(* Writes the stamps and the known digests to .tiny-build. It is called
 * after each recipe that ends well, so that a build that is stopped
 * (killed, the machine halted) keeps what it made. *)
let save (caps : < Cap.open_out; .. >) (s : store) : unit =
  TSys.write_file caps stampfile
    (magic ^ Marshal.to_string (s.stamps, s.known) [ Marshal.No_sharing ])
(*e: function [[TinyBuildSystem.save]] *)

(*****************************************************************************)
(* Building *)
(*****************************************************************************)

(*s: constant [[TinyBuildSystem.times]] *)
(* The recipes run, each with its time in milliseconds (-t), across all
 * the targets built, for the report at the end. A global: -t is a side
 * feature, kept out of build()'s signature and the main path. *)
let times : (string * int) list ref = ref []
(*e: constant [[TinyBuildSystem.times]] *)

(*s: type [[TinyBuildSystem.building]] *)
(* What build() works with, which its steps share: the options, the
 * variables, the store (its stamps updated as recipes end), the nodes
 * done with their digests, the recipes running, and the progress. *)
type building = {
  o : options;
  vars : vars;
  (* the Buildfile's variables, which TinyLibSystem.shell() passes to a recipe
   * before the environment's (old: the environment's came first) *)
  env : (string * string list) list;
  store : store;
  digests : (string, Sha1.t) Hashtbl.t;         (* the nodes done *)
  running : (TSys.pid, node * int) Hashtbl.t;   (* its node, its start *)
  said : (string, unit) Hashtbl.t;              (* the recipes printed *)
  mutable ran : int;                            (* how many recipes printed *)
  mutable failed : bool;
}
(*e: type [[TinyBuildSystem.building]] *)

(*s: function [[TinyBuildSystem.stamp]] *)
(* A node's stamp is the SHA-1 of its recipe and its prerequisites'
 * digests. A source's recipe is "", as in .tiny-build's stamps. The
 * recipe has the Buildfile's variables replaced by their values, as -n
 * prints it, so that a changed variable remakes what its recipes make.
 * $target, $prereq and $stem are left as they are, since the node and
 * its prerequisites already say them; the environment's variables are
 * left too, so their changes are not followed. *)
let stamp (b : building) (n : node) : Sha1.t =
  let recipe =
    match n.make with Source -> "" | Recipe r -> expand true b.vars r.text in
  Sha1.string (String.concat "\n" (recipe :: List.map (fun d ->
    d.name ^ " " ^ Sha1.to_hex (Hashtbl.find b.digests d.name)) n.deps))
(*e: function [[TinyBuildSystem.stamp]] *)

(*s: function [[TinyBuildSystem.finish]] *)
(* Marks a node done. Its digest is its file's, or its stamp when it has
 * no file. *)
let finish (caps : < Cap.open_in; Cap.readdir; .. >) (b : building)
    (n : node) : unit =
  Hashtbl.replace b.digests n.name
    (match digest_file caps b.store (path_of n) with
     | Some d -> d
     | None -> stamp b n)
(*e: function [[TinyBuildSystem.finish]] *)

(*s: function [[TinyBuildSystem.decide]] *)
(* Decides a node: either it is done already, or its recipe is started.
 * Returns false when the recipe could not be started because the
 * system's processes are all taken while others run; it is started
 * again once one has ended. Cap.open_out is for TinyLibSystem.shell(), which on
 * tiny-kernel writes the recipe to a file for rc, since an argument
 * holds 64 bytes at most. *)
let decide (caps : < caps; .. >) (b : building) (n : node) : bool =
  match n.make with
  | Source -> finish caps b n; true
  | Recipe _
    when digest_file caps b.store (path_of n) <> None
         && Hashtbl.find_opt b.store.stamps n.name = Some (stamp b n) ->
      finish caps b n; true
  | Recipe r ->
      (* NPROC is this build's -j, under mk's name. A build run by the
       * recipe gets it this way (cd dir && build -j $NPROC), since
       * tiny-kernel has no environment to pass it on. It is not part of
       * the stamp, so that another -j remakes nothing. *)
      let own =
        [ "target", [ n.name ]; "stem", [ r.stem ];
          "prereq", List.map (fun d -> d.name) n.deps;
          "NPROC", [ string_of_int b.o.jobs ] ] in
      let shown = Hashtbl.copy b.vars in
      List.iter (fun (k, v) -> Hashtbl.replace shown k v) own;
      if not (Hashtbl.mem b.said n.name) then begin
        Hashtbl.replace b.said n.name ();
        TSys.print caps (expand true shown r.text ^ "\n");
        b.ran <- b.ran + 1
      end;
      if b.o.dry then begin
        Hashtbl.replace b.digests n.name (Sha1.string ("dry " ^ n.name));
        true
      end
      else
        (* (run by rc -e: tiny-shell on the host, /bin/rc on tiny-kernel;
         * None when no process could run it) *)
        match TSys.shell caps (own @ b.env) r.text with
        | Some pid ->
            Hashtbl.replace b.running pid (n, TSys.millis caps); true
        | None when Hashtbl.length b.running > 0 -> false
        | None ->
            TSys.flush caps;
            TSys.eprint caps
              (Printf.sprintf "tiny-build: %s: no process to run it\n" n.name);
            b.failed <- true;
            true
(*e: function [[TinyBuildSystem.decide]] *)

(*s: function [[TinyBuildSystem.wait]] *)
(* Waits for a recipe to end. If it succeeded, its node is done and its
 * stamp saved; otherwise the build has failed. *)
let wait
    (caps : < Cap.forkew; Cap.open_in; Cap.open_out; Cap.stdout;
              Cap.stderr; .. >)
    (b : building) : unit =
  match TSys.wait_any caps with
  | None -> ()
  | Some (pid, status) ->
  match Hashtbl.find_opt b.running pid with
  | None -> ()
  | Some (n, began) ->
      Hashtbl.remove b.running pid;
      (* (printed at once, so that a build that fails later still shows
       * them) *)
      if b.o.timed then begin
        let ms = TSys.millis caps - began in
        times := (n.name, ms) :: !times;
        TSys.print caps (Printf.sprintf "%8d ms  %s\n" ms n.name)
      end;
      if status = "" then begin
        (* (its file was made again, so its digest is read again) *)
        Hashtbl.remove b.store.digested (path_of n);
        Hashtbl.replace b.store.stamps n.name (stamp b n);
        finish caps b n;
        save caps b.store
      end
      else begin
        TSys.flush caps;
        TSys.eprint caps (Printf.sprintf "tiny-build: %s failed\n" n.name);
        b.failed <- true
      end
(*e: function [[TinyBuildSystem.wait]] *)

(*s: function [[TinyBuildSystem.ready]] *)
(* a node is ready when its prerequisites are all done *)
let ready (b : building) (n : node) : bool =
  List.for_all (fun d -> Hashtbl.mem b.digests d.name) n.deps
(*e: function [[TinyBuildSystem.ready]] *)

(*s: function [[TinyBuildSystem.start_ready]] *)
(* Starts every ready node there is room for, up to -j recipes running
 * and none after a failure. Returns the todo nodes not started. *)
let rec start_ready (caps : < caps; .. >) (b : building) (todo : node list)
    : node list =
  match todo with
  | n :: rest
    when Hashtbl.length b.running < b.o.jobs && not b.failed
         && ready b n ->
      if decide caps b n then start_ready caps b rest else n :: rest
  | n :: rest -> n :: start_ready caps b rest
  | [] -> []
(*e: function [[TinyBuildSystem.start_ready]] *)

(*s: function [[TinyBuildSystem.build]] *)
(* Builds the nodes under root, running up to -j recipes at a time:
 * Kahn's loop, as the .mli explains. Returns false if a recipe
 * failed. *)
let build (caps : < caps; .. >) (o : options) (vars : vars)
    (store : store) (root : node) : bool =
  let b =
    { o; vars; store;
      env = Hashtbl.fold (fun k v acc -> (k, v) :: acc) vars [];
      digests = Hashtbl.create 101; running = Hashtbl.create 7;
      said = Hashtbl.create 7; ran = 0; failed = false } in
  let rec loop todo =
    let todo = start_ready caps b todo in
    if Hashtbl.length b.running > 0 then (wait caps b; loop todo)
    else if todo <> [] && not b.failed && List.exists (ready b) todo then
      loop todo in

  loop (order root);
  if b.ran = 0 && not b.failed then
    TSys.print caps
      (Printf.sprintf "tiny-build: %s is up to date\n" root.name);
  not b.failed
(*e: function [[TinyBuildSystem.build]] *)

(*****************************************************************************)
(* Reporting times (-t) *)
(*****************************************************************************)

(*s: function [[TinyBuildSystem.tenths]] *)
(* a / b with one decimal, as in "2.5": how many ran at once on
 * average *)
let tenths (a : int) (b : int) : string =
  let b = max 1 b in
  Printf.sprintf "%d.%d" (a / b) (a * 10 / b mod 10)
(*e: function [[TinyBuildSystem.tenths]] *)

(*s: function [[TinyBuildSystem.critical]] *)
(* Prints -t's critical path: the chain of recipes, each waiting for the
 * one before it (its prerequisite), whose times add up to the most. No
 * -j makes the build shorter than this chain, and the recipes' total
 * divided by its length is the most that can run at once on average. So
 * it shows what to change in a Buildfile to use more cores: make a
 * recipe on the chain faster, or drop a prerequisite on it that is not
 * needed. A node's finish is its recipe's time added to its latest
 * prerequisite's finish (0 when it ran no recipe); finish returns it
 * with that prerequisite, the chain's next link. *)
let critical (caps : < Cap.stdout; .. >) (roots : node list) : unit =
  let ms = Hashtbl.create 101 in
  List.iter (fun (name, t) -> Hashtbl.replace ms name t) !times;
  let memo = Hashtbl.create 101 in
  let rec finish (n : node) =
    match Hashtbl.find_opt memo n.name with
    | Some x -> x
    | None ->
        let latest, by =
          List.fold_left (fun (t, by) d ->
            let t', _ = finish d in
            if t' > t then (t', Some d) else (t, by)) (0, None) n.deps in
        let own = Hashtbl.find_opt ms n.name ||| 0 in
        let x = (latest + own, by) in
        Hashtbl.replace memo n.name x;
        x
  in
  let rec chain (n : node) acc =
    let acc = match Hashtbl.find_opt ms n.name with
      | Some t -> (n.name, t) :: acc
      | None -> acc in
    match snd (finish n) with Some d -> chain d acc | None -> acc
  in
  List.iter (fun root ->
    let length, _ = finish root in
    let recipes = List.fold_left (fun acc (_, t) -> acc + t) 0 !times in
    TSys.print caps
      (Printf.sprintf
         "%8d ms        the critical path to %s, at most %s at once:\n"
         length root.name (tenths recipes length));
    List.iter (fun (name, t) ->
      TSys.print caps (Printf.sprintf "%8d ms  %s\n" t name)) (chain root []))
    roots
(*e: function [[TinyBuildSystem.critical]] *)

(*s: function [[TinyBuildSystem.report]] *)
(* Prints -t's report at the end: the times by kind of target, its
 * directory and extension (bin/*, ml/*.s, *.o), the rest of the run's
 * time, spent outside recipes, and then the critical path. *)
let report (caps : < Cap.stdout; .. >) (total : int) (roots : node list)
    : unit =
  let kind name =
    let dir = Filename.dirname name and base = Filename.basename name in
    let ext =
      match String.rindex_opt base '.' with
      | Some i -> String.sub base i (String.length base - i)
      | None -> ""
    in
    (if dir = "." then "" else dir ^ "/") ^ "*" ^ ext in
  let by = Hashtbl.create 17 in
  List.iter (fun (name, ms) ->
    let n, t = Hashtbl.find_opt by (kind name) ||| (0, 0) in
    Hashtbl.replace by (kind name) (n + 1, t + ms)) (List.rev !times);
  let rows =
    List.sort (fun (_, (_, a)) (_, (_, b)) -> compare b a)
      (Hashtbl.fold (fun k v acc -> (k, v) :: acc) by [])
  in
  List.iter (fun (k, (n, t)) ->
    TSys.print caps (Printf.sprintf "%8d ms  %4d  %s\n" t n k)) rows;
  let recipes = List.fold_left (fun acc (_, ms) -> acc + ms) 0 !times in
  (* (with -j the recipes overlap, so their total may exceed the run's;
   * then how many ran at once on average is what is worth printing) *)
  if recipes <= total then
    TSys.print caps
      (Printf.sprintf "%8d ms        not a recipe's\n%8d ms        in all\n"
         (total - recipes) total)
  else
    TSys.print caps
      (Printf.sprintf
         "%8d ms        the recipes', %s at once\n%8d ms        in all\n"
         recipes (tenths recipes total) total);
  critical caps roots
(*e: function [[TinyBuildSystem.report]] *)

(*****************************************************************************)
(* Entry point *)
(*****************************************************************************)

(*s: exception [[TinyBuildSystem.Bad]] *)
exception Bad of string
(*e: exception [[TinyBuildSystem.Bad]] *)

(*s: constant [[TinyBuildSystem.defaults]] *)
let defaults : options =
  { file = Fpath.v "Buildfile"; jobs = 1; dry = false; dot = false;
    timed = false; fixed = []; targets = [] }
(*e: constant [[TinyBuildSystem.defaults]] *)

(*s: function [[TinyBuildSystem.options]] *)
(* Returns o with the command line's arguments applied. An unknown
 * option raises Bad (old: Arg.parse_argv, for these four options). *)
let rec options (o : options) (args : string list) : options =
  let bad x =
    raise (Bad ("tiny-build: unknown option '" ^ x ^ "'\n" ^ usage
                ^ "   (-h: how)\n")) in
  match args with
  | "-f" :: f :: rest -> options { o with file = Fpath.v f } rest
  | "-j" :: [%view int_of_string_opt (Some n)] :: rest ->
      options { o with jobs = max 1 n } rest
  | "-j" :: n :: _ -> bad ("-j " ^ n)
  | "-n" :: rest -> options { o with dry = true } rest
  | "-g" :: rest -> options { o with dot = true } rest
  | "-t" :: rest -> options { o with timed = true } rest
  | x :: _ when x <> "" && x.[0] = '-' -> bad x
  | [%s name ^ "=" ^ value] :: rest ->
      options { o with fixed = o.fixed @ [ name, words value ] } rest
  | a :: rest -> options { o with targets = o.targets @ [ a ] } rest
  | [] -> o
(*e: function [[TinyBuildSystem.options]] *)

(*s: function [[TinyBuildSystem.print_graph]] *)
(* Prints the graph under root for dot (-g). *)
let print_graph (caps : < Cap.stdout; .. >) (root : node) : unit =
  TSys.print caps "digraph G {\n";
  order root |> List.iter (fun n ->
    List.iter (fun d ->
      TSys.print caps (Printf.sprintf "  %S -> %S;\n" n.name d.name))
      n.deps);
  TSys.print caps "}\n"
(*e: function [[TinyBuildSystem.print_graph]] *)

(*s: function [[TinyBuildSystem.build_all]] *)
(* Builds the targets in order, or prints their graphs with -g. A
 * target's graph is made only after the targets before it are built:
 * their recipes may create files that graph() checks for when it picks
 * a rule. Stops at the first target that fails and returns false. Also
 * returns the roots of the graphs made, which -t's report walks. *)
let build_all (caps : < caps; .. >) (o : options) (rules : rule list)
    (vars : vars) (store : store) (targets : string list)
    : bool * node list =
  let rec go roots = function
    | [] -> true, List.rev roots
    | t :: ts ->
        let root = graph rules (TSys.exists caps) t in
        let ok =
          if o.dot then (print_graph caps root; true)
          else build caps o vars store root in
        if ok then go (root :: roots) ts else false, List.rev (root :: roots) in
  go [] targets
(*e: function [[TinyBuildSystem.build_all]] *)

(*s: function [[TinyBuildSystem.run]] *)
let run (caps : < caps; .. >) (argv : string array) : Exit.t =
  let began = TSys.millis caps in
  let o : options = options defaults (List.tl (Array.to_list argv)) in
  try
    if not (TSys.exists caps o.file) then
      error ("no " ^ Fpath.to_string o.file);
    let rules, vars = TSys.with_open_in caps (parse caps o.fixed) o.file in
    let targets : string list =
      match o.targets, rules with
      | [], r :: _ -> [ show_target r.target ]
      | [], [] -> error "nothing to build"
      | ts, _ -> ts in
    let store : store = load caps in
    let ok, roots = build_all caps o rules vars store targets in
    if not o.dry then save caps store;
    if o.timed then report caps (TSys.millis caps - began) roots;
    if ok then Exit.OK else Exit.Code 1
  with Error msg -> Exit.Err msg
(*e: function [[TinyBuildSystem.run]] *)

(*s: function [[TinyBuildSystem.main]] *)
(* Handles -h, and prints an unknown option's error instead of raising
 * it. *)
let main (caps : < caps; .. >) (argv : string array) : Exit.t =
  match Array.to_list argv with
  | [ _; ("-h" | "--help") ] -> TSys.print caps help; Exit.OK
  | _ ->
      (try run caps argv
       with Bad m -> TSys.eprint caps m; Exit.Code 2)
(*e: function [[TinyBuildSystem.main]] *)

(*s: toplevel [[TinyBuildSystem]] *)
let () = TSys.main "tiny-build" main
(*e: toplevel [[TinyBuildSystem]] *)
(*e: tiny/TinyBuildSystem.ml *)
