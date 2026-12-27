(*s: tiny/TinyVCS.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * testing:
 * tests/TinyVCS_test.sh, check the laws: switching to a
 * commit restores its tree exactly; merging disjoint changes is
 * symmetric and keeps both; undo restores the branches; a clone has the
 * same log. They also check diff against GNU patch (applying the diff
 * gives back the new file).
 *)
open Common
module TSys = TinyLibSystem
open Fpath_.Operators

(*s: constant [[TinyVCS.help]] *)
(* The help that -h prints: the commands by example. *)
let help = {|usage: tiny-vcs CMD [args], in a directory with .tvcs, or below it

It keeps git's ideas and takes the roads after git: there is no staging
area (every file is tracked, except dotfiles and what .tvcsignore lists),
every command can be undone, and a merge commits its conflicts.

  tiny-vcs init; echo hello > a.txt
  tiny-vcs status                    A a.txt
  tiny-vcs commit -m first           master: d1c4126e...
  tiny-vcs branch feature; tiny-vcs switch feature
  echo more >> a.txt; tiny-vcs diff  +more, unified
  tiny-vcs commit -m second; tiny-vcs log
  tiny-vcs switch master; tiny-vcs merge feature
  tiny-vcs ops; tiny-vcs undo        the operations; the last one undone
  tiny-vcs show a.txt                a file as committed
  tiny-vcs clone ../repo copy; tiny-vcs pull ../repo; tiny-vcs push ../repo
|}
(*e: constant [[TinyVCS.help]] *)

(*s: constant [[TinyVCS.usage]] *)
let usage =
  "usage: tiny-vcs init|status|diff|commit -m msg|log|branch [b]\n"
  ^ "  |switch b|merge b|ops|undo|clone src dst|pull src|push dst\n"
  ^ "  |show path"
(*e: constant [[TinyVCS.usage]] *)

(*****************************************************************************)
(* Object types *)
(*****************************************************************************)

(*s: type [[TinyVCS.hash]] *)
(* An object's name is the SHA-1 of its text, written as 40 hex digits
 * in objects, in the store, in head and in what is printed. *)
type hash = Sha1.t
(*e: type [[TinyVCS.hash]] *)
(*s: function [[TinyVCS.hex]] *)
let hex = Sha1.to_hex
(*e: function [[TinyVCS.hex]] *)

(*s: type [[TinyVCS.conflict]] *)
(* A file that a merge left in conflict: its text with the markers, and
 * its three versions, None where the file did not exist. *)
type conflict = {
  text : hash;
  base : hash option;
  ours : hash option;
  theirs : hash option;
}
(*e: type [[TinyVCS.conflict]] *)

(*s: type [[TinyVCS.entry]] *)
type entry =
  | File of hash
  | Exec of hash
  | Dir of hash
  | Conflict of conflict
(*e: type [[TinyVCS.entry]] *)

(*s: type [[TinyVCS.tree]] *)
(* A directory: its entries by name, sorted. *)
type tree = (string * entry) list
(*e: type [[TinyVCS.tree]] *)

(*s: type [[TinyVCS.branch]] *)
type branch = string
(*e: type [[TinyVCS.branch]] *)

(*s: type [[TinyVCS.commit]] *)
type commit = {
  tree : hash;
  parents : hash list;
  date : TSys.seconds;
  author : string;
  msg : string;
}
(*e: type [[TinyVCS.commit]] *)

(*s: type [[TinyVCS.op]] *)
type op = {
  prev : hash option;
  odate : TSys.seconds;
  what : string;
  current : branch;
  branches : (branch * hash) list;
}
(*e: type [[TinyVCS.op]] *)

(*s: type [[TinyVCS.obj]] *)
type obj =
  | Blob of string
  | Tree of tree
  | Commit of commit
  | Op of op
(*e: type [[TinyVCS.obj]] *)

(*****************************************************************************)
(* Object IO *)
(*****************************************************************************)

(*s: function [[TinyVCS.encode]] *)
let encode = function
  | Blob s -> "blob\n" ^ s
  | Tree es ->
      let opt = function Some h -> hex h | None -> "-" in
      "tree\n" ^ String.concat "" (List.map (fun (name, e) ->
        (match e with
         | File h -> "f " ^ hex h | Exec h -> "x " ^ hex h
         | Dir h -> "d " ^ hex h
         | Conflict c ->
             "c " ^ hex c.text ^ " " ^ opt c.base ^ " " ^ opt c.ours ^ " "
             ^ opt c.theirs)
        ^ " " ^ name ^ "\n") es)
  | Commit c ->
      Printf.sprintf "commit\ntree %s\n%sdate %d\nauthor %s\n\n%s" (hex c.tree)
        (String.concat ""
           (List.map (fun p -> Printf.sprintf "parent %s\n" (hex p)) c.parents))
        c.date c.author c.msg
  | Op o ->
      Printf.sprintf "op\n%sdate %d\nwhat %s\ncurrent %s\n"
        (match o.prev with Some p -> "prev " ^ hex p ^ "\n" | None -> "")
        o.odate o.what o.current
      ^ String.concat ""
          (List.map (fun (b, h) -> Printf.sprintf "branch %s %s\n" (hex h) b)
             o.branches)
(*e: function [[TinyVCS.encode]] *)

(*s: function [[TinyVCS.headers]] *)
(* The "key value" lines of s up to a blank line, and the rest of s. *)
let headers s =
  let lines, rest = match s with [%s h ^ "\n\n" ^ r] -> h, r | _ -> s, "" in
  List.map (function [%s k ^ " " ^ v] -> k, v | l -> l, "")
    (String.split_on_char '\n' lines), rest
(*e: function [[TinyVCS.headers]] *)

(*s: function [[TinyVCS.decode]] *)
let decode s =
  let kind, body =
    match s with [%s k ^ "\n" ^ b] -> k, b | _ -> error "bad object" in
  let all k hs =
    List.filter_map (fun (k', v) -> if k = k' then Some v else None) hs
  in
  let one k hs =
    match all k hs with v :: _ -> v | [] -> error ("bad object: no " ^ k)
  in
  match kind with
  | "blob" -> Blob body
  | "tree" ->
      let entry l =
        match l with
        | [%s "c " ^ t ^ " " ^ b ^ " " ^ o ^ " " ^ th ^ " " ^ name] ->
            let opt = function "-" -> None | h -> Some (Sha1.of_hex h) in
            name,
            Conflict { text = Sha1.of_hex t; base = opt b; ours = opt o;
                       theirs = opt th }
        | [%s k ^ " " ^ h ^ " " ^ name] ->
            let h = Sha1.of_hex h in
            name,
            (match k with
             | "f" -> File h
             | "x" -> Exec h
             | "d" -> Dir h
             | _ -> error "bad tree")
        | _ -> error "bad tree" in
      Tree (List.map entry
              (List.filter (( <> ) "") (String.split_on_char '\n' body)))
  | "commit" ->
      let hs, msg = headers body in
      Commit { tree = Sha1.of_hex (one "tree" hs);
               parents = List.map Sha1.of_hex (all "parent" hs);
               date = int_of_string (one "date" hs); author = one "author" hs;
               msg }
  | "op" ->
      let hs, _ = headers (body ^ "\n") in
      Op { prev = (match all "prev" hs with
                   | p :: _ -> Some (Sha1.of_hex p) | [] -> None);
           odate = int_of_string (one "date" hs);
           what = one "what" hs; current = one "current" hs;
           branches = List.map (function
             | [%s hex ^ " " ^ name] -> name, Sha1.of_hex hex
             | _ -> error "bad op") (all "branch" hs) }
  | k -> error ("bad object kind " ^ k)
(*e: function [[TinyVCS.decode]] *)

(*****************************************************************************)
(* The store: one append-only file, and head *)
(*****************************************************************************)

(* .tvcs/objects holds each object once, as "HASH LENGTH\n" and that
 * many bytes, its text. load() reads it whole into an index. It is not
 * compressed: Zlib would be 300 lines more for tiny-ml to compile and
 * tiny-kernel to load. *)

type caps = [%mli]

(*s: type [[TinyVCS.repo]] *)
type repo = {
  caps : caps;
  root : Fpath.t;
  index : (hash, string) Hashtbl.t;
  (* The objects that a command has made (put()) or copied from another
   * repository (copy(), for push and pull) and that are not yet in
   * .tvcs/objects, the last one first. They are already in index, so
   * the command can read them back. save() appends them to the file in
   * the order they were made and then empties the list, so the file
   * only ever grows and each object is written once. An object that is
   * already in index is never added here. *)
  mutable fresh : (hash * string) list;
}
(*e: type [[TinyVCS.repo]] *)

(*s: function [[TinyVCS.dir]] *)
let dir r = r.root / ".tvcs"
(*e: function [[TinyVCS.dir]] *)
(*s: function [[TinyVCS.path]] *)
let path r f = dir r / f
(*e: function [[TinyVCS.path]] *)

(*s: function [[TinyVCS.load]] *)
let load (caps : < caps; .. >) (root : Fpath.t) : repo =
  let r =
    { caps = (caps :> caps); root; index = Hashtbl.create 1024; fresh = [] }
  in
  let s = try TSys.read_file caps (path r "objects") with Failure _ -> "" in
  let rec go pos =
    if pos < String.length s then
      let nl = String.index_from s pos '\n' in
      match String.sub s pos (nl - pos) with
      | [%s h ^ " " ^ (n : int)] ->
          Hashtbl.replace r.index (Sha1.of_hex h) (String.sub s (nl + 1) n);
          go (nl + 1 + n)
      | _ -> error "corrupt store" in
  go 0;
  r
(*e: function [[TinyVCS.load]] *)

(*s: function [[TinyVCS.get]] *)
let get (r : repo) (h : hash) : obj =
  match Hashtbl.find_opt r.index h with
  | Some s -> decode s
  | None -> error ("missing object " ^ hex h)
(*e: function [[TinyVCS.get]] *)

(*s: function [[TinyVCS.add]] *)
(* An object new to r: in the index, and in fresh until save(). *)
let add (r : repo) (h : hash) (s : string) : unit =
  Hashtbl.replace r.index h s;
  r.fresh <- (h, s) :: r.fresh
(*e: function [[TinyVCS.add]] *)

(*s: function [[TinyVCS.put]] *)
let put (r : repo) (o : obj) : hash =
  let s = encode o in
  let h = Sha1.string s in
  if not (Hashtbl.mem r.index h) then add r h s;
  h
(*e: function [[TinyVCS.put]] *)

(*s: function [[TinyVCS.blob]] *)
let blob r h =
  match get r h with Blob s -> s | _ -> error (hex h ^ ": not a blob")
(*e: function [[TinyVCS.blob]] *)
(*s: function [[TinyVCS.tree]] *)
let tree r h =
  match get r h with Tree es -> es | _ -> error (hex h ^ ": not a tree")
(*e: function [[TinyVCS.tree]] *)
(*s: function [[TinyVCS.commit]] *)
let commit r h =
  match get r h with Commit c -> c | _ -> error (hex h ^ ": not a commit")
(*e: function [[TinyVCS.commit]] *)
(*s: function [[TinyVCS.op_at]] *)
let op_at r h =
  match get r h with Op o -> o | _ -> error (hex h ^ ": not an operation")
(*e: function [[TinyVCS.op_at]] *)

(*s: function [[TinyVCS.save]] *)
(* [save r o] appends the new objects, then makes head name o: a crash
 * in between leaves head naming the old state, whole. *)
let save r (o : op) : unit =
  let h = put r (Op o) in
  (* The file is closed, so written, before head is replaced. *)
  (path r "objects") |> TSys.with_open_append r.caps (fun (c : Chan.o) ->
      Out_channel.output_string c.oc
        (r.fresh |> List.rev |> List.map (fun (h, z) ->
           hex h ^ " " ^ string_of_int (String.length z) ^ "\n" ^ z)
           |> String.concat ""));
  r.fresh <- [];
  let tmp = path r "head.tmp" in
  TSys.write_file r.caps tmp (hex h ^ "\n");
  TSys.rename r.caps tmp (path r "head")
(*e: function [[TinyVCS.save]] *)

(*s: function [[TinyVCS.head]] *)
let head (r : repo) : hash =
  Sha1.of_hex (String.trim (TSys.read_file r.caps (path r "head")))
(*e: function [[TinyVCS.head]] *)

(*s: function [[TinyVCS.state]] *)
let state (r : repo) : op = op_at r (head r)
(*e: function [[TinyVCS.state]] *)

(*s: function [[TinyVCS.getenv_opt]] *)
let getenv_opt (caps : < Cap.env; .. >) v =
  List.assoc_opt v (TSys.environment caps)
(*e: function [[TinyVCS.getenv_opt]] *)

(*s: function [[TinyVCS.now]] *)
(* The date: TinyLibSystem.time()'s, or TINYVCS_DATE's for the tests, in
 * seconds since 2000 (a 31-bit int of tiny-ml until 2034). *)
let now caps =
  match getenv_opt caps "TINYVCS_DATE" with
  | Some d -> int_of_string d
  | None -> TSys.time caps
(*e: function [[TinyVCS.now]] *)

(*s: function [[TinyVCS.record_at]] *)
(* [record_at r current what branches] saves a new operation after
 * head; record() keeps the current branch. *)
let record_at r current what branches =
  save r { prev = Some (head r); odate = now r.caps; what; current; branches }
(*e: function [[TinyVCS.record_at]] *)

(*s: function [[TinyVCS.record]] *)
let record r what branches = record_at r (state r).current what branches
(*e: function [[TinyVCS.record]] *)

(*s: function [[TinyVCS.tip]] *)
let tip (r : repo) : hash option =
  let s = state r in List.assoc_opt s.current s.branches
(*e: function [[TinyVCS.tip]] *)

(*s: function [[TinyVCS.tree_of_commit]] *)
let tree_of_commit r = function Some c -> tree r (commit r c).tree | None -> []
(*e: function [[TinyVCS.tree_of_commit]] *)

(*****************************************************************************)
(* The work tree *)
(*****************************************************************************)

(*s: function [[TinyVCS.ignored]] *)
let ignored caps (root : Fpath.t) : (string -> bool) =
  let pats =
    try
      List.filter (( <> ) "")
        (String.split_on_char '\n'
           (TSys.read_file caps (root / ".tvcsignore")))
    with Failure _ -> []
  in
  fun name ->
    name.[0] = '.'
    || List.exists (function
         | [%s "*" ^ ext] when ext <> "" -> Filename.check_suffix name ext
         | p -> p = name) pats
(*e: function [[TinyVCS.ignored]] *)

(*s: function [[TinyVCS.snapshot]] *)
(* A conflicted file whose text still has the markers stays a conflict. *)
let snapshot (r : repo) : hash =
  let ign = ignored r.caps r.root in
  let rec go dir (prev : tree) =
    let names = List.sort compare (TSys.readdir r.caps dir) in
    names |> List.filter_map (fun name ->
      if ign name then None
      else
        let p = dir / name in
        let is_dir (st : TSys.stat) = Some st.st_dir in
        match (try is_dir (TSys.stat r.caps p) with Failure _ -> None) with
        | Some true ->
            let sub =
              match List.assoc_opt name prev with
              | Some (Dir h) -> tree r h
              | _ -> []
            in
            (match go p sub with
             | [] -> None
             | es -> Some (name, Dir (put r (Tree es))))
        | Some false ->
            let h = put r (Blob (TSys.read_file r.caps p)) in
            Some (name, match List.assoc_opt name prev with
              | Some (Conflict c) when c.text = h -> Conflict c
              | _ -> if TSys.is_executable r.caps p then Exec h else File h)
        | None -> None) in
  put r (Tree (go r.root (tree_of_commit r (tip r))))
(*e: function [[TinyVCS.snapshot]] *)

(*s: function [[TinyVCS.checkout]] *)
let checkout r (old : hash option) (nw : hash) : unit =
  let rec rm_rf p =
    if TSys.is_directory r.caps p then
      List.iter (fun f -> rm_rf (p / f)) (TSys.readdir r.caps p);
    TSys.remove r.caps p
  in
  (* A function, not an or-pattern with variables, which tiny-ml does
   * not read. *)
  let write p h x =
    if TSys.exists r.caps p && TSys.is_directory r.caps p then rm_rf p;
    TSys.write_file r.caps p (blob r h);
    TSys.set_executable r.caps p x in
  let rec go dir (old : tree) (nw : tree) =
    List.iter (fun (name, _) ->
      if not (List.mem_assoc name nw) then
        (try rm_rf (dir / name) with Failure _ -> ())) old;
    nw |> List.iter (fun (name, e) ->
      let p = dir / name in
      if List.assoc_opt name old <> Some e then
        match e with
        | Dir h ->
            let sub =
              match List.assoc_opt name old with
              | Some (Dir o) -> tree r o
              | _ -> []
            in
            if TSys.exists r.caps p && not (TSys.is_directory r.caps p) then
              TSys.remove r.caps p;
            if not (TSys.exists r.caps p) then TSys.mkdir r.caps p;
            go p sub (tree r h)
        | File h -> write p h false
        | Exec h -> write p h true
        | Conflict c -> write p c.text false) in
  go r.root (match old with Some t -> tree r t | None -> []) (tree r nw)
(*e: function [[TinyVCS.checkout]] *)

(*s: function [[TinyVCS.join]] *)
(* The path of name in the directory prefix, "" being the root. *)
let join (prefix : string) (name : string) : string =
  if prefix = "" then name else prefix ^ "/" ^ name
(*e: function [[TinyVCS.join]] *)

(*s: function [[TinyVCS.content]] *)
(* The text of a file entry: its blob, or a conflict's text with the
 * markers; None for a directory or no entry. *)
let content (e : entry option) : hash option =
  match e with
  | Some (File h) -> Some h
  | Some (Exec h) -> Some h
  | Some (Conflict c) -> Some c.text
  | Some (Dir _) | None -> None
(*e: function [[TinyVCS.content]] *)

(*s: function [[TinyVCS.text_of]] *)
let text_of (r : repo) (e : entry option) : string =
  match content e with Some h -> blob r h | None -> ""
(*e: function [[TinyVCS.text_of]] *)

(*s: function [[TinyVCS.changes]] *)
(* The files that differ between two trees: path, before, after. *)
let rec changes r prefix (a : tree) (b : tree) =
  let names = List.sort_uniq compare (List.map fst a @ List.map fst b) in
  List.concat_map (fun name ->
    let p = join prefix name in
    match List.assoc_opt name a, List.assoc_opt name b with
    | x, y when x = y -> []
    | Some (Dir x), Some (Dir y) -> changes r p (tree r x) (tree r y)
    | Some (Dir x), y ->
        changes r p (tree r x) [] @ (if y = None then [] else [ p, None, y ])
    | x, Some (Dir y) ->
        (if x = None then [] else [ p, x, None ]) @ changes r p [] (tree r y)
    | x, y -> [ p, x, y ]) names
(*e: function [[TinyVCS.changes]] *)

(*****************************************************************************)
(* Diff and merge *)
(*****************************************************************************)

(*s: function [[TinyVCS.lines]] *)
(* The lines of s, each with its newline; the last may lack one. *)
let lines s =
  let n = String.length s in
  let rec go pos acc =
    if pos >= n then List.rev acc
    else match String.index_from_opt s pos '\n' with
      | Some i -> go (i + 1) (String.sub s pos (i - pos + 1) :: acc)
      | None -> List.rev (String.sub s pos (n - pos) :: acc) in
  Array.of_list (go 0 [])
(*e: function [[TinyVCS.lines]] *)

(*s: function [[TinyVCS.ends_nl]] *)
let ends_nl l = l <> "" && l.[String.length l - 1] = '\n'
(*e: function [[TinyVCS.ends_nl]] *)

(*s: function [[TinyVCS.line]] *)
(* A line after its prefix, with a note when it lacks its newline. *)
let line prefix l =
  if ends_nl l then prefix ^ l
  else prefix ^ l ^ "\n\\ No newline at end of file\n"
(*e: function [[TinyVCS.line]] *)

(*s: function [[TinyVCS.matches]] *)
(* Myers' algorithm: the shortest edit script, as the pairs (i, j) of
 * the lines kept, a's line i being b's line j.
 *
 * At (x, y), x lines of a and y lines of b are done. An edit adds 1 to x
 * (a line deleted) or to y (a line inserted). A line kept adds 1 to
 * both, so it costs nothing and stays on the diagonal k = x - y.
 * v.(max + k) is the furthest x reached on the diagonal k. Step d
 * computes it with d edits, from what step d - 1 reached on the
 * diagonals k - 1 and k + 1. For a = A B C and b = B C D:
 *
 *     d = 0   k = 0    (0, 0)              A is not B
 *     d = 1   k = -1   (0, 1)              B inserted
 *             k = 1    (1, 0) -> (3, 2)    A deleted, B and C kept
 *     d = 2   k = -2   (0, 2)              B and C inserted
 *             k = 0    (3, 2) -> (3, 3)    D inserted: the end
 *
 * trace keeps the v from before each step, to come back from the end. *)
let matches (a : string array) (b : string array) =
  let n = Array.length a and m = Array.length b in
  let max = n + m in
  let v = Array.make (2 * max + 2) 0 in
  let trace = ref [] in
  let rec step d =
    trace := Array.copy v :: !trace;
    let rec diag k =
      if k > d then None
      else begin
        let x =
          if k = -d || (k <> d && v.(max + k - 1) < v.(max + k + 1)) then
            v.(max + k + 1)
          else v.(max + k - 1) + 1
        in
        let x = ref x in
        while !x < n && !x - k < m && a.(!x) = b.(!x - k) do incr x done;
        v.(max + k) <- !x;
        if !x >= n && !x - k >= m then Some d else diag (k + 2)
      end in
    match diag (-d) with Some d -> d | None -> step (d + 1) in
  let d = if max = 0 then 0 else step 0 in
  (* Back from (n, m) through the saved rows. *)
  let pairs = ref [] and x = ref n and y = ref m in
  !trace |> List.iteri (fun i vd ->
    let d = d - i in
    let k = !x - !y in
    let pk =
      if k = -d || (k <> d && vd.(max + k - 1) < vd.(max + k + 1)) then k + 1
      else k - 1
    in
    let px = if d = 0 then 0 else vd.(max + pk) in
    let py = px - pk in
    while !x > px && !y > py do
      decr x; decr y; pairs := (!x, !y) :: !pairs
    done;
    if d > 0 then (x := px; y := py));
  !pairs
(*e: function [[TinyVCS.matches]] *)

(*s: function [[TinyVCS.unified]] *)
let unified (path_a : Fpath.t) (path_b : Fpath.t) (a : string) (b : string)
    : string =
  let a = lines a and b = lines b in
  let ms = Array.of_list (matches a b) in
  (* The edits are the runs of lines between matches. *)
  let hunks = ref [] and pa = ref 0 and pb = ref 0 in
  Array.iter (fun (i, j) ->
    if i > !pa || j > !pb then hunks := (!pa, i, !pb, j) :: !hunks;
    pa := i + 1; pb := j + 1) ms;
  if !pa < Array.length a || !pb < Array.length b then
    hunks := (!pa, Array.length a, !pb, Array.length b) :: !hunks;
  let edits = List.rev !hunks in
  if edits = [] then ""
  else begin
    let buf = Buffer.create 256 in
    Printf.bprintf buf "--- %s\n+++ %s\n" !!path_a !!path_b;
    (* Edits whose contexts touch go in one hunk. *)
    let rec groups = function
      | [] -> []
      | e :: rest ->
          let rec take (_, a1, _, _) acc = function
            | ((a0', _, _, _) as e') :: rest when a0' - a1 <= 6 ->
                take e' (e' :: acc) rest
            | rest -> List.rev acc, rest in
          let g, rest = take e [ e ] rest in
          g :: groups rest in
    groups edits |> List.iter (fun g ->
      let (a0, _, b0, _) = List.hd g
      and (_, a1, _, b1) = List.nth g (List.length g - 1) in
      let s = max 0 (a0 - 3) and e = min (Array.length a) (a1 + 3) in
      let sb = b0 - (a0 - s) and eb = b1 + (e - a1) in
      Printf.bprintf buf "@@ -%d,%d +%d,%d @@\n"
        (if e = s then s else s + 1) (e - s)
        (if eb = sb then sb else sb + 1) (eb - sb);
      let at = ref s in
      List.iter (fun (a0, a1, b0, b1) ->
        for i = !at to a0 - 1 do Buffer.add_string buf (line " " a.(i)) done;
        for i = a0 to a1 - 1 do Buffer.add_string buf (line "-" a.(i)) done;
        for j = b0 to b1 - 1 do Buffer.add_string buf (line "+" b.(j)) done;
        at := a1) g;
      for i = !at to e - 1 do Buffer.add_string buf (line " " a.(i)) done);
    Buffer.contents buf
  end
(*e: function [[TinyVCS.unified]] *)

(* diff3: the base's lines that both sides kept split the three files
 * into stable and unstable chunks. An unstable chunk that only one side
 * changed is taken from that side, one that both changed alike too;
 * otherwise it is a conflict. *)

(*s: type [[TinyVCS.merging]] *)
(* What merge3() works with: the three texts as lines (O the base, A
 * ours, B theirs, as in Khanna, Kunal and Pierce's paper), where A and B
 * keep O's lines, and the merged text being written. *)
type merging = {
  o : string array;
  a : string array;
  b : string array;
  (* A line i of O that A keeps as its line j: i maps to j. *)
  in_a : (int, int) Hashtbl.t;
  in_b : (int, int) Hashtbl.t;
  out : Buffer.t;
  mutable conflict : bool;
}
(*e: type [[TinyVCS.merging]] *)

(*s: function [[TinyVCS.emit]] *)
let emit (m : merging) (arr : string array) x y : unit =
  for i = x to y - 1 do Buffer.add_string m.out arr.(i) done
(*e: function [[TinyVCS.emit]] *)

(*s: function [[TinyVCS.emit_side]] *)
(* Inside a conflict, a side's last line gets a newline before the
 * next marker. *)
let emit_side (m : merging) (arr : string array) x y : unit =
  emit m arr x y;
  if y > x && not (ends_nl arr.(y - 1)) then Buffer.add_char m.out '\n'
(*e: function [[TinyVCS.emit_side]] *)

(*s: function [[TinyVCS.chunk]] *)
(* An unstable chunk: base's lines ox to oy, ours' ax to ay, theirs' bx
 * to by. *)
let chunk (m : merging) ox oy ax ay bx by : unit =
  let sub arr x y = Array.to_list (Array.sub arr x (y - x)) in
  let so = sub m.o ox oy and sa = sub m.a ax ay
  and sb = sub m.b bx by in
  if sa = so then emit m m.b bx by
  else if sb = so || sa = sb then emit m m.a ax ay
  else begin
    m.conflict <- true;
    Buffer.add_string m.out "<<<<<<< ours\n"; emit_side m m.a ax ay;
    Buffer.add_string m.out "||||||| base\n"; emit_side m m.o ox oy;
    Buffer.add_string m.out "=======\n"; emit_side m m.b bx by;
    Buffer.add_string m.out ">>>>>>> theirs\n"
  end
(*e: function [[TinyVCS.chunk]] *)

(*s: function [[TinyVCS.next_stable]] *)
(* The next base line from k that both sides keep, after their lines ai
 * and bi: the base line and its lines in ours and theirs. *)
let rec next_stable (m : merging) k ai bi : (int * int * int) option =
  if k >= Array.length m.o then None
  else match Hashtbl.find_opt m.in_a k, Hashtbl.find_opt m.in_b k with
    | Some x, Some y when x >= ai && y >= bi -> Some (k, x, y)
    | _ -> next_stable m (k + 1) ai bi
(*e: function [[TinyVCS.next_stable]] *)

(*s: function [[TinyVCS.merge_from]] *)
(* The merge from base line i, ours' line ai and theirs' line bi: the
 * unstable chunk up to the next stable line, that line, and the rest. *)
let rec merge_from (m : merging) i ai bi : unit =
  match next_stable m i ai bi with
  | Some (k, x, y) ->
      if k > i || x > ai || y > bi then chunk m i k ai x bi y;
      Buffer.add_string m.out m.o.(k);
      merge_from m (k + 1) (x + 1) (y + 1)
  | None ->
      let no = Array.length m.o and na = Array.length m.a
      and nb = Array.length m.b in
      if i < no || ai < na || bi < nb then chunk m i no ai na bi nb
(*e: function [[TinyVCS.merge_from]] *)

(*s: function [[TinyVCS.merge3]] *)
let merge3 base ours theirs =
  let kept a b =
    let t = Hashtbl.create 64 in
    List.iter (fun (i, j) -> Hashtbl.replace t i j) (matches a b);
    t in
  let o = lines base and a = lines ours and b = lines theirs in
  let m = { o; a; b; in_a = kept o a; in_b = kept o b;
            out = Buffer.create 256; conflict = false } in
  merge_from m 0 0 0;
  Buffer.contents m.out, m.conflict
(*e: function [[TinyVCS.merge3]] *)

(*s: function [[TinyVCS.ancestors]] *)
(* The ancestors of a commit, itself included. *)
let ancestors r h =
  let seen = Hashtbl.create 64 in
  let rec go h =
    if not (Hashtbl.mem seen h) then (
      Hashtbl.add seen h ();
      List.iter go (commit r h).parents)
  in
  go h;
  seen
(*e: function [[TinyVCS.ancestors]] *)

(*s: function [[TinyVCS.lca]] *)
(* A best common ancestor is common to both, and no other common one is
 * below it. Of several, the smallest hash, to be deterministic. *)
let lca r a b =
  let aa = ancestors r a and ab = ancestors r b in
  let common =
    Hashtbl.fold (fun h () acc -> if Hashtbl.mem ab h then h :: acc else acc)
      aa []
  in
  let below = Hashtbl.create 64 in
  List.iter (fun h ->
    List.iter (fun p ->
      Hashtbl.iter (fun x () -> Hashtbl.replace below x ()) (ancestors r p))
      (commit r h).parents) common;
  let best = List.filter (fun h -> not (Hashtbl.mem below h)) common in
  List.nth_opt (List.sort compare best) 0
(*e: function [[TinyVCS.lca]] *)

(*s: function [[TinyVCS.merge_trees]] *)
(* Three trees merged entry by entry, and the paths of the conflicts. *)
let rec merge_trees r base ours theirs prefix =
  let names =
    List.sort_uniq compare
      (List.concat_map (List.map fst) [ base; ours; theirs ])
  in
  let conflicts = ref [] in
  let es = names |> List.filter_map (fun name ->
    let b = List.assoc_opt name base and o = List.assoc_opt name ours
    and t = List.assoc_opt name theirs in
    let p = join prefix name in
    if o = t then Option.map (fun e -> name, e) o
    else if o = b then Option.map (fun e -> name, e) t
    else if t = b then Option.map (fun e -> name, e) o
    else match o, t with
      | Some (Dir x), Some (Dir y) ->
          let bt = match b with Some (Dir z) -> tree r z | _ -> [] in
          let es, cs = merge_trees r bt (tree r x) (tree r y) p in
          conflicts := !conflicts @ cs;
          if es = [] then None else Some (name, Dir (put r (Tree es)))
      | (Some (Dir _), _ | _, Some (Dir _)) ->
          (* A file against a directory: ours is kept. *)
          conflicts := !conflicts @ [ p ];
          Option.map (fun e -> name, e) o
      | _ ->
          let merged, conflict =
            merge3 (text_of r b) (text_of r o) (text_of r t)
          in
          let exec = function Some (Exec _) -> true | _ -> false in
          let h = put r (Blob merged) in
          if conflict || o = None || t = None then begin
            conflicts := !conflicts @ [ p ];
            Some (name, Conflict { text = h; base = content b;
                                   ours = content o; theirs = content t })
          end
          else Some (name, if exec o || exec t then Exec h else File h)) in
  es, !conflicts
(*e: function [[TinyVCS.merge_trees]] *)

(*****************************************************************************)
(* Remotes: directories *)
(*****************************************************************************)

(*s: function [[TinyVCS.copy]] *)
(* [copy src dst h] copies the objects that h reaches and dst lacks. *)
let rec copy (src : repo) (dst : repo) (h : hash) : unit =
  if not (Hashtbl.mem dst.index h) then begin
    add dst h (Hashtbl.find src.index h);
    match get src h with
    | Commit c -> copy src dst c.tree; List.iter (copy src dst) c.parents
    | Tree es -> List.iter (fun (_, e) -> match e with
        | File h -> copy src dst h
        | Exec h -> copy src dst h
        | Dir h -> copy src dst h
        | Conflict c ->
            List.iter (Option.iter (copy src dst))
              [ Some c.text; c.base; c.ours; c.theirs ]) es
    | Blob _ | Op _ -> ()
  end
(*e: function [[TinyVCS.copy]] *)

(*****************************************************************************)
(* Command helpers *)
(*****************************************************************************)

(*s: function [[TinyVCS.short]] *)
let short h = String.sub (hex h) 0 10
(*e: function [[TinyVCS.short]] *)
(*s: function [[TinyVCS.first_line]] *)
let first_line = function [%s l ^ "\n" ^ _rest] -> l | s -> s
(*e: function [[TinyVCS.first_line]] *)

(*s: function [[TinyVCS.find_root]] *)
(* It goes up by the path's text: Fpath.parent() would end the root
 * with a /, which push records. *)
let find_root (caps : < Cap.open_in; Cap.cwd; .. >) : Fpath.t =
  let rec up d =
    if TSys.exists caps (Fpath.v d / ".tvcs" / "head") then Fpath.v d
    else if Filename.dirname d = d then error "not a tiny-vcs repository"
    else up (Filename.dirname d)
  in
  up !!(TSys.getcwd caps)
(*e: function [[TinyVCS.find_root]] *)

(*s: function [[TinyVCS.author]] *)
let author caps =
  getenv_opt caps "TINYVCS_AUTHOR" ||| (getenv_opt caps "USER" ||| "nobody")
(*e: function [[TinyVCS.author]] *)

(*s: function [[TinyVCS.moved]] *)
(* The branches, with the current one moved to c. *)
let moved (s : op) (c : hash) : (branch * hash) list =
  (s.current, c) :: List.remove_assoc s.current s.branches
(*e: function [[TinyVCS.moved]] *)

(*s: function [[TinyVCS.tip_or_fail]] *)
let tip_or_fail r = match tip r with Some h -> h | None -> error "no commit yet"
(*e: function [[TinyVCS.tip_or_fail]] *)

(*s: function [[TinyVCS.branch_or_fail]] *)
let branch_or_fail (s : op) b =
  match List.assoc_opt b s.branches with
  | Some h -> h
  | None -> error ("no branch " ^ b)
(*e: function [[TinyVCS.branch_or_fail]] *)

(*s: function [[TinyVCS.say]] *)
let say r s = TSys.print r.caps s
(*e: function [[TinyVCS.say]] *)

(*s: function [[TinyVCS.clean]] *)
(* The work tree must be the tip's before a switch, a merge or a pull. *)
let clean r =
  if tree r (snapshot r) <> tree_of_commit r (tip r) then
    error "uncommitted changes: commit first"
(*e: function [[TinyVCS.clean]] *)

(*****************************************************************************)
(* The commands *)
(*****************************************************************************)

(* Each command is a function of the repository (and of its state, the
 * current operation, for those that change it) that prints on stdout.
 * run() dispatches. *)

(*s: function [[TinyVCS.init]] *)
(* init makes an empty repository in dir. *)
let init (caps : caps) (dir : Fpath.t) : unit =
  if TSys.exists caps (dir / ".tvcs") then error (!!dir ^ "/.tvcs exists");
  TSys.mkdir caps (dir / ".tvcs");
  let r = load caps dir in
  save r { prev = None; odate = now caps; what = "init"; current = "master";
           branches = [] }
(*e: function [[TinyVCS.init]] *)

(*s: function [[TinyVCS.status]] *)
(* status prints the files changed since the tip, then the conflicts
 * committed and not yet resolved. *)
let status r =
  let snap = snapshot r in
  List.iter (fun (p, a, b) ->
    say r ((match a, b, b with
      | _, _, Some (Conflict _) -> "C"
      | None, _, _ -> "A"
      | _, None, _ -> "R"
      | _ -> "M") ^ " " ^ p ^ "\n"))
    (changes r "" (tree_of_commit r (tip r)) (tree r snap));
  let rec conflicts prefix es = List.concat_map (fun (n, e) ->
    let p = join prefix n in
    match e with
    | Conflict _ -> [ p ]
    | Dir h -> conflicts p (tree r h)
    | _ -> []) es in
  List.iter (fun p -> say r (Printf.sprintf "C %s\n" p))
    (conflicts "" (tree r snap))
(*e: function [[TinyVCS.status]] *)

(*s: function [[TinyVCS.diff]] *)
(* diff compares the work tree with the tip or with a commit, or two
 * commits with each other; a commit is typed as its 40 digits. *)
let diff r commits =
  let tree_at c =
    let h = try Sha1.of_hex c
            with Invalid_argument _ -> error ("missing object " ^ c) in
    tree r (commit r h).tree in
  let a, b = match commits with
    | [] -> tree_of_commit r (tip r), tree r (snapshot r)
    | [ c ] -> tree_at c, tree r (snapshot r)
    | c1 :: c2 :: _ -> tree_at c1, tree_at c2 in
  List.iter (fun (p, x, y) ->
    let path side e =
      Fpath.v (if e = None then "/dev/null" else side ^ "/" ^ p) in
    say r (unified (path "a" x) (path "b" y)
             (text_of r x) (text_of r y)))
    (changes r "" a b)
(*e: function [[TinyVCS.diff]] *)

(*s: function [[TinyVCS.new_commit]] *)
(* commit commits the work tree's snapshot on the current branch. *)
let new_commit r (s : op) msg =
  let snap = snapshot r in
  (match tip r with
   | Some c when (commit r c).tree = snap -> error "nothing to commit"
   | _ -> ());
  let c =
    put r (Commit { tree = snap; parents = Option.to_list (tip r);
                    date = now r.caps; author = author r.caps;
                    msg = msg ^ "\n" })
  in
  record r ("commit " ^ short c) (moved s c);
  say r (s.current ^ ": " ^ hex c ^ "\n")
(*e: function [[TinyVCS.new_commit]] *)

(*s: function [[TinyVCS.log]] *)
(* log prints the commits newest first, each once. Commits of the same
 * date (within a second, or TINYVCS_DATE's) come in the order reached,
 * breadth first. *)
let log r =
  let seen = Hashtbl.create 64 in
  let newest_first =
    List.sort (fun a b -> compare (commit r b).date (commit r a).date) in
  let rec go hs =
    match newest_first hs with
    | [] -> ()
    | h :: rest ->
        let c = commit r h in
        Hashtbl.add seen h ();
        say r (short h ^ " " ^ c.author ^ " " ^ first_line c.msg ^ "\n");
        go (rest
            @ List.filter (fun p ->
                not (Hashtbl.mem seen p) && not (List.mem p rest))
                c.parents) in
  go (Option.to_list (tip r))
(*e: function [[TinyVCS.log]] *)

(*s: function [[TinyVCS.list_branches]] *)
let list_branches r (s : op) =
  List.iter (fun (b, h) ->
    say r ((if b = s.current then "*" else " ") ^ " " ^ b ^ " " ^ short h
           ^ "\n")) s.branches
(*e: function [[TinyVCS.list_branches]] *)

(*s: function [[TinyVCS.new_branch]] *)
(* branch b makes a branch at the tip. *)
let new_branch r (s : op) b =
  if List.mem_assoc b s.branches then
    error (Printf.sprintf "branch %s exists" b);
  record r ("branch " ^ b) ((b, tip_or_fail r) :: s.branches)
(*e: function [[TinyVCS.new_branch]] *)

(*s: function [[TinyVCS.switch]] *)
let switch r (s : op) b =
  clean r;
  let h = branch_or_fail s b in
  checkout r (Option.map (fun c -> (commit r c).tree) (tip r))
    (commit r h).tree;
  record_at r b ("switch " ^ b) s.branches
(*e: function [[TinyVCS.switch]] *)

(*s: function [[TinyVCS.merge]] *)
(* merge b merges the branch b into the current one: nothing when b is
 * an ancestor, a fast-forward when b descends from the tip, otherwise a
 * merge commit, with its conflicts committed. *)
let merge r (s : op) b =
  clean r;
  let theirs = branch_or_fail s b and ours = tip_or_fail r in
  match lca r ours theirs with
  | Some base when base = theirs -> say r "already merged\n"
  | Some base when base = ours ->
      checkout r (Some (commit r ours).tree) (commit r theirs).tree;
      record r (Printf.sprintf "merge %s (fast-forward)" b) (moved s theirs);
      say r ("fast-forward to " ^ short theirs ^ "\n")
  | base ->
      let es, conflicts =
        merge_trees r (tree_of_commit r base)
          (tree_of_commit r (Some ours))
          (tree_of_commit r (Some theirs)) ""
      in
      let t = put r (Tree es) in
      let c =
        put r (Commit { tree = t; parents = [ ours; theirs ];
                        date = now r.caps; author = author r.caps;
                        msg = Printf.sprintf "merge %s\n" b })
      in
      checkout r (Some (commit r ours).tree) t;
      record r ("merge " ^ b) (moved s c);
      List.iter (fun p -> say r (Printf.sprintf "conflict: %s\n" p)) conflicts;
      say r (s.current ^ ": " ^ hex c ^ "\n")
(*e: function [[TinyVCS.merge]] *)

(*s: function [[TinyVCS.ops]] *)
(* ops prints the operations, newest first. *)
let ops r =
  let rec go h =
    let o = op_at r h in
    say r (short h ^ " " ^ o.what ^ "\n");
    Option.iter go o.prev in
  go (head r)
(*e: function [[TinyVCS.ops]] *)

(*s: function [[TinyVCS.undo]] *)
(* undo goes back to the state before the last operation; the work tree
 * follows when it is clean. *)
let undo r (s : op) =
  let prev = match s.prev with Some p -> p | None -> error "nothing to undo" in
  let before = op_at r prev in
  let old_tree = Option.map (fun c -> (commit r c).tree) (tip r) in
  let back =
    Option.map (fun c -> (commit r c).tree)
      (List.assoc_opt before.current before.branches) in
  if Some (snapshot r) = old_tree || old_tree = None then
    (match back with Some t -> checkout r old_tree t | None -> ());
  record_at r before.current ("undo " ^ s.what) before.branches;
  say r (Printf.sprintf "undid: %s\n" s.what)
(*e: function [[TinyVCS.undo]] *)

(*s: function [[TinyVCS.clone]] *)
(* clone copies a repository: its branches' objects, its state and its
 * tip's files. *)
let clone (caps : caps) src dst =
  let s = load caps (Fpath.v src) in
  let st = state s in
  TSys.mkdir caps (Fpath.v dst);
  init caps (Fpath.v dst);
  let r = load caps (Fpath.v dst) in
  List.iter (fun (_, h) -> copy s r h) st.branches;
  record_at r st.current ("clone " ^ src) st.branches;
  Option.iter (fun c -> checkout r None (commit r c).tree) (tip r)
(*e: function [[TinyVCS.clone]] *)

(*s: function [[TinyVCS.pull]] *)
(* pull brings the current branch from another repository, fast-forwarded
 * or, when the two diverged, kept as pulled/branch to merge. *)
let pull r (s : op) src =
  clean r;
  let sr = load r.caps (Fpath.v src) in
  let theirs =
    match List.assoc_opt s.current (state sr).branches with
    | Some h -> h
    | None -> error (src ^ " has no branch " ^ s.current)
  in
  copy sr r theirs;
  match tip r with
  | None ->
      checkout r None (commit r theirs).tree;
      record r ("pull " ^ src) (moved s theirs)
  | Some ours ->
      (match lca r ours theirs with
       | Some b when b = theirs ->
           say r "up to date\n";
           record r ("pull " ^ src) s.branches
       | Some b when b = ours ->
           checkout r (Some (commit r ours).tree) (commit r theirs).tree;
           record r ("pull " ^ src) (moved s theirs);
           say r ("fast-forward to " ^ short theirs ^ "\n")
       | _ ->
           record r ("pull " ^ src)
             (("pulled/" ^ s.current, theirs) :: s.branches);
           say r (Printf.sprintf "diverged: merge pulled/%s\n" s.current))
(*e: function [[TinyVCS.pull]] *)

(*s: function [[TinyVCS.push]] *)
(* push sends the current branch to another repository, fast-forward only. *)
let push r (s : op) dst =
  let dr = load r.caps (Fpath.v dst) in
  let ds = state dr and ours = tip_or_fail r in
  (match List.assoc_opt s.current ds.branches with
   | Some theirs when not (Hashtbl.mem (ancestors r ours) theirs) ->
       error "not a fast-forward: pull first"
   | _ -> ());
  copy r dr ours;
  record_at dr ds.current ("push from " ^ !!(r.root))
    ((s.current, ours) :: List.remove_assoc s.current ds.branches);
  say r (s.current ^ ": " ^ short ours ^ "\n")
(*e: function [[TinyVCS.push]] *)

(*s: function [[TinyVCS.show]] *)
(* show prints a file of the tip. *)
let show r path =
  let rec find es = function
    | [ n ] ->
        (match content (List.assoc_opt n es) with
         | Some h -> blob r h
         | None -> error ("no file " ^ path))
    | n :: rest ->
        (match List.assoc_opt n es with
         | Some (Dir h) -> find (tree r h) rest
         | _ -> error ("no file " ^ path))
    | [] -> error "no file" in
  say r (find (tree_of_commit r (tip r)) (String.split_on_char '/' path))
(*e: function [[TinyVCS.show]] *)

(*****************************************************************************)
(* Command dispatcher *)
(*****************************************************************************)

(*s: function [[TinyVCS.run]] *)
let run (caps : < caps; .. >) (args : string list) : unit =
  let caps = (caps :> caps) in
  match args with
  | [ ("-h" | "--help") ] -> TSys.print caps help
  | [ "init" ] -> init caps (Fpath.v ".")
  | [ "init"; d ] -> init caps (Fpath.v d)
  | [ "clone"; src; dst ] -> clone caps src dst
  | cmd :: rest -> (
      let r : repo = load caps (find_root caps) in
      let s : op = state r in
      match cmd, rest with
      | "status", [] -> status r
      | "diff", ([] | [ _ ] | [ _; _ ]) -> diff r rest
      | "commit", [ "-m"; msg ] -> new_commit r s msg
      | "log", [] -> log r
      | "branch", [] -> list_branches r s
      | "branch", [ b ] -> new_branch r s b
      | "switch", [ b ] -> switch r s b
      | "merge", [ b ] -> merge r s b
      | "ops", [] -> ops r
      | "undo", [] -> undo r s
      | "pull", [ src ] -> pull r s src
      | "push", [ dst ] -> push r s dst
      | "show", [ path ] -> show r path
      | _ -> error usage)
  | [] -> error "usage: tiny-vcs CMD   (-h: how)"
(*e: function [[TinyVCS.run]] *)

(*s: function [[TinyVCS.main]] *)
let main (caps : < caps; .. >) (argv : string array) : Exit.t =
  try run caps (List.tl (Array.to_list argv)); Exit.OK
  with Error m -> Exit.Err m
(*e: function [[TinyVCS.main]] *)

(*s: toplevel [[TinyVCS]] *)
let () = TSys.main "tiny-vcs" main
(*e: toplevel [[TinyVCS]] *)
(*e: tiny/TinyVCS.ml *)
