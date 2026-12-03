(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See TinyBuildSystem.mli
 *)
open Common
module TSys = TinyLibSystem

let usage =
  "usage: tiny-build [-f Buildfile] [-j N] [-n] [-g] [-t] [NAME=value ...] [target ...]"

(* -h: the usage, and a Buildfile's five kinds of lines, by example *)
let help = usage ^ {|

The targets out of date remade, by the rules of the Buildfile (-f: another),
N recipes at once (-j; a recipe has it as $NPROC, mk's name, for a build
it runs: cd dir && build -j $NPROC); up to date by content, not time (the
stamps kept in .tiny-build).
-n: the recipes printed, not run;
-g: the graph, for dot;
-t: each recipe's time as it ends, then the times by kind of target (bin/*,
ml/*.s), and what was not a recipe's (the digests, the graph); with -j,
the recipes' sum and how many ran at once on average. Last, the critical
path: the chain of recipes, each its prerequisite's, that takes longest,
which no -j shortens; the recipes on it are what to make faster, or to
need less, for a build to use more cores.
A NAME=value is that variable's value, over the Buildfile's (mk's): tiny-build
TINY=tiny- on the host, where the tools are tiny-ml, tiny-cc..., for a
Buildfile that says ${TINY}ml.

A Buildfile's five kinds of lines, and that is all the syntax:
  # a comment
  OBJS = hello.o world.o          a variable: a list of words
  SRCS = ${OBJS:%.o=%.c}          its words changed by a pattern, in a
                                  variable's or a rule's line (mk's)
  hello: $OBJS                    a rule: targets, then prerequisites
      cc -o $target $prereq       its recipe: the lines that start with a
                                  blank, run by rc -e
  %.o: %.c                        a pattern: % is the stem
      cc -c $stem.c
  lib/&.o: lib/&.c                & a stem with no / or ., one directory's
  <.depend                        an include, if the file exists

tiny-build then makes hello (the first rule's target); a comment added to
world.c recompiles it, and relinks nothing: world.o came out the same.
|}

(*****************************************************************************)
(* Types *)
(*****************************************************************************)

(* a rule's target: a name, or a pattern, the text around its % or its
 * & (mk's: a stem with no / or ., so x.o in one directory, not y/x.o;
 * why both, the .mli's kept:) *)
type target =
  | Exact of string
  | Pattern of string * string | Amp of string * string

type rule = {
  target : target;
  prereqs : string list;
  recipe : string option;
}

type node = {
  name : string;
  deps : node list;
  make : make;
}

(* a node is a source, or made by a recipe (a pattern's, with its stem) *)
and make = Source | Recipe of step
and step = { text : string; stem : string }

(* the Buildfile's variables, each with its words *)
type vars = (string, string list) Hashtbl.t

(* the last build's stamps (.tiny-build's), by node's name: a node, not
 * a file, so the target 'all' has one too *)
type stamps = (string, Sha1.t) Hashtbl.t

let target_of (s : string) : target =
  let around i =
    (String.sub s 0 i, String.sub s (i + 1) (String.length s - i - 1)) in
  match String.index_opt s '%', String.index_opt s '&' with
  | Some i, _ -> let pre, suf = around i in Pattern (pre, suf)
  | None, Some i -> let pre, suf = around i in Amp (pre, suf)
  | None, None -> Exact s

let show_target = function
  | Exact s -> s
  | Pattern (pre, suf) -> pre ^ "%" ^ suf
  | Amp (pre, suf) -> pre ^ "&" ^ suf


type caps =
  < Cap.forkew; Cap.env; Cap.open_in; Cap.open_out;
    Cap.readdir; Cap.clock; Cap.stdout; Cap.stderr >

(* the command line's (usage) *)
type options = {
  file : Fpath.t;                       (* -f, the Buildfile *)
  jobs : int;                           (* -j, at least 1 *)
  dry : bool;                           (* -n *)
  dot : bool;                           (* -g *)
  timed : bool;                         (* -t *)
  fixed : (string * string list) list;  (* the NAME=value, in order *)
  targets : string list;                (* none: the first rule's *)
}

(*****************************************************************************)
(* Reading a Buildfile *)
(*****************************************************************************)

let words (s : string) : string list =
  String.split_on_char ' ' (String.map (fun c -> if c = '\t' then ' ' else c) s)
  |> List.filter (( <> ) "")

(* [subst_word from to w]: mk's ${X:from=to} on a word: from's % matches any
 * part of w, the stem, which to's % gives back (TinyLibCore/%.tmi
 * from Stdlib); a word that does not match stays as it is *)
let subst_word (from : string) (to_ : string) (w : string) : string =
  match String.index_opt from '%' with
  | None -> error ("${...:" ^ from ^ "=...}: no % in the pattern")
  | Some k ->
      let pre = String.sub from 0 k
      and post = String.sub from (k + 1) (String.length from - k - 1) in
      let n = String.length w and lp = String.length pre
      and ls = String.length post in
      if n >= lp + ls && String.sub w 0 lp = pre
         && String.sub w (n - ls) ls = post
      then
        let stem = String.sub w lp (n - lp - ls) in
        String.concat stem (String.split_on_char '%' to_)
      else w

(* a variable's use in a line, at a $: $X, ${X}, or ${X:from=to} with its
 * substitution; next is the index after it *)
type use = { var : string; subst : (string * string) option; next : int }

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
        (* (what is between the name and the brace: "" or :from=to) *)
        let rest = String.sub s j (c - j) in
        let subst =
          match String.index_opt rest '=' with
          | _ when rest = "" -> None
          | Some e when rest.[0] = ':' ->
              Some (String.sub rest 1 (e - 1),
                    String.sub rest (e + 1) (String.length rest - e - 1))
          | _ -> error ("${" ^ name ^ rest ^ "}: not ${X} nor ${X:from=to}") in
        { var = name; subst; next = c + 1 }
  end
  else
    let j = name_end (i + 1) in
    { var = String.sub s (i + 1) (j - i - 1); subst = None; next = j }

(* $X and ${X}, by the value of X, and ${X:from=to}, X's words each
 * changed by the pattern (subst_word), in a variable's line or a rule's;
 * an unknown X is an error, or, when printing a recipe (keep), left for
 * the shell, as a substitution is *)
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
           (* (in a recipe, printed as the shell will run it: as in mk, a
            * substitution is a rule's or a variable's, not a recipe's) *)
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

(* the text's lines, each with its number from 1; a backslash at a
 * line's end joins the next to it, as ocamldep breaks its long ones,
 * and the line joined has the first one's number *)
let lines (text : string) : (int * string) list =
  let ends_continued l = l <> "" && l.[String.length l - 1] = '\\' in
  (* a line and those it continues: the line joined, how many *)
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

(* a recipe's line starts with a blank *)
let is_recipe (l : string) : bool = l <> "" && (l.[0] = '\t' || l.[0] = ' ')

(* a line without its comment *)
let strip (l : string) : string =
  match String.index_opt l '#' with Some i -> String.sub l 0 i | None -> l

(* the first c of a line outside a ${...}, whose ${X:from=to} has both
 * = and : *)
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

(* where a line splits: at its = (a variable's) or its : (a rule's),
 * whichever comes first *)
type split = Var_at of int | Rule_at of int | Neither

let split_of (l : string) : split =
  match outside '=' l, outside ':' l with
  | Some i, Some j when i < j -> Var_at i
  | Some i, None -> Var_at i
  | _, Some j -> Rule_at j
  | None, None -> Neither

(* the recipe at the head of the lines, its lines trimmed (None: no
 * recipe), and the lines after it *)
let recipe_of (ls : (int * string) list)
    : string option * (int * string) list =
  let rec go acc = function
    | (_, r) :: rs when is_recipe r -> go (String.trim r :: acc) rs
    | rs -> String.concat "\n" (List.rev acc), rs in
  let body, rest = go [] ls in
  (if body = "" then None else Some body), rest

(* A Buildfile's reading so far: the command line's variables, which
 * the file's do not change, the variables, the rules (last first) *)
type reading = {
  given : (string * string list) list;
  vars : vars;
  mutable rules : rule list;
}

(* [line r l rest] reads the line l, rest the lines after it: the lines
 * left to read (a rule's recipe taken), and the file to include if l is
 * <file *)
let line (r : reading) (l : string) (rest : (int * string) list)
    : (int * string) list * Fpath.t option =
  match l with
  | _ when is_recipe l -> error ("a recipe line with no rule: " ^ l)
  | _ when String.length l > 1 && l.[0] = '<' ->
      let file = String.trim (expand false r.vars (String_.drop_prefix l 1)) in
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

(* the lines of the file read, each error said at its file and line; an
 * included file read the same way, if it exists (a generated .depend
 * may not yet) *)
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

(* [parse caps fixed chan]: the rules of the Buildfile, in order, and
 * its variables; fixed, the command line's NAME=value, set first, over
 * the file's, as mk's: tiny-build TINY=tiny- for the host's tools *)
let parse (caps : < Cap.open_in; .. >) (fixed : (string * string list) list)
    (chan : Chan.i) : rule list * vars =
  let r = { given = fixed; vars = Hashtbl.create 17; rules = [] } in
  List.iter (fun (k, v) -> Hashtbl.replace r.vars k v) fixed;
  read_lines caps r chan;
  List.rev r.rules, r.vars

(*****************************************************************************)
(* The graph *)
(*****************************************************************************)

(* does a target match name? the stem if so, "" for an exact one *)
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
       | Some stem when not (String.contains stem '/' || String.contains stem '.') ->
           Some stem
       | _ -> None)

(* a prerequisite's % and & made the stem *)
let subst stem (p : string) =
  String.concat stem
    (List.map (fun q -> String.concat stem (String.split_on_char '&' q))
       (String.split_on_char '%' p))

(* From a target to its node: the rules naming it exactly, merged (at
 * most one with a recipe); if none has a recipe, the one pattern rule
 * whose prerequisites can all be made. exists asks the system whether a
 * file is at a name's path: the name made an Fpath.t there. *)
let graph (rules : rule list) (exists : Fpath.t -> bool) (target : string) :
    node =
  let memo = Hashtbl.create 101 in
  let exact, patterns =
    List.partition
      (fun r -> match r.target with Exact _ -> true | _ -> false) rules
  in
  (* the patterns used on the way to a pattern's prerequisite: only one
   * with % carries them (a %: %.gz would make x.gz.gz...); a name given
   * as it is, by an exact rule (a .depend's line) or by a pattern
   * ($LIB's), starts afresh, as GNU make's: x.o by %.o, then y.tmi of
   * its .depend line by %.tmi, then y.o by %.o again *)
  let along r used p =
    if String.contains p '%' || String.contains p '&' then r :: used else [] in
  let rec node path used name =
    match Hashtbl.find_opt memo name with
    | Some n -> n
    | None ->
        if List.mem name path then
          error ("cycle: " ^ String.concat " -> " (List.rev (name :: path)));
        let mine = List.filter (fun r -> r.target = Exact name) exact in
        let prereqs = List.concat_map (fun r -> r.prereqs) mine in
        let make, extra =
          match List.filter_map (fun (r : rule) -> r.recipe) mine with
          | [ text ] -> Recipe { text; stem = "" }, []
          | _ :: _ :: _ -> error ("two recipes for " ^ name)
          | [] ->
              let candidates =
                patterns |> List.filter_map (fun r ->
                  if List.memq r used then None
                  else match matches r.target name with
                    | Some stem
                      when List.for_all
                             (fun p ->
                               makeable path (along r used p) (subst stem p))
                             r.prereqs
                      -> Some (r, stem)
                    | _ -> None)
              in
              (match candidates with
               | [] -> Source, []
               | [ (r, stem) ] ->
                   let make =
                     match r.recipe with
                     | Some text -> Recipe { text; stem }
                     | None -> Source
                   in
                   make,
                   List.map (fun p -> subst stem p, along r used p) r.prereqs
               | _ -> error ("ambiguous: several patterns make " ^ name))
        in
        let n =
          { name; make;
            deps =
              List.map (node (name :: path) []) prereqs
              @ List.map (fun (p, used) -> node (name :: path) used p) extra }
        in
        if make = Source && n.deps = [] && not (exists (Fpath.v name)) then
          error ("don't know how to make " ^ name);
        Hashtbl.replace memo name n;
        n
  (* can this name be made: a file, or a target of some rule? *)
  and makeable path used name =
    exists (Fpath.v name) || List.exists (fun r -> r.target = Exact name) exact
    || List.exists (fun r ->
         not (List.memq r used) && not (List.mem name path)
         && match matches r.target name with
            | Some stem ->
                List.for_all
                  (fun p ->
                    makeable (name :: path) (along r used p) (subst stem p))
                  r.prereqs
            | None -> false) patterns
  in
  node [] [] target

(* the nodes under [root], each once, prerequisites first *)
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

(*****************************************************************************)
(* The outside world *)
(*****************************************************************************)

(* (a target's name is text, matched by the rules and the digests'
 * key: a path at this section's door) *)
let read_file caps file =
  let path = Fpath.v file in
  if TSys.exists caps path then Some (TSys.read_file caps path) else None

(* A file's digest, the SHA-1 of its bytes, read once in a run
 * (file_digests), and not at all when its size and date are the ones
 * .tiny-build recorded with its digest (known): git's index, where make
 * trusts the date alone. A digest is recorded only for a file dated
 * before the second it was read in: one written again within that
 * second, at the same size, would have the same date and another
 * digest (git's "racy" files). The file is digested as it is read, 4
 * KB at a time: read whole, boot.img (8 MB) would put tiny-kernel's
 * tiny-build, in 16, out of memory.
 *
 * The tables are keyed by a node's name, a string and not an Fpath.t,
 * and digest_file takes one too: a name need *not* be a file (all, whose
 * digest is None), and the rules match names as text (matches). An
 * Fpath.t is made only where TinyLibSystem is called.
 *)
let file_digests : (string, Sha1.t option) Hashtbl.t = Hashtbl.create 101
let known : (string, int * int * Sha1.t) Hashtbl.t = Hashtbl.create 101

let digest_file (caps : < Cap.open_in; Cap.readdir; .. >) (file : string) :
    Sha1.t option =
  match Hashtbl.find_opt file_digests file with
  | Some d -> d
  | None ->
      let path = Fpath.v file in
      let d =
        if TSys.exists caps path && not (TSys.is_directory caps path)
        then begin
          let (st : TSys.stat) = TSys.stat caps path
          and date = TSys.mtime caps path in
          let size = st.st_size in
          match Hashtbl.find_opt known file with
          | Some (s, t, d) when s = size && t = date -> Some d
          | _ ->
              let now = TSys.time caps in
              (* (a piece at a time: a file need not fit in the heap) *)
              let b = Bytes.make 4096 ' ' in
              let d =
                TSys.with_open_in caps (fun (c : Chan.i) ->
                    Sha1.reads (fun () ->
                      Bytes.sub_string b 0 (In_channel.input c.ic b 0 4096)))
                  path in
              if date < now then Hashtbl.replace known file (size, date, d)
              else Hashtbl.remove known file;
              Some d
        end
        else None in
      Hashtbl.replace file_digests file d;
      d

(* a recipe run by rc -e, the host's tiny-shell or tiny-kernel's /bin/rc
 * (TSys.shell); its pid, None when no process could run it *)
let start (caps : < Cap.fork; Cap.exec; Cap.env; Cap.open_out; .. >)
    (vars : (string * string list) list) (recipe : string)
    : TSys.pid option =
  TSys.shell caps vars recipe

(*****************************************************************************)
(* .tiny-build *)
(*****************************************************************************)

let stampfile = ".tiny-build"

(* .tiny-build: magic, then the stamps and known, marshalled; without
 * magic, no stamps (tiny-ml's Marshal stops on bytes it cannot read).
 * old: text, a line each, read back by hand *)
let magic = "tiny-build 2\n"  (* (1: the digests in hexadecimal) *)

(* the stamps of the last build, the digests it knew put back in known *)
let load (caps : < Cap.open_in; .. >) : stamps =
  let n = String.length magic in
  match read_file caps stampfile with
  | Some s when String.length s >= n && String.sub s 0 n = magic ->
      (* (their types load's and known's) *)
      let stamps, digests = Marshal.from_string s n in
      Hashtbl.iter (Hashtbl.replace known) digests;
      stamps
  | _ -> Hashtbl.create 101

(* the stamps and the digests known, written to .tiny-build: after each
 * recipe that ends well, so that a build stopped (killed, the machine
 * halted) keeps what it made *)
let save (caps : < Cap.open_out; .. >) (stamps : stamps) =
  TSys.write_file caps (Fpath.v stampfile)
    (magic ^ Marshal.to_string (stamps, known) [ Marshal.No_sharing ])

(*****************************************************************************)
(* Extra features *)
(*****************************************************************************)

(* the recipes run, each with its time in milliseconds (-t) *)
let times : (string * int) list ref = ref []

(*****************************************************************************)
(* Building *)
(*****************************************************************************)

(* A build's state, what its steps share: the options, the variables,
 * the stamps (.tiny-build's, updated as recipes end), the nodes done
 * with their digest, the recipes running, and how it goes *)
type state = {
  o : options;
  vars : vars;
  (* the Buildfile's variables, then the environment's (TSys.shell's;
   * old: the environment's first) *)
  env : (string * string list) list;
  stamps : stamps;
  digests : (string, Sha1.t) Hashtbl.t;         (* the nodes done *)
  running : (TSys.pid, node * int) Hashtbl.t;   (* a node, its start *)
  said : (string, unit) Hashtbl.t;              (* the recipes printed *)
  mutable ran : int;                            (* how many printed *)
  mutable failed : bool;
}

(* a node's stamp: its recipe and its prerequisites' digests. A source's
 * recipe is "", as .tiny-build's stamps have it; a recipe with the
 * Buildfile's variables by their values, as -n prints it, so that a
 * changed variable remakes what its recipes make ($target, $prereq and
 * $stem left, which the node and its prerequisites say; the
 * environment's left too, not followed) *)
let stamp (st : state) (n : node) : Sha1.t =
  let recipe =
    match n.make with Source -> "" | Recipe r -> expand true st.vars r.text in
  Sha1.string (String.concat "\n" (recipe :: List.map (fun d ->
    d.name ^ " " ^ Sha1.to_hex (Hashtbl.find st.digests d.name)) n.deps))

(* a node is done: its digest is its file's, or, without one, its stamp *)
let finish (caps : < Cap.open_in; Cap.readdir; .. >) (st : state)
    (n : node) : unit =
  Hashtbl.replace st.digests n.name
    (match digest_file caps n.name with Some d -> d | None -> stamp st n)

(* a node decided: done, or its recipe started; false when its recipe
 * could not be, the system's processes all taken, while others run: it
 * is started again when one has ended (Cap.open_out: TSys.shell's,
 * which on tiny-kernel writes the recipe to a file for rc, an argument
 * having 64 bytes at most) *)
let decide (caps : < caps; .. >) (st : state) (n : node) : bool =
  match n.make with
  | Source -> finish caps st n; true
  | Recipe _
    when digest_file caps n.name <> None
         && Hashtbl.find_opt st.stamps n.name = Some (stamp st n) ->
      finish caps st n; true
  | Recipe r ->
      (* NPROC, this build's -j, mk's name: a build in the recipe is
       * given it (cd dir && build -j $NPROC), since tiny-kernel has no
       * environment to pass it on; not in the stamp, so that another -j
       * remakes nothing *)
      let own =
        [ "target", [ n.name ]; "stem", [ r.stem ];
          "prereq", List.map (fun d -> d.name) n.deps;
          "NPROC", [ string_of_int st.o.jobs ] ] in
      let shown = Hashtbl.copy st.vars in
      List.iter (fun (k, v) -> Hashtbl.replace shown k v) own;
      if not (Hashtbl.mem st.said n.name) then begin
        Hashtbl.replace st.said n.name ();
        TSys.print caps (expand true shown r.text ^ "\n");
        st.ran <- st.ran + 1
      end;
      if st.o.dry then begin
        Hashtbl.replace st.digests n.name (Sha1.string ("dry " ^ n.name));
        true
      end
      else
        match start caps (own @ st.env) r.text with
        | Some pid ->
            Hashtbl.replace st.running pid (n, TSys.millis caps); true
        | None when Hashtbl.length st.running > 0 -> false
        | None ->
            TSys.flush caps;
            TSys.eprint caps
              (Printf.sprintf "tiny-build: %s: no process to run it\n" n.name);
            st.failed <- true;
            true

(* a recipe ended: its node done, its stamp saved, or the build failed *)
let wait
    (caps : < Cap.forkew; Cap.open_in; Cap.open_out; Cap.stdout;
              Cap.stderr; .. >)
    (st : state) : unit =
  match TSys.wait_any caps with
  | None -> ()
  | Some (pid, status) ->
  match Hashtbl.find_opt st.running pid with
  | None -> ()
  | Some (n, began) ->
      Hashtbl.remove st.running pid;
      (* (said at once: a build that fails later keeps them) *)
      if st.o.timed then begin
        let ms = TSys.millis caps - began in
        times := (n.name, ms) :: !times;
        TSys.print caps (Printf.sprintf "%8d ms  %s\n" ms n.name)
      end;
      if status = "" then begin
        (* (its file made again: its digest too) *)
        Hashtbl.remove file_digests n.name;
        Hashtbl.replace st.stamps n.name (stamp st n);
        finish caps st n;
        save caps st.stamps
      end
      else begin
        TSys.flush caps;
        TSys.eprint caps (Printf.sprintf "tiny-build: %s failed\n" n.name);
        st.failed <- true
      end

(* the nodes under root built, up to jobs recipes at a time: Kahn's
 * loop, as the .mli says; false if a recipe failed *)
let build (caps : < caps; .. >) (o : options) (vars : vars)
    (stamps : stamps) (root : node) : bool =
  let st =
    { o; vars; stamps;
      env = Hashtbl.fold (fun k v acc -> (k, v) :: acc) vars [];
      digests = Hashtbl.create 101; running = Hashtbl.create 7;
      said = Hashtbl.create 7; ran = 0; failed = false } in
  let ready n = List.for_all (fun d -> Hashtbl.mem st.digests d.name) n.deps in
  (* the todo nodes not started, after starting every ready one there is
   * room for *)
  let rec start_ready = function
    | n :: rest
      when Hashtbl.length st.running < o.jobs && not st.failed && ready n ->
        if decide caps st n then start_ready rest else n :: rest
    | n :: rest -> n :: start_ready rest
    | [] -> [] in
  let rec loop todo =
    let todo = start_ready todo in
    if Hashtbl.length st.running > 0 then (wait caps st; loop todo)
    else if todo <> [] && not st.failed && List.exists ready todo then
      loop todo in
  loop (order root);
  if st.ran = 0 && not st.failed then
    TSys.print caps
      (Printf.sprintf "tiny-build: %s is up to date\n" root.name);
  not st.failed

(*****************************************************************************)
(* Reporting times (-t) *)
(*****************************************************************************)

(* -t's critical path: the chain of recipes, each waiting for the one
 * before it (its prerequisite), whose times add up to the most. No -j
 * makes the build shorter than this chain, and the recipes' sum divided
 * by it is the most that can run at once on average. So it says what to
 * change in a Buildfile to use more cores: a recipe on the chain made
 * faster, or a prerequisite on it that is not needed, dropped. A node's
 * finish is its recipe's time after its latest prerequisite's finish
 * (0 when it ran no recipe), with that prerequisite, the chain's next. *)
let critical caps (roots : node list) =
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
        let own = match Hashtbl.find_opt ms n.name with Some t -> t | None -> 0 in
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
      (Printf.sprintf "%8d ms        the critical path to %s, at most %d.%d at once:\n"
         length root.name (recipes / max 1 length)
         (recipes * 10 / max 1 length mod 10));
    List.iter (fun (name, t) ->
      TSys.print caps (Printf.sprintf "%8d ms  %s\n" t name)) (chain root []))
    roots

(* -t, at the end: the times by kind of target: its
 * directory and its extension (bin/*, ml/*.s, *.o), and the rest of the
 * run's, which was no recipe's; then the critical path *)
let report caps total roots =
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
    let n, t =
      match Hashtbl.find_opt by (kind name) with Some x -> x | None -> 0, 0
    in
    Hashtbl.replace by (kind name) (n + 1, t + ms)) (List.rev !times);
  let rows =
    List.sort (fun (_, (_, a)) (_, (_, b)) -> compare b a)
      (Hashtbl.fold (fun k v acc -> (k, v) :: acc) by [])
  in
  List.iter (fun (k, (n, t)) ->
    TSys.print caps (Printf.sprintf "%8d ms  %4d  %s\n" t n k)) rows;
  let recipes = List.fold_left (fun acc (_, ms) -> acc + ms) 0 !times in
  (* (with -j the recipes overlap: their sum may pass the whole's, and
   * how many ran at once on average is what is worth saying) *)
  if recipes <= total then
    TSys.print caps
      (Printf.sprintf "%8d ms        not a recipe's\n%8d ms        in all\n"
         (total - recipes) total)
  else
    TSys.print caps
      (Printf.sprintf
         "%8d ms        the recipes', %d.%d at once\n%8d ms        in all\n"
         recipes (recipes / max 1 total) (recipes * 10 / max 1 total mod 10)
         total);
  critical caps roots

(*****************************************************************************)
(* Entry point *)
(*****************************************************************************)

exception Bad of string

let defaults : options =
  { file = Fpath.v "Buildfile"; jobs = 1; dry = false; dot = false; timed = false;
    fixed = []; targets = [] }

(* the options of the command line's arguments, over o's; an unknown
 * option raises Bad (old: Arg.parse_argv, for these four options) *)
let rec options (o : options) (args : string list) : options =
  let bad x =
    raise (Bad ("tiny-build: unknown option '" ^ x ^ "'\n" ^ usage
                ^ "   (-h: how)\n")) in
  match args with
  | "-f" :: f :: rest -> options { o with file = Fpath.v f } rest
  | "-j" :: n :: rest ->
      (match int_of_string_opt n with
       | Some n -> options { o with jobs = max 1 n } rest
       | None -> bad ("-j " ^ n))
  | "-n" :: rest -> options { o with dry = true } rest
  | "-g" :: rest -> options { o with dot = true } rest
  | "-t" :: rest -> options { o with timed = true } rest
  | x :: _ when x <> "" && x.[0] = '-' -> bad x
  | a :: rest when String.contains a '=' ->
      let i = String.index a '=' in
      let value = String.sub a (i + 1) (String.length a - i - 1) in
      options { o with fixed = o.fixed @ [ String.sub a 0 i, words value ] }
        rest
  | t :: rest -> options { o with targets = o.targets @ [ t ] } rest
  | [] -> o

(* the graph under root, for dot (-g) *)
let print_graph (caps : < Cap.stdout; .. >) (root : node) : unit =
  TSys.print caps "digraph G {\n";
  order root |> List.iter (fun n ->
    List.iter (fun d ->
      TSys.print caps (Printf.sprintf "  %S -> %S;\n" n.name d.name))
      n.deps);
  TSys.print caps "}\n"

(* each target built (or its graph printed, -g), its graph made once
 * the ones before it are built, since their recipes may make the files
 * it looks for; false at the first that fails. The roots made, for -t *)
let build_all (caps : < caps; .. >) (o : options) (rules : rule list)
    (vars : vars) (stamps : stamps) (targets : string list)
    : bool * node list =
  let rec go roots = function
    | [] -> true, List.rev roots
    | t :: ts ->
        let root = graph rules (TSys.exists caps) t in
        let ok =
          if o.dot then (print_graph caps root; true)
          else build caps o vars stamps root in
        if ok then go (root :: roots) ts else false, List.rev (root :: roots) in
  go [] targets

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
    let stamps : stamps = load caps in
    let ok, roots = build_all caps o rules vars stamps targets in
    if not o.dry then save caps stamps;
    if o.timed then report caps (TSys.millis caps - began) roots;
    if ok then Exit.OK else Exit.Code 1
  with Error msg -> Exit.Err msg

(* -h, and an unknown option said, not raised *)
let main (caps : < caps; .. >) (argv : string array) : Exit.t =
  match Array.to_list argv with
  | [ _; ("-h" | "--help") ] -> TSys.print caps help; Exit.OK
  | _ ->
      (try run caps argv
       with Bad m -> TSys.eprint caps m; Exit.Code 2)

let () = TSys.main "tiny-build" main
