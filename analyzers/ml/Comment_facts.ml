(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Comment_facts.mli *)

(*****************************************************************************)
(* The names in comments *)
(*****************************************************************************)

let is_ident (c : char) : bool =
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
  || c = '_' || c = '\''

let is_upper (c : char) : bool = c >= 'A' && c <= 'Z'
let is_lower (c : char) : bool = (c >= 'a' && c <= 'z') || c = '_'

type comment = { first : int; last : int; body : string }

type scanned = {
  refs : (int * string) list;
  sees : (int * string) list;
  comments : comment list;
}

let scan (text : string) : scanned =
  let n = String.length text in
  let line = ref 1 and refs = ref [] and sees = ref [] and comments = ref [] in
  let at (i : int) (s : string) : bool =
    i + String.length s <= n && String.sub text i (String.length s) = s in
  let newline (i : int) : unit = if i < n && text.[i] = '\n' then incr line in
  (* past a string, i after its quote *)
  let rec string (i : int) : int =
    if i >= n then n
    else if text.[i] = '"' then i + 1
    else if text.[i] = '\\' then (newline (i + 1); string (i + 2))
    else (newline i; string (i + 1)) in
  (* past {id|...|id}, i at its brace; or past the brace alone *)
  let quoted (i : int) : int =
    let j = ref (i + 1) in
    while !j < n && is_lower text.[!j] do incr j done;
    if not (at !j "|") then i + 1
    else begin
      let close = "|" ^ String.sub text (i + 1) (!j - i - 1) ^ "}" in
      let k = ref (!j + 1) in
      while !k < n && not (at !k close) do newline !k; incr k done;
      min n (!k + String.length close)
    end in
  (* past 'c' or '\n', i at its quote; past the quote alone otherwise
   * (a type's 'a, an English 's) *)
  let char (i : int) : int =
    if i + 2 < n && text.[i + 1] <> '\\' && text.[i + 1] <> '\n'
       && text.[i + 2] = '\''
    then i + 3
    else if i + 1 < n && text.[i + 1] = '\\' then
      (match String.index_from_opt text (i + 2) '\'' with
       | Some k when k - i <= 5 -> k + 1
       | _ -> i + 1)
    else i + 1 in
  let ident (i : int) : int =
    let j = ref i in
    while !j < n && is_ident text.[!j] do incr j done;
    !j in
  let add (r : (int * string) list ref) (x : string) : unit =
    r := (!line, x) :: !r in
  (* past a word, i at its start: A.B.f(), A.t#, A.t#x kept *)
  let word (i : int) : int =
    let rec parts (i : int) (acc : string list) : int * string list =
      let j = ident i in
      let acc = String.sub text i (j - i) :: acc in
      if j + 1 < n && text.[j] = '.' && is_ident text.[j + 1]
      then parts (j + 1) acc
      else (j, acc) in
    let j, rev = parts i [] in
    let name = String.concat "." (List.rev rev) in
    let qualified =
      match rev with
      | f :: (_ :: _ as ms) ->
          not (is_upper f.[0])
          && List.for_all (fun (m : string) -> is_upper m.[0]) ms
      | _ -> false in
    if qualified && at j "#" then
      (* (a type, M.t#, or its field, M.t#x: past the field) *)
      if j + 1 < n && is_lower text.[j + 1] then begin
        let k = ident (j + 1) in
        add refs (name ^ "#" ^ String.sub text (j + 1) (k - j - 1));
        k
      end
      else (add refs (name ^ "#"); j + 1)
    else begin
      if qualified && at j "()" then add refs name
      else if rev = [ "See" ] && at j " " && j + 1 < n && is_upper text.[j + 1]
      then begin
        let k = ident (j + 1) in
        if at k ".mli" then add sees (String.sub text (j + 1) (k - j - 1))
      end;
      j
    end in
  (* past the comment, i after its "(*" *)
  let rec comment (depth : int) (i : int) : int =
    if i >= n then n
    else if at i "(*" then comment (depth + 1) (i + 2)
    else if at i "*)" then
      if depth = 1 then i + 2 else comment (depth - 1) (i + 2)
    else
      let c = text.[i] in
      if c = '"' then comment depth (string (i + 1))
      else if c = '\'' then comment depth (char i)
      else if c = '{' then comment depth (quoted i)
      else if is_upper c
              && (i = 0 || not (is_ident text.[i - 1] || text.[i - 1] = '.'))
      then comment depth (word i)
      else if is_ident c then comment depth (ident i)
      else (newline i; comment depth (i + 1)) in
  let rec code (i : int) : unit =
    if i < n then
      if at i "(*" then begin
        let first = !line in
        let j = comment 1 (i + 2) in
        let body = String.sub text i (j - i) in
        comments := { first; last = !line; body } :: !comments;
        code j
      end
      else
        let c = text.[i] in
        if c = '"' then code (string (i + 1))
        else if c = '\'' then code (char i)
        else if c = '{' then code (quoted i)
        else if is_ident c then code (ident i)
        else (newline i; code (i + 1)) in
  code 0;
  { refs = List.rev !refs; sees = List.rev !sees;
    comments = List.rev !comments }

(*****************************************************************************)
(* A val's header *)
(*****************************************************************************)

let header (body : string) : (string * int) option =
  let n = String.length body in
  let i = ref 2 in
  while !i < n && (body.[!i] = ' ' || body.[!i] = '\n' || body.[!i] = '*') do
    incr i
  done;
  if !i >= n || body.[!i] <> '[' then None
  else begin
    (* the words at depth 0, up to the closing bracket *)
    let words = ref [] and cur = Buffer.create 16 and depth = ref 0 in
    let j = ref (!i + 1) and stop = ref false and quoted = ref false in
    let flush () =
      if Buffer.length cur > 0 then begin
        words := Buffer.contents cur :: !words;
        Buffer.clear cur
      end in
    while not !stop && !j < n do
      let c = body.[!j] in
      if !quoted then (Buffer.add_char cur c; if c = '"' then quoted := false)
      else if (c = ']' || c = '\n') && !depth = 0 then stop := true
      else begin
        if c = '"' then quoted := true;
        if c = '(' || c = '[' || c = '{' then incr depth;
        if c = ')' || c = ']' || c = '}' then decr depth;
        if c = ' ' && !depth = 0 then flush () else Buffer.add_char cur c
      end;
      incr j
    done;
    flush ();
    match List.rev !words with
    | name :: (_ :: _ as args)
      when !stop && body.[!j - 1] = ']' && name <> ""
           && not (is_upper name.[0]) && String.for_all is_ident name ->
        Some (name, List.length args)
    | _ -> None
  end

(* a val's arguments: its type's arrows *)
let rec arity (t : Ast.ty) : int =
  match t with
  | Tarrow (_, r) -> 1 + arity r
  | Tusing (t, _) -> arity t
  | _ -> 0

(*****************************************************************************)
(* The names units have *)
(*****************************************************************************)

(* a unit's names: each symbol, and whether it is a function's (M.f()
 * names one) *)
type names = (string * bool) list

(* a type's symbols: M.t#, and M.t#x for each of a record's fields *)
let type_names (prefix : string) (ds : Ast.type_decl list) : names =
  List.concat_map
    (fun (d : Ast.type_decl) ->
      let t = prefix ^ d.tname ^ "#" in
      match d.tkind with
      | Record fs ->
          (t, false)
          :: List.map
               (fun ((x, _, _) : string * bool * Ast.ty) -> (t ^ x, false)) fs
      | _ -> [ (t, false) ])
    ds

let rec sig_names (prefix : string) (s : Ast.signature) : names =
  List.concat_map
    (fun (i : Ast.sig_item) ->
      match i.s with
      | Sval (x, t, _) | Sexternal (x, t, _) -> [ (prefix ^ x, arity t > 0) ]
      | Stype ds -> type_names prefix ds
      | Smodule (m, MTsig s) -> sig_names (prefix ^ m ^ ".") s
      | _ -> [])
    s

let rec str_names (prefix : string) (s : Ast.structure) : names =
  let rec vars (p : Ast.pattern) : string list =
    match p.p with
    | Pvar x -> [ x ]
    | Palias (p, x) -> x :: vars p
    | Ptuple ps -> List.concat_map vars ps
    | _ -> [] in
  List.concat_map
    (fun (i : Ast.item) ->
      match i.i with
      | Ivalue (_, bs, _) ->
          List.concat_map
            (fun ((p, e) : Ast.binding) ->
              let f = match e.e with Efunction _ -> true | _ -> false in
              List.map (fun x -> (prefix ^ x, f)) (vars p))
            bs
      | Iexternal (x, t, _) -> [ (prefix ^ x, arity t > 0) ]
      | Itype ds -> type_names prefix ds
      | Imodule (m, (Mstruct s | Mconstraint (Mstruct s, _))) ->
          str_names (prefix ^ m ^ ".") s
      | _ -> [])
    s

(* a file's names, under its unit's; [] if not read *)
let names (caps : < Cap.open_in; .. >) (u : string) (file : string) : names =
  match FS.read_opt caps (Fpath.v file) with
  | None -> []
  | Some text -> (
      match Ml_front.parse file text with
      | Ok (Ast.Signature s) -> sig_names (u ^ ".") s
      | Ok (Ast.Structure s) -> str_names (u ^ ".") s
      | Error m -> Logs.info (fun l -> l "comments: not read: %s" m); [])

(*****************************************************************************)
(* The facts *)
(*****************************************************************************)

type fact = string -> Closure_facts.arg list -> unit

let sym (s : string) : Closure_facts.arg = Closure_facts.Sym s
let num (n : int) : Closure_facts.arg = Closure_facts.Num n

(* a .mli's headers: a comment after a blank line (one right under a val
 * is that val's, as OCaml's stdlib writes them), and the vals under it
 * up to a blank line, the first on the next line (one comment for a
 * group, [pause p line] over traced, pause and stop) *)
let header_facts (fact : fact) (file : string) (text : string)
    (comments : comment list) (sg : Ast.signature) : unit =
  let lines = Array.of_list (String.split_on_char '\n' text) in
  let blank (l : int) : bool =
    l < 1 || l > Array.length lines || String.trim lines.(l - 1) = "" in
  let rec group_end (l : int) : int = if blank l then l else group_end (l + 1) in
  let vals =
    List.filter_map
      (fun (i : Ast.sig_item) ->
        match i.s with
        | Sval (v, t, _) | Sexternal (v, t, _) -> Some (i.sloc, v, arity t)
        | _ -> None)
      sg in
  List.iter
    (fun (c : comment) ->
      match header c.body with
      | Some (name, n) when blank (c.first - 1) ->
          let stop = group_end (c.last + 1) in
          let under =
            List.filter
              (fun ((l, _, _) : int * string * int) -> l > c.last && l < stop)
              vals in
          if List.exists
               (fun ((l, _, _) : int * string * int) -> l = c.last + 1) under
          then begin
            fact "header" [ sym file; num c.first; sym name; num n ];
            List.iter
              (fun ((_, v, a) : int * string * int) ->
                fact "header_of" [ sym file; num c.first; sym v; num a ])
              under
          end
      | _ -> ())
    comments

(* every .mli and .ml under dir by its base name, each one found (the
 * builds' and the hidden directories left out: _build, _mk, .git; a
 * depth that a symlink's loop does not pass). old: the first found
 * only, readdir's order: CI's machine took tiny/TinyC/Types for
 * Exhaustive.mli's Types.check_cases(), TinyML's, and said stale *)
let tree_index (caps : < Cap.readdir; .. >) (dir : string) :
    (string, string) Hashtbl.t =
  let h = Hashtbl.create 4096 in
  let rec walk (depth : int) (d : string) : unit =
    if depth < 16 then
      Array.iter
        (fun (n : string) ->
          let p = if d = "." then n else Filename.concat d n in
          if n = "" || n.[0] = '.' || n.[0] = '_' then ()
          else if Filename.check_suffix n ".mli" || Filename.check_suffix n ".ml"
          then Hashtbl.add h n p
          else if CapSys.is_directory caps p then walk (depth + 1) p)
        (try CapSys.readdir caps d with Sys_error _ -> [||]) in
  walk 0 dir;
  h

let facts (caps : < Cap.open_in; Cap.readdir; .. >) (dirs : Fpath.t list)
    (files : string list) (fact : fact) : unit =
  let read (f : string) : string option = FS.read_opt caps (Fpath.v f) in
  let exists (f : string) : bool = read f <> None in
  (* (a unit the compiler's search does not find: anywhere in the
   * project, the first directory with a dune-project above a file (not
   * every file has one: a generated unit of make test's build, in /tmp);
   * a comment may name a unit its program does not link) *)
  let tree =
    lazy
      (let rec up (d : string) : string option =
         if exists (Filename.concat d "dune-project") then Some d
         else if Filename.dirname d = d then None
         else up (Filename.dirname d) in
       let above (f : string) : string option = up (Filename.dirname f) in
       match List.find_map above files with
       | Some d -> tree_index caps d
       | None -> Hashtbl.create 1) in
  (* each unit named, looked up once from each directory (two units of
   * one name, tiny's TinyC/Machine and TinyML/Machine: a comment's is
   * the one beside it, or where the compiler looks; else every one in
   * the tree, sorted, and a name stale when none has it): the files
   * found, their names said once *)
  let looked = Hashtbl.create 64 and said = Hashtbl.create 64 in
  let look (dir : string) (u : string) : string list =
    match Hashtbl.find_opt looked (dir, u) with
    | Some found -> found
    | None ->
      let bases = List.sort_uniq compare [ u; String.uncapitalize_ascii u ] in
      let in_dir (ext : string) (d : string) : string option =
        List.find_map
          (fun (b : string) ->
            let f = Filename.concat d (b ^ ext) in
            if exists f then Some f else None)
          bases in
      (* (beside F, else every one of the search path's directories: its
       * order is the build's, not the compiler's one for each program) *)
      let in_dirs (ext : string) : string list =
        match in_dir ext dir with
        | Some f -> [ f ]
        | None ->
          List.sort_uniq compare
            (List.filter_map (in_dir ext) (List.map Fpath.to_string dirs)) in
      let in_tree (ext : string) : string list =
        List.sort compare
          (List.concat_map
             (fun (b : string) -> Hashtbl.find_all (Lazy.force tree) (b ^ ext))
             bases) in
      (* (its code too, the .ml beside the .mli: a comment of another
       * unit may name a private function, KCalls.with_room()) *)
      let beside (f : string) : string option =
        let m = Filename.remove_extension f ^ ".ml" in
        if exists m then Some m else None in
      let first (l : (unit -> string list) list) : string list =
        List.fold_left
          (fun (acc : string list) (f : unit -> string list) ->
            if acc <> [] then acc else f ())
          [] l in
      let pairs : (string option * string option) list =
        match first [ (fun () -> in_dirs ".mli"); (fun () -> in_tree ".mli") ]
        with
        | _ :: _ as fs -> List.map (fun f -> (Some f, beside f)) fs
        | [] ->
          List.map (fun m -> (None, Some m))
            (first [ (fun () -> in_dirs ".ml"); (fun () -> in_tree ".ml") ]) in
      if List.exists (fun (mli, _) -> mli <> None) pairs then
        fact "has_interface" [ sym u ];
      let declare ((mli, ml) : string option * string option) : string option =
        let found =
          Option.map FS.cleanname
            (match mli with Some f -> Some f | None -> ml) in
        (match found with
         | Some i when not (Hashtbl.mem said i) ->
             let code =
               match mli, ml with Some _, Some m -> names caps u m | _ -> [] in
             let all = names caps u i @ code in
             Hashtbl.replace said i all;
             List.iter
               (fun ((x, is_fun) : string * bool) ->
                 fact "declared" [ sym i; sym x ];
                 if is_fun then fact "is_function" [ sym i; sym x ])
               all
         | _ -> ());
        found in
      let found = List.filter_map declare pairs in
      Hashtbl.replace looked (dir, u) found;
      found in
  let file_facts (file : string) : unit =
    let text = Option.value (read file) ~default:"" in
    let s = scan text in
    let dir = Filename.dirname file in
    (* (N.f in a comment of M, N a module inside M: M.N.f, as OCaml
     * finds it in M's code; TinyLibExecutable's Object.encode()) *)
    let own = String.capitalize_ascii (Filename.remove_extension
                                         (Filename.basename file)) in
    let own_names =
      match look dir own with
      | i :: _ -> Option.value (Hashtbl.find_opt said i) ~default:[]
      | [] -> [] in
    let inner (r : string) : bool =
      let p = own ^ "." ^ String.sub r 0 (String.index r '.') ^ "." in
      List.exists
        (fun ((x, _) : string * bool) -> String.starts_with ~prefix:p x)
        own_names in
    List.iter
      (fun ((l, r) : int * string) ->
        let r = if inner r then own ^ "." ^ r else r in
        let ru = String.sub r 0 (String.index r '.') in
        List.iter (fun (i : string) -> fact "unit_found" [ sym file; sym ru; sym i ])
          (look dir ru);
        fact "comment_ref" [ sym file; num l; sym ru; sym r ];
        if not (String.contains r '#') then
          fact "function_ref" [ sym file; num l; sym r ])
      s.refs;
    List.iter
      (fun ((l, x) : int * string) ->
        let xu = String.capitalize_ascii x in
        ignore (look dir xu);
        fact "see_ref" [ sym file; num l; sym xu ])
      s.sees;
    if Filename.check_suffix file ".mli" && s.comments <> [] then
      match Ml_front.parse file text with
      | Ok (Ast.Signature sg) -> header_facts fact file text s.comments sg
      | _ -> () in
  List.iter
    (fun (ml : string) ->
      let mli = Filename.remove_extension ml ^ ".mli" in
      List.iter file_facts (List.filter exists [ ml; mli ]))
    files
