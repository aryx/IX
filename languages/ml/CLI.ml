(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See CLI.mli *)

type caps =
  < Cap.open_in; Cap.open_out; Cap.readdir; Cap.cwd; Cap.stdout; Cap.stderr >

let print = Console.print and eprint = Console.eprint

(* -h: how, by examples, each one as it runs *)
let help = {|usage: mini-ml [-m 5|7] [-S | -gas] [-o out] [-I dir] [-i] [-M] file.ml
       mini-ml [-m 5|7] [-S | -gas] [-o out] -start Unit|file.7|lib.a...
       mini-ml [-m 5|7] [-ld cmd... --] -o prog file.7... lib.a...
       mini-ml -pp file.ml
ocaml-light's ocamlopt's twin in behavior (-m 5: arm, the default; 7: arm64):
a unit to its object, x.5 (x.7) for mini-ld, another unit's names from its .mli
(or .ml) in the source's directory, then the -Is; -S its assembly instead, -gas
GNU's (arm, x.s); -start the program's start, initializing the units in their
order (weakly, mini-ld -h: a library's unit the program does not use is not
linked): those named, an object's own, a library's as its index has them; -o
prog, given only objects and libraries, writes prog.start.5 of their units,
then runs the linker on it and them, -ld's command (else mini-ld -m 5), as
ocamlopt runs ld; -i the toplevel's types, as ocamlopt -i; -M the units it
names. With
ocaml-light's stdlib (S=~/github/ocaml-light/stdlib) and a fact.ml:
  mini-ml -I $S -i fact.ml                    val fact : int -> int
  mini-ml -m 7 -I $S fact.ml                  fact.7
  mini-ml -m 7 -o fact lib_core.a fact.7 std_exit.7 runtime.7 libc.a
                                              fact.start.7, then mini-ld: fact
  languages/ml/tests/run.sh 7 $PWD/w fact.ml  the stdlib, the runtime, libc,
    compiled, linked by mini-ld, run: w/fact (the stdlib: kernels/ocaml-light.sh)
mlpp (plan_ml_bootstrap.md): -pp prints the file as OCaml, its [%bits "..."],
[%list e || x <- l; cond], opt |! or_else, type t = [%mli] and [@@deriving
show] rewritten, with # lines to the source's lines; compiling, mini-ml rewrites them first. For dune (the workspace's
mini-ml, built first; the .mli for type t = [%mli]):
  (preprocess (action (run %{bin:mini-ml} -pp %{input-file})))
  (preprocessor_deps (source_tree .))
Its classes (lib_core/commons/Prelude.mli): type 'a show = { show : 'a -> string }
[@@class], a class; let show_int : int show = ... [@@instance], an instance;
let print [%using: 'a show] (x : 'a) = ... show x ..., a function with a
constraint, whose calls don't write the dictionary: print [ 1; 2 ] is printed
print (show_list show_int) [ 1; 2 ], from the types. So -pp needs the other
units' interfaces, the stdlib's too (-I, or -L lib_core), and dune their files:
  (preprocess (action (run %{bin:mini-ml} -pp -L %{project_root}/lib_core %{input-file})))
  (preprocessor_deps (source_tree .) (source_tree %{project_root}/lib_core))
To debug: -dast the tree, -dscope the names, -dir the stack machine's code,
-dssa its SSA; -ssa compiles from it, -ssa-stack through it and back; -O all
of Opti's passes, -Otails... one each; -O3 every optimization (-O and
-ssa, the mkfiles' MLOPT), -O0 none; -unsafe-types, no type checker.
-dotnet: the units, in order, as a .NET assembly, fact.dll (or -o's) and its
runtimeconfig.json,
for mini-dotnet and Microsoft's dotnet (dotnet/Lower_il.mli; stages 1a to
1c: ints, floats, strings, records, variants, exceptions, match, functions
and closures, loops; the rest refused):
  mini-ml -dotnet fact.ml; mini-dotnet fact.dll
An error names the file and the line: fact.ml:2: this expression has type ...
|}

(* a text's tree: an interface for a .mli, else an implementation *)
let parse_text file text =
  let lexbuf = Lexing.from_string text in
  lexbuf.lex_curr_p <- { lexbuf.lex_curr_p with pos_fname = file };
  (* the file and the line a # line of mlpp's says *)
  let where () = Printf.sprintf "%s:%d" lexbuf.lex_curr_p.pos_fname lexbuf.lex_curr_p.pos_lnum in
  try
    if Filename.check_suffix file ".mli" then Ok (Ast.Signature (Parser.interface Lexer.token lexbuf))
    else Ok (Ast.Structure (Parser.implementation Lexer.token lexbuf))
  with
  (* menhir's parser's, mini-yacc's parser's and an action's *)
  | Parser.Error | Parsing.Parse_error -> Error (where () ^ ": syntax error")
  | Lexer.Error m -> Error (where () ^ ": " ^ m)

(* mlpp: its constructs rewritten into OCaml (Pp); a .ml's type t = [%mli]
 * read from its .mli *)
let rewrite (caps : < caps; .. >) file text tree =
  (* the .mli next to the file; for merlin's copy of an editor's buffer,
   * /tmp/merlinppXXXXXXx.ml, x.mli in the current directory, which is
   * the source's when dune configures merlin *)
  let mli_file () =
    let f = Filename.remove_extension file ^ ".mli" and base = Filename.basename file in
    if FS.read_opt caps (Fpath.v f) = None && String.starts_with ~prefix:"merlinpp" base && String.length base > 14 then
      Filename.remove_extension (String.sub base 14 (String.length base - 14)) ^ ".mli"
    else f
  in
  let mli () =
    let f = mli_file () in
    let rec decls (s : Ast.signature) =
      List.concat_map (fun (i : Ast.sig_item) -> match i.s with Stype ds -> ds | Smodule (_, MTsig s) -> decls s | _ -> []) s
    in
    match Option.map (fun t -> t, parse_text f t) (FS.read_opt caps (Fpath.v f)) with
    | Some (mli_text, Ok (Ast.Signature s)) -> Some { Pp.mli_file = f; mli_text; mli_decls = decls s }
    | _ -> None
  in
  try Ok (Pp.file ~file text tree ~mli) with Pp.Error (l, m) -> Error (Printf.sprintf "%s:%d: %s" file l m)

(* a file's text and tree; mlpp: its constructs rewritten first, the
 * rewritten text parsed again. Not yet its classes' dictionaries, which
 * need the names and the types (classes, below): so this is what
 * another unit reads of a unit, its [%using: ...] still there *)
let parse (caps : < caps; .. >) file =
  let f = Fpath.to_string file in
  match FS.read_opt caps file with
  | None -> Error (Printf.sprintf "cannot open %s" f)
  | Some text -> (
      match parse_text f text with
      | Error m -> Error m
      | Ok t -> (
          match rewrite caps f text t with
          | Error m -> Error m
          | Ok text' when text' == text -> Ok (text, t)
          | Ok text' -> (match parse_text f text' with Ok t -> Ok (text', t) | Error m -> Error m)))

(* a file of that name exactly, by its directory's names (read once):
 * on a file system that ignores case (macOS's), opening FS.ml opens
 * Fs.ml when that is the one there, another unit *)
let listed : (string, string list) Hashtbl.t = Hashtbl.create 16
let exists (caps : < caps; .. >) f =
  let f = Fpath.to_string f in
  let d = Filename.dirname f in
  let names =
    match Hashtbl.find_opt listed d with
    | Some names -> names
    | None ->
        let names = try List.map (fun (e : Sys_plan9.dir) -> e.name) (Sys_plan9.dirread caps d) with Unix.Unix_error _ -> [] in
        Hashtbl.replace listed d names;
        names
  in
  List.mem (Filename.basename f) names

(* OPTIMIZATION (interfaces' trees): a unit's .mli as its tree, kept
 * beside its object (X.mlitree, by the compile of X.ml, which reads its
 * own .mli), and read by the units compiled after it, found as the
 * summaries are, in the -I's (mkconfig's STDSUM: lib_core's build),
 * where they lexed and parsed the .mli each time (OCaml's .cmi keeps
 * the typed interface; this, its tree alone: the same tree as the
 * parse's, so an object is the same whether a unit's tree was there yet
 * or not, at a build's jobs' whim). A compile of a game's unit of 270
 * lines read 2,322 lines of interfaces, 96 million of its 289 million
 * instructions (plan_9pi_self_speed.md, 2026-11-23). Taken only for
 * the .mli's text it was made of (its digest), and whole (a write of
 * another job's, not yet ended, is not read: Marshal's size).
 * old: parse caps f, every time *)
let tree_magic = "mini-ml interface tree 1\n"
let tree_file name = name ^ ".mlitree"
(* the unit being compiled and where its object goes: its tree written there *)
let own_tree : (string * Fpath.t) option ref = ref None

let tree_of (s : string) (digest : string) : Ast.signature option =
  let n = String.length tree_magic and d = String.length digest in
  if String.length s > n + d + 1 && String.sub s 0 n = tree_magic && String.sub s n d = digest && s.[n + d] = '\n' then
    let o = n + d + 1 in
    if String.length s >= o + Marshal.header_size && Marshal.total_size (Bytes.unsafe_of_string s) o = String.length s - o
    then Some (Marshal.from_string s o)
    else None
  else None

(* another unit's source, by module name: its .mli, else its .ml, in
 * the directories in order, its file's name lowercase or not; an
 * .mli's kept tree when there is one of its text *)
let loader (caps : < caps; .. >) dirs : Scope.loader =
 fun name ->
  let names = List.concat_map (fun ext -> [ String.uncapitalize_ascii name ^ ext; name ^ ext ]) [ ".mli"; ".ml" ] in
  let candidates = List.concat_map (fun d -> List.map (fun n -> Fpath.(d / n)) names) dirs in
  match List.find_opt (fun f -> exists caps f && FS.read_opt caps f <> None) candidates with
  | None -> None
  | Some f -> (
      Logs.info (fun m -> m "unit %s: %s" name (Fpath.to_string f));
      let mli = Fpath.has_ext ".mli" f in
      let digest = match FS.read_opt caps f with Some text when mli -> Digest.to_hex (Digest.string text) | _ -> "" in
      let kept =
        if not mli then None
        else List.find_map (fun d ->
            let t = Fpath.(d / tree_file name) in
            if exists caps t then Option.bind (FS.read_opt caps t) (fun s -> tree_of s digest) else None) dirs in
      match kept with
      | Some s -> Logs.info (fun m -> m "unit %s: its kept tree" name); Some (Ast.Signature s)
      | None ->
      match parse caps f with
      | Ok (_, src) ->
          (match !own_tree, src with
           | Some (own, objdir), Ast.Signature s when own = name ->
               let t = Fpath.(objdir / tree_file name) in
               Logs.info (fun m -> m "writing %s" (Fpath.to_string t));
               (* (a cache: where it cannot be written, -o /dev/null's
                * /dev, the compile goes on without it) *)
               (try FS.write caps t (tree_magic ^ digest ^ "\n" ^ Marshal_.to_string s [ Marshal.No_sharing ])
                with Sys_error e -> Logs.info (fun m -> m "%s not kept: %s" (Fpath.to_string t) e))
           | _ -> ());
          Some src
      | Error m -> raise (Resolve.Error (0, m)))

exception Rejected of string

(* mlpp: a unit's names resolved, and, when it or a unit it names has
 * classes, their dictionaries: found by Typing, written in the text by
 * Pp, and the unit read again from that text, where they are arguments
 * like the others. Its text, its tree, its names.
 * lenient, for -pp, whose output OCaml checks and merlin reads: the
 * text even with an error, which is then OCaml's, at its place. A
 * dictionary not found is written [%ocaml.error "no instance of ..."],
 * which OCaml reports there; a type error is OCaml's own (mini-ml's is
 * a warning: its definition may miss dictionaries). *)
let classes (caps : < caps; .. >) dirs ~lenient file text (items : Ast.structure) =
  let name = String.capitalize_ascii (Filename.remove_extension (Filename.basename file)) in
  let fail l m = raise (Rejected (Printf.sprintf "%s:%d: %s" file l m)) in
  try
    let scoped = Resolve.implementation ~implicit:true (loader caps dirs) name items in
    (* (no class: nothing was left out, the names are as written) *)
    if not (Resolve.has_classes () || Pp.has_classes ~file text items) then (Resolve.implicit := false; text, items, scoped)
    else begin
      ignore (Typing.unit_ name scoped);
      List.iter (fun (l, m) ->
        if lenient then eprint caps (Printf.sprintf "%s:%d: %s (mini-ml's type error: the definition's dictionaries may be missing)\n" file l m)
        else fail l m) (Typing.errors ());
      let dicts =
        List.map (fun (span, l, d) ->
          span, match d with Ok d -> d | Error m -> if lenient then Printf.sprintf "[%%ocaml.error %S]" m else fail l m) (Typing.dictionaries ())
      in
      let text' = Pp.classes ~file text (Structure items) dicts in
      if lenient then text', items, scoped
      else
      match parse_text file text' with
      | Ok (Structure items) -> text', items, Resolve.implementation ~implicit:false (loader caps dirs) name items
      | Ok (Signature _) -> assert false
      | Error m -> raise (Rejected (m ^ " (after mlpp's classes)"))
    end
  with
  | Resolve.Error (l, m) | Typing.Error (l, m) | Pp.Error (l, m) -> fail l m

(* mlpp: mini-ml -pp, the file as OCaml; a file mini-ml doesn't parse as
 * it is (dune runs it on a library's files), with a warning if it seems
 * to have constructs: OCaml rejects them, but mini-ml's error says why.
 * The same for a file whose names mini-ml doesn't resolve (no -I, or
 * what it doesn't compile yet), when no class is in sight: its classes'
 * dictionaries, if it needed any, are then OCaml's type errors *)
let preprocess (caps : < caps; .. >) dirs file text =
  match parse_text file text with
  | Error m ->
      if Pp.has_constructs text then eprint caps (Printf.sprintf "%s, left as it is (mlpp's constructs?)\n" m);
      Ok text
  | Ok tree -> (
      let again text' = if text' == text then Ok (text, tree) else match parse_text file text' with Ok t -> Ok (text', t) | Error m -> Error m in
      match (match rewrite caps file text tree with Ok text' -> again text' | Error m -> Error m) with
      | Error m -> Error m
      | Ok (text, (Signature _ as tree)) -> (try Ok (Pp.classes ~file text tree []) with Pp.Error (l, m) -> Error (Printf.sprintf "%s:%d: %s" file l m))
      | Ok (text, Structure items) -> (
          match classes caps dirs ~lenient:true file text items with
          | text, _, _ -> Ok text
          | exception Rejected m -> if Resolve.has_classes () || Pp.has_classes ~file text items then Error m else Ok text))

(* OPTIMIZATION (inline, across units): the summaries (Summary.mli) of
 * the units this one uses, those beside its object (its build's, which
 * its directory's .depend orders: a unit of another directory, a
 * library's or lib_core's, is not made again when that one changes,
 * and its copies would be stale), each of the text its .ml has now
 * (found as its interface is, in dirs); their places in the text made
 * negative, each unit's apart, with their types' answers
 * (Lower.immediates...): their small functions inlined here as this
 * unit's own (Lower.imports). A summary of another text, or none,
 * nothing inlined from that unit. (Every directory's: mini-doom's frame
 * 0.994, mini-ml 6% larger. lib_core's read too, tried 2026-10-27:
 * tiny-machine 0.93 but mini-ml compiling 1.03; Stdlib's few small
 * functions externals instead, plan_ml_speed.md's 4c.) A summary of
 * another directory, found in an -I's (mkconfig's STDSUM: lib_core's
 * build), its constants (Fold's) and codes (Lower.codes) alone, as
 * ocamlopt's .cmx found by -I; -depend's lines make the unit again when
 * that one is made.
 * old: another unit's .mli only *)
let summary_file name = name ^ ".inline"
let summaries (caps : < caps; .. >) objdir dirs name items =
  let find names dirs = List.find_map (fun f -> if exists caps f then FS.read_opt caps f else None)
      (List.concat_map (fun d -> List.map (fun n -> Fpath.(d / n)) names) dirs) in
  let source u = find [ String.uncapitalize_ascii u ^ ".ml"; u ^ ".ml" ] dirs in
  let current (s : Summary.t) src = s.digest = Digest.to_hex (Digest.string src) in
  let base = ref 0 in
  List.concat_map (fun u ->
    match Option.bind (find [ summary_file u ] [ objdir ]) Summary.of_string, source u with
    | None, Some src -> (
        match Option.bind (find [ summary_file u ] dirs) Summary.of_string with
        | Some s when current s src -> Fold.import s.constants; Lower.import_codes s.codes; []
        | _ -> [])
    | Some s, Some src when current s src ->
        Logs.info (fun m -> m "unit %s: its summary, to inline" u);
        let b = !base in
        base := b + String.length src + 1;
        let sh ((x, y) : Ast.span) : Ast.span = (-(x + b) - 1, -(y + b) - 1) in
        let set h = List.iter (fun sp -> Hashtbl.replace h (sh sp) ()) in
        set Lower.immediates s.immediates;
        set Lower.string_eqs s.strings;
        set Lower.float_cmps s.floats;
        set Lower.big_chars s.big_chars;
        set Lower.big_int32s s.big_int32s;
        List.iter (fun (g, base) -> Hashtbl.replace Lower.min_max_aliases g base) s.min_max;
        Fold.import s.constants;
        Lower.import_codes s.codes;
        List.map (fun (e : Summary.entry) -> { e with body = Summary.respan sh e.body }) s.entries
    | _ -> [])
    (List.filter (fun u -> u <> name) (Summary.uses items))

(* the unit's summary, beside its object *)
let write_summary (caps : < caps; .. >) out file name items =
  let s : Summary.t = {
    digest = Digest.to_hex (Digest.string (FS.read caps file));
    entries = Lower.exports items;
    immediates = Typing.immediates (); strings = Typing.strings (); floats = Typing.floats ();
    big_chars = Typing.big_chars (); big_int32s = Typing.big_int32s ();
    min_max = Typing.min_max_globals ();
    constants = Fold.exports ();
    codes = Lower.codes ();
  } in
  let f = Fpath.(parent out / summary_file name) in
  Logs.info (fun m -> m "writing %s" (Fpath.to_string f));
  FS.write caps f (Summary.to_string s)

(* a typed unit as Lower's stack machine, before Opti: Fold's constants
 * at the machine's width, Typing's hints (none when unsafe), the
 * summaries of the units it names when inlining (objdir: where they
 * are written) *)
let lower (caps : < caps; .. >) ~unsafe (arch : Asm.arch) objdir dirs name items : Ir.unit_ =
  Fold.reset ();
  Fold.bits := (match arch with Arm -> 31 | Arm64 -> 63);
  Hashtbl.reset Lower.immediates;
  Hashtbl.reset Lower.string_eqs;
  Hashtbl.reset Lower.float_cmps;
  Hashtbl.reset Lower.big_chars;
  Hashtbl.reset Lower.big_int32s;
  Lower.reset_codes ();
  let set h = List.iter (fun sp -> Hashtbl.replace h sp ()) in
  if not unsafe then begin
    set Lower.big_chars (Typing.big_chars ());
    set Lower.big_int32s (Typing.big_int32s ())
  end;
  if not unsafe && !Lower.calls_whole then begin
    set Lower.immediates (Typing.immediates ());
    set Lower.string_eqs (Typing.strings ());
    set Lower.float_cmps (Typing.floats ());
    Hashtbl.reset Lower.min_max_aliases;
    List.iter (fun (g, base) -> Hashtbl.replace Lower.min_max_aliases g base)
      (Typing.min_max_globals ());
    if !Lower.inline_most > 0 then Lower.imports (summaries caps objdir dirs name items)
  end;
  let items = if !Fold.on then Fold.items items else items in
  Lower.unit_ name items

(* the assembly into the object, through mini-asm's parser *)
let gas = ref false

(* -g: the values' types described in the object, for mini-acid *)
let debug = ref false

(* -project: the project's top, from here (mkconfig's $TOP): the object
 * names its source by its path from there (Asm.in_project) *)
let project = ref ""

let output (caps : < caps; .. >) mach ~listing ~out ~file ~acid text =
  if listing then print caps text
  else
    let obj : Asm.obj = Parser_asm.parse caps (Gen.arch mach) file text in
    (* -g: the file by its path in ix, its digest for the runtime to
     * check /src's copy by (Lines_ml.source) *)
    let name = if !debug then Lines_ml.source caps file else Fpath.to_string file in
    let acid = if !debug then acid @ [ Acid_ml.source name (Digest.to_hex (Digest.string (FS.read caps file))) ] else acid in
    let obj =
      { (Lines_ml.add caps file name text obj) with
        acid; file = Asm.in_project caps !project file } in
    Logs.info (fun m -> m "writing %s" (Fpath.to_string out));
    if !gas then FS.write caps out (Gas.obj obj) else Asm.save caps out obj

(* -depend's way when a unit's names do not resolve: those it names
 * from its tokens, as ocamldep, a capitalized name before a dot
 * (Unit.x, Unit.(e)), after open, a module's alias (module M = Unit),
 * and Stdlib, opened in every unit: the types' too, more than the
 * values whose summaries it reads (a lexer's error: the names before) *)
let named_units text =
  let lexbuf = Lexing.from_string text in
  let us = ref [ "Stdlib" ] in
  let add u = if not (List.mem u !us) then us := u :: !us in
  let rec go (p3 : Parser.token) (p2 : Parser.token) (p1 : Parser.token) =
    match Lexer.token lexbuf with
    | Parser.EOF -> ()
    | t ->
        (match p3, p2, p1, t with
         | _, _, Parser.UIDENT u, Parser.DOT
         | _, _, Parser.OPEN, Parser.UIDENT u
         | Parser.MODULE, Parser.UIDENT _, Parser.EQUAL, Parser.UIDENT u -> add u
         | _ -> ());
        go p2 p1 t
  [@@tailrec] in
  (try go Parser.EOF Parser.EOF Parser.EOF with _ -> ());
  !us

(* the same from a grammar's or a lexer's text (a unit mini-yacc or
 * mini-lex makes, not there before the build): its capitalized words
 * before a dot or after open, comments' too. old: before a dot only:
 * mini-cc's Lexer (open Pre) ordered otherwise than once it was made *)
let named_words text =
  let n = String.length text in
  let ident c = c = '_' || c = '\'' || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') in
  let opened i =
    let k = ref (i - 1) in
    while !k >= 0 && (text.[!k] = ' ' || text.[!k] = '\t' || text.[!k] = '\n') do decr k done;
    !k >= 3 && String.sub text (!k - 3) 4 = "open" && (!k = 3 || not (ident text.[!k - 4])) in
  let rec go i acc =
    if i >= n then acc
    else if text.[i] >= 'A' && text.[i] <= 'Z' && (i = 0 || not (ident text.[i - 1])) then begin
      let j = ref i in
      while !j < n && ident text.[!j] do incr j done;
      let named = (!j < n && text.[!j] = '.') || opened i in
      go !j (if named then String.sub text i (!j - i) :: acc else acc)
    end else go (i + 1) acc
  [@@tailrec] in
  go 0 [ "Stdlib" ]

(* -depend obj Unit...: a directory's .depend (mkfiles/depend.rc), mk's
 * line for each unit and each other of those given whose values it
 * names (Summary.uses, its names resolved), so that mk makes a unit
 * after those whose summaries it reads; each unit's file the first
 * dir's (-I's order) .ml, else .mly or .mll. One run for all of them.
 * A unit of another directory whose summary an -I has, with constants:
 * a line on that file, ocamldep -native's on a .cmx (a lib_core unit's
 * made again, the unit too). A unit with a .mli beside its .ml: a line
 * on it, as ocamldep's on the .cmi, since the compile reads it (an
 * interface's change alone made nothing again).
 * old: depend.rc's loops, an ls for each unit and dir, then mini-ml
 * -uses for each file: 2 s for play's 39 units, 1.6 of them the
 * processes; a unit whose names did not resolve, no line *)
(* a directory's entries' names, none if it cannot be read *)
let readdir (_caps : < Cap.readdir; .. >) (d : string) : string list =
  (* nosemgrep: use-caps *)
  match Sys.readdir d with a -> Array.to_list a | exception Sys_error _ -> []

(* (-part K/N: the lines of the K-th of N parts of the units only, the
 * parts in the units' order, so that N runs side by side, a core
 * each, print together what one run prints: depend.rc's, on a machine
 * of several cores. lib_core's 110 units were 5 s of one process
 * before mk's first recipe, on mini-9pi) *)
let depend (caps : < caps; .. >) obj dirs units (k, n) =
  let count = List.length units in
  let mine = List.filteri (fun i _ -> i >= (k - 1) * count / n && i < k * count / n) units in
  let find ext u =
    List.find_map (fun d ->
      let f = Fpath.(d / (u ^ ext)) in
      Option.map (fun text -> f, text) (FS.read_opt caps f)) dirs in
  List.iter (fun u ->
    (match find ".ml" u with
     | Some (f, _) ->
         let mli = Fpath.set_ext ".mli" f in
         if exists caps mli then
           print caps
             (Printf.sprintf "%s/%s.$O: %s\n" obj u (Fpath.to_string mli))
     | None -> ());
    let names =
      match find ".ml" u with
      | Some (f, text) -> (
          let file = Fpath.to_string f in
          match parse caps f with
          | Ok (text', Ast.Structure items) -> (
              match classes caps (Fpath.parent f :: dirs) ~lenient:false file text' items with
              | _, _, scoped -> Summary.uses scoped
              | exception _ -> named_units text)
          | _ -> named_units text
          | exception _ -> named_units text)
      | None -> (
          match find ".mly" u, find ".mll" u with
          | Some (_, text), _ | None, Some (_, text) -> named_words text
          | None, None -> []) in
    List.iter (fun n ->
      if n <> u && List.mem n units then
        print caps (Printf.sprintf "%s/%s.$O: %s/%s.$O\n" obj u obj n)
      else if n <> u then
        match List.find_opt (fun d -> exists caps Fpath.(d / summary_file n)) dirs with
        | Some d -> (
            let f = Fpath.(d / summary_file n) in
            match Option.bind (FS.read_opt caps f) Summary.of_string with
            | Some s when s.constants <> [] ->
                print caps (Printf.sprintf "%s/%s.$O: %s\n" obj u (Fpath.to_string f))
            | _ -> ())
        | None -> ())
      (List.sort_uniq compare names))
    mine

(* -start's units: a library's (.a) its members' of ML, in their order,
 * from its index alone (Library_file); an object's (x.7) its own, from
 * its first value alone (Asm.source); a name as it is. A unit of C (the
 * runtime, libc's) none. The same list as the link's, so that the two
 * do not disagree.
 * old: the names alone, each program's mkfile listing them again
 * (mkfiles/units.rc, lib.a.units, mkconfig's STD and COMMONS) *)
let start_units (caps : < Cap.open_in; .. >) (args : string list) : string list =
  let of_source (src : string) : string option =
    if Filename.check_suffix src ".ml" then
      Some (String.capitalize_ascii (Filename.remove_extension (Filename.basename src)))
    else None in
  (* (each unit with its source, and whether an object gave it, not a
   * library; a name given, a unit of no file) *)
  let units = List.concat_map (fun (a : string) ->
    if Filename.check_suffix a ".a" then
      List.filter_map (fun src -> Option.map (fun u -> (u, src, false)) (of_source src))
        (Library_file.read_sources caps (Fpath.v a))
    else if String.contains a '.' then
      let src = Fpath.to_string (Asm.source caps (Fpath.v a)) in
      Option.to_list (Option.map (fun u -> (u, src, true)) (of_source src))
    else [ (a, "", true) ]) args in
  (* a unit once, where it is known which one mini-ld links. A
   * library's member given again as an object, the same source, for the
   * link to take it whatever names it (mini-node's Js_compile): at its
   * first place, its library's order. Another unit of the same name,
   * given as an object (quake's Physics, lib_playground/apis's): the
   * object's place, mini-ld loading every object and taking a member
   * only for a name still undefined. Two libraries' units of one name
   * (troff's Fill, lib_graphics's), which mini-ld takes is not known
   * here: both places, as before, the one linked started at each (its
   * own after what it reads; troff's Fill started at lib_graphics's
   * place alone read troff's units not yet started, a crash).
   * old: units.rc's names, then the program's: quake's Physics started
   * twice, at apis's place and at its own *)
  let objects = Hashtbl.create 64 in
  List.iter (fun ((u, src, o) : string * string * bool) -> if o then Hashtbl.replace objects u src) units;
  let seen = Hashtbl.create 64 in
  List.filter_map (fun ((u, src, o) : string * string * bool) ->
    let other_object = (not o) && (match Hashtbl.find_opt objects u with Some s -> s <> src | None -> false) in
    if Hashtbl.mem seen (u, src) || other_object then None
    else (Hashtbl.replace seen (u, src) (); Some u)) units

(* what mini-ml links rather than compiles: an object or a library *)
let linked (f : string) : bool =
  List.exists (fun x -> Filename.check_suffix f x) [ ".a"; ".5"; ".7" ]

(* -o prog: the linker run in this process's place, with the start
 * first, then the files as given: -ld's command, its words up to --
 * (mkconfig's LINKER, with its flags), else this program's name with ld
 * for ml (mini-ml's mini-ld, the card's ml's ld), given -m. Exec, not fork and wait: on mini-9pi a
 * fork copies mini-ml's memory, and nothing is left to do here; the
 * linker's status is the command's.
 * (a name with no / looked for in $PATH, as a shell does) *)
let link (caps : < Cap.exec; Cap.env; Cap.stdout; Cap.stderr; .. >) (me : string) mach (ld : string list) ~(out : string) (start : string) (files : string list) : int =
  let cmd =
    if ld <> [] then ld
    else
      let base = Filename.basename me in
      let n = String.length base in
      let name = if n >= 2 && String.sub base (n - 2) 2 = "ml" then String.sub base 0 (n - 2) ^ "ld" else "mini-ld" in
      let ld = if String.contains me '/' && name <> "mini-ld" then Filename.concat (Filename.dirname me) name else name in
      [ ld; "-m"; (match Gen.arch mach with Arm -> "5" | Arm64 -> "7") ] @ (if !project = "" then [] else [ "-project"; !project ]) in
  match cmd with
  | [] -> failwith "-ld: no command"
  | prog :: args ->
      let argv = Array.of_list (prog :: args @ [ "-o"; out; start ] @ files) in
      let candidates =
        if String.contains prog '/' then [ prog ]
        else
          let path = try CapSys.getenv caps "PATH" with Not_found -> "/bin:/usr/bin" in
          List.map (fun d -> Filename.concat (if d = "" then "." else d) prog) (String.split_on_char ':' path) in
      Logs.info (fun m -> m "run %s" (String.concat " " (Array.to_list argv)));
      flush_all ();
      List.iter (fun f -> try CapUnix.execv caps f argv with Unix.Unix_error _ -> ()) candidates;
      failwith (prog ^ ": not found")

let usage = "usage: mini-ml [-m 5|7] [-S] [-o out] [-I dir] file.ml | -start Unit... | [-ld cmd... --] -o prog file.7... lib.a...   (-h: how)"

let main (caps : < caps; Cap.exec; Cap.env; .. >) (argv : string array) : int =
  let dast = ref false and dscope = ref false and dir = ref false and listing = ref false and start = ref false and deps = ref false and opti = ref [] and dssa = ref false and ssa = ref false and ssa_stack = ref false in
  let show_types = ref false and unsafe = ref false and pp = ref false and depends = ref "" and part = ref "1/1" in
  let dotnet = ref false in
  let mach = ref Gen.arm and out = ref "" and incs = ref [] and libs = ref [] and files = ref [] in
  let options = Logging.flags @ [
    "-m", Arg.String (function "5" -> mach := Gen.arm | "7" -> mach := Gen.arm64 | m -> raise (Arg.Bad ("-m " ^ m ^ ": 5 or 7"))), " 5|7: arm or arm64";
    "-o", Arg.Set_string out, " out: the object's name";
    "-project", Arg.Set_string project, " dir: the project's top, the object naming its source from it";
    "-I", Arg.String (fun d -> incs := d :: !incs), " dir: where the other units' interfaces are";
    (* mlpp: for a dune file, whose -pp of a unit with classes needs them all *)
    "-L", Arg.String (fun d -> libs := d :: !libs), " dir: ix's lib_core: -I its stdlib's directories (units.txt) and commons/";
    "-S", Arg.Set listing, " the assembly, printed";
    "-gas", Arg.Set gas, " GNU's assembly, for gcc";
    "-g", Arg.Set debug, " the values' types in the object, for mini-acid (mini-ld -g: the program's .acid)";
    "-i", Arg.Set show_types, " the values' types, printed";
    "-M", Arg.Set deps, " the units the file names, printed";
    "-depend", Arg.Set_string depends, " obj: the Units given, mk's order of their objects, printed (mkfiles/depend.rc)";
    "-part", Arg.Set_string part, " K/N: with -depend, the K-th of N parts of the Units only (1 the first)";
    "-start", Arg.Set start, " the start object of the units named, or of the objects' and libraries' given";
    "-unsafe-types", Arg.Set unsafe, " no type checking";
    (* mlpp: *)
    "-pp", Arg.Set pp, " the file after mlpp ([%bits], deriving), printed";
    "-O", Arg.Unit (fun () -> opti := List.map fst Opti.passes; Fold.on := true), " every pass of opti/ (-Oname: one), and Fold's";
    (* the mkfiles' (mkconfig's MLOPT): what is added later comes with it.
     * -inline 24: against 16, mini-quake 4.2% fewer instructions over 61
     * frames, mini-doom 1.9%, mini-ml compiling 0.4%, the programs 3% to
     * 6% larger; 32 gains about 1% more for 8% to 9% larger
     * (plan_ml_speed.md, tests/inline_limit.sh). old: -inline 16 *)
    "-O3", Arg.Unit (fun () -> opti := List.map fst Opti.passes; Fold.on := true; ssa := true; Lower.inline_most := 24), " every optimization: -O, -ssa, -inline 24";
    "-O0", Arg.Unit (fun () -> opti := []; Fold.on := false; ssa := false), " none: the stack machine's code as Lower makes it";
    "-no-fold", Arg.Clear Fold.on, " no constant folded (Fold): a toplevel constant read from its global";
    "-ssa", Arg.Set ssa, " compiled from the SSA form";
    "-inline", Arg.Set_int Lower.inline_most, " n: -ssa: a known function of n nodes or fewer copied where it is called (0: none)";
    "-calls", Arg.Unit (fun () -> Lower.strings_in_place := false; Lower.floats_in_place := false; Lower.ints_in_place := false; Emit.alloc_in_place := false; Lower.calls_whole := false),
    " a string's byte and length, a float's arithmetic and a block's allocation by calls of the runtime, not in place; an unknown function an argument at a time";
    "-linear-matches", Arg.Clear Lower.switches, " a match's constructors tested one after the other, no jump table";
    "-own-slots", Arg.Clear Alloc.share_slots, " -ssa: a slot of the frame for each value in memory, none shared";
    "-by-uses", Arg.Clear Alloc.by_density, " -ssa: the registers to the most used values, not the densest (Alloc)";
    "-full-frames", Arg.Clear Emit.small_frames, " -ssa: every function a frame on the value stack and its link saved";
    "-tagged-ints", Arg.Clear Untag.on, " -ssa: every integer tagged, none untagged in a register (Untag)";
    "-no-cse", Arg.Clear Cse.on, " -ssa: a computation made twice made twice (Cse)";
    "-no-licm", Arg.Clear Licm.on, " -ssa: a loop's invariants made at each turn (Licm)";
    "-no-split", Arg.Clear Alloc.split_on, " -ssa: a value live across a call in memory, not in a register loaded back after it (Alloc)";
    "-boxed-floats", Arg.Clear Unbox.on, " -ssa: every float a block, none a double in a register (Unbox)";
    "-ssa-stack", Arg.Set ssa_stack, " through the SSA form and back";
    "-dast", Arg.Set dast, " dump the tree";
    "-dscope", Arg.Set dscope, " dump the names, resolved";
    "-dir", Arg.Set dir, " dump the stack machine's code";
    "-dssa", Arg.Set dssa, " dump the SSA form";
    "-dotnet", Arg.Set dotnet, " the unit as a .NET assembly (file.dll)";
    "-h", Arg.Unit (fun () -> raise (Arg.Help "")), " how, by examples";
  ] @ List.map (fun (pass, _) -> "-O" ^ pass, Arg.Unit (fun () -> opti := pass :: !opti), "") Opti.passes in
  (* -ld cmd... --: -o prog's linker, its words (else mini-ld -m ...,
   * ld for the card's ml), taken out before the options are read *)
  let ld, argv =
    let rec split before = function
      | "-ld" :: rest ->
          let rec upto cmd = function
            | "--" :: after -> (List.rev cmd, List.rev_append before after)
            | w :: more -> upto (w :: cmd) more
            | [] -> failwith "-ld cmd... --: no --" in
          upto [] rest
      | a :: rest -> split (a :: before) rest
      | [] -> ([], List.rev before) in
    let ld, l = split [] (Array.to_list argv) in
    (ld, Array.of_list l) in
  match Arg.parse_argv argv options (fun f -> files := f :: !files) usage with
  | exception Arg.Help _ -> print caps help; 0
  | exception Arg.Bad m -> eprint caps m; 2
  | () ->
  if !gas then mach := Gen.gnu !mach;
  (* (-O3 with -gas: opti's passes alone) *)
  if !gas && !ssa && List.mem "-O3" (Array.to_list argv) then ssa := false;
  if !gas && !ssa then failwith "-ssa: not with -gas (gcc's calls of C)";
  (* (inlining with ssa's back end only: Lower.inline_most) *)
  if not !ssa then Lower.inline_most := 0;
  let path s = match FS.path s with Ok p -> p | Error m -> failwith m in
  let ext = match Gen.arch !mach with _ when !gas -> ".s" | Arm -> ".5" | Arm64 -> ".7" in
  let outfile file = if !out <> "" then path !out else Fpath.set_ext ext (Fpath.base file) in
  let fail m = eprint caps (m ^ "\n"); 1 in
  (* -L: the directories of its units.txt's lines, core/Stdlib, and
   * commons; the directory from here or from one above (dune names it
   * from the workspace, and merlin runs -pp in the source's directory) *)
  let root d =
    let rec above d n = if n = 0 || FS.read_opt caps (path (Filename.concat d "units.txt")) <> None then d else above (Filename.concat ".." d) (n - 1) in
    if Filename.is_relative d then above d 8 else d in
  let lib d =
    let d = root d in
    let units = String.split_on_char '\n' (match FS.read_opt caps (path (Filename.concat d "units.txt")) with Some t -> t | None -> "") in
    let dirs = List.filter_map (fun u -> if u = "" || u.[0] = '#' then None else Some (Filename.dirname u)) units in
    Logs.info (fun m -> m "-L %s: %s/units.txt's directories, and commons/" d d);
    List.map (Filename.concat d) (List.sort_uniq compare dirs @ [ "commons" ])
  in
  match List.rev !files, List.map path (List.rev !incs @ List.concat_map lib (List.rev !libs)) with
  | units, dirs when !depends <> "" ->
      let k, n = match String.split_on_char '/' !part with
        | [ k; n ] -> (try int_of_string k, max 1 (int_of_string n) with _ -> 1, 1)
        | _ -> 1, 1 in
      depend caps !depends dirs units (k, n); 0
  | args, _ when !start || (args <> [] && List.for_all linked args) ->
      let file = path "start.s" in
      (* (its functions ssa's with -ssa, as a unit's) *)
      let compile fns =
        let u : Ir.unit_ = { funcs = fns; data = [] } in
        if !ssa then Emit.unit_ (Gen.arch !mach) u else Gen.unit_ !mach u
      in
      (* -o prog and no -start: the start beside it (prog.start.7), then
       * the link *)
      let program = not !start in
      if program && !out = "" then failwith "-o prog: the program to link";
      let start_out = if program then path (!out ^ ".start" ^ ext) else outfile file in
      (match
         output caps !mach ~listing:(!listing && not program) ~out:start_out ~file ~acid:[]
           (Gen.startup !mach compile (start_units caps args))
       with
       | () when program -> link caps (Array.get argv 0) !mach ld ~out:!out (Fpath.to_string start_out) args
       | () -> 0
       | exception Failure m -> fail ("mini-ml: " ^ m))
  (* -dotnet: the units, in order, into one assembly (named after -o,
   * else the last unit) *)
  | (_ :: _ as units), incs when !dotnet -> (
      (* (-L's dotnet/Runtime.ml first: Stdlib's externals of C, in ML
       * over .NET, which an external's call calls by its name) *)
      let runtime = List.map (fun (d : string) -> Filename.concat (root d) "dotnet/Runtime.ml") (List.rev !libs) in
      let name (f : string) = String.capitalize_ascii (Filename.remove_extension (Filename.basename f)) in
      let names_of (f : string) = match FS.read_opt caps (path f) with Some t -> named_units t | None -> [] in
      (* (-L's commons/, ix's own units, after the stdlib's: in the order
       * of what they name, each after those of commons/ it names, as
       * mkconfig's COMMONS has them) *)
      let commons (r : string) : (string * string) list =
        let d = Filename.concat r "commons" in
        let all = List.filter_map (fun (f : string) ->
            if Filename.check_suffix f ".ml" then Some (name f, Filename.concat d f) else None)
            (List.sort compare (readdir caps d)) in
        let deps = List.map (fun ((n, f) : string * string) -> (n, List.filter (fun (m : string) -> m <> n && List.mem_assoc m all) (names_of f))) all in
        let rec order (placed : string list) (left : (string * string) list) : (string * string) list =
          match List.partition (fun ((n, _) : string * string) -> List.for_all (fun (m : string) -> List.mem m placed) (List.assoc n deps)) left with
          | [], [] -> []
          | [], rest -> rest
          | ready, rest -> ready @ order (placed @ List.map fst ready) rest in
        order [] all in
      (* (-L's units the program names, and those they name, in
       * units.txt's order, before its own: the stdlib compiled with it,
       * as .NET has no library of ML's; Stdlib always) *)
      let lib_units =
        List.concat_map
          (fun (d : string) ->
            let r = root d in
            let lines = String.split_on_char '\n' (match FS.read_opt caps (path (Filename.concat r "units.txt")) with Some t -> t | None -> "") in
            (* (a unit of -L's dotnet/, same name: .NET's in place of it,
             * Marshal's) *)
            let file (u : string) =
              let own = Filename.concat r ("dotnet/" ^ Filename.basename u ^ ".ml") in
              if FS.read_opt caps (path own) <> None then own else Filename.concat r (u ^ ".ml") in
            List.filter_map (fun (u : string) -> if u = "" || u.[0] = '#' then None else Some (name u, file u)) lines
            @ commons r)
          (List.rev !libs) in
      let own = List.map name units in
      let rec needed (acc : string list) (todo : string list) : string list =
        match todo with
        | [] -> acc
        | n :: rest when List.mem n acc || List.mem n own -> needed acc rest
        | n :: rest -> (match List.assoc_opt n lib_units with Some f -> needed (n :: acc) (names_of f @ rest) | None -> needed acc rest) in
      let need = needed [] (List.concat_map names_of units) in
      (* (a unit's overlay, -L's dotnet/Unit_dotnet.ml, right after it:
       * its functions in place of the unit's, Lower_il.overlay) *)
      let overlay_of (n : string) =
        List.find_map
          (fun (d : string) ->
            let f = Filename.concat (root d) ("dotnet/" ^ n ^ "_dotnet.ml") in
            if FS.read_opt caps (path f) <> None then Some f else None)
          (List.rev !libs) in
      let need = need @ List.concat_map (fun (n : string) -> match overlay_of n with Some f -> needed [] (names_of f) | None -> []) need in
      let lib =
        List.concat_map
          (fun ((n, f) : string * string) ->
            if not (List.mem n need) then []
            else match overlay_of n with
              | Some o when not (List.exists (fun (u : string) -> Fpath.to_string (path u) = Fpath.to_string (path o)) units) -> [ f; o ]
              | _ -> [ f ])
          lib_units in
      (* (the runtime first, given or not: Stdlib's externals call it) *)
      let runtime = List.filter (fun (f : string) -> FS.read_opt caps (path f) <> None) runtime in
      let is_runtime (u : string) = List.exists (fun (f : string) -> Fpath.to_string (path u) = Fpath.to_string (path f)) runtime in
      let units = runtime @ lib @ List.filter (fun (u : string) -> not (is_runtime u)) units in
      let last = path (List.nth units (List.length units - 1)) in
      let out = if !out <> "" then path !out else Fpath.set_ext ".dll" (Fpath.base last) in
      let a = Lower_il.start (Fpath.to_string (Fpath.rem_ext (Fpath.base out))) in
      let rec go (seen : string list) (units : string list) : int =
        match units with
        | [] ->
            Logs.info (fun m -> m "writing %s" (Fpath.to_string out));
            FS.write caps out (Lower_il.finish a);
            FS.write caps (Fpath.set_ext ".runtimeconfig.json" out) Writer.runtime_config;
            0
        | f :: rest -> (
            let file = path f in
            let name = String.capitalize_ascii (Fpath.to_string (Fpath.rem_ext (Fpath.base file))) in
            (* (a class of each: two of one name, the runtime's included,
             * an assembly .NET refuses) *)
            if List.mem name seen then fail (f ^ ": a unit " ^ name ^ " already given (lib_core/dotnet/ has the runtime's)") else
            let () = Logs.info (fun m -> m "compiling %s to .NET" f) in
            match parse caps file with
            | Error m -> fail m
            | Ok (_, Ast.Signature _) -> fail (f ^ ": an interface, not a unit")
            | Ok (text, Ast.Structure items) -> (
                match classes caps (Fpath.parent file :: incs) ~lenient:false (Fpath.to_string file) text items with
                | exception Rejected m -> fail m
                | _, _, items -> (
                    Typing.keep := true;
                    match ignore (Typing.unit_ name items); Typing.checks items with
                    | exception Typing.Error (l, m) -> fail (Printf.sprintf "%s:%d: %s" (Fpath.to_string file) l m)
                    | _ -> (
                        match Lower_il.unit_ a name items with
                        | exception Il_code.Refused (l, m) -> fail (Printf.sprintf "%s:%d: %s" (Fpath.to_string file) l m)
                        | () ->
                            let n = String.length name in
                            if n > 7 && String.sub name (n - 7) 7 = "_dotnet" then Lower_il.overlay a name (String.sub name 0 (n - 7));
                            go (name :: seen) rest)))) in
      go [] units)
  (* mlpp: *)
  | [ f ], incs when !pp -> (
      match FS.read_opt caps (path f) with
      | None -> fail ("cannot open " ^ f)
      (* (the current directory too: the source's, for merlin's copy of a buffer, in /tmp) *)
      | Some text -> (match preprocess caps (Fpath.parent (path f) :: path "." :: incs) f text with Ok t -> print caps t; 0 | Error m -> fail m))
  | [ f ], incs -> (
      let file = path f in
      Logs.info (fun m ->
          m "compiling %s for %s, %s%s" f
            (match Gen.arch !mach with _ when !gas -> "gcc" | Arm -> "arm" | Arm64 -> "arm64")
            (if !ssa then "from the SSA form" else "from the stack machine's code")
            (if !opti = [] then "" else ", opti/'s " ^ String.concat " " (List.rev !opti)));
      match parse caps file with
      | Error m -> fail m
      | Ok (_, Ast.Signature items) ->
          if !dast then print caps (String.concat "\n" (List.map Ast.show_sig_item items) ^ "\n");
          0
      | Ok (text, Ast.Structure items) -> (
          let name = String.capitalize_ascii (Fpath.to_string (Fpath.rem_ext (Fpath.base file))) in
          (* its tree kept only when its object is written: -M, -i and
           * the dumps print and write nothing (the tree of a -M run
           * without -o went to the current directory) *)
          if not (!listing || !deps || !show_types || !dast || !dscope) then
            own_tree := Some (name, Fpath.parent (outfile file));
          match classes caps (Fpath.parent file :: incs) ~lenient:false (Fpath.to_string file) text items with
          | exception Rejected m -> fail m
          | _, tree, items -> (
              if !dast then print caps (String.concat "\n" (List.map Ast.show_item tree) ^ "\n");
              if !dscope then print caps (String.concat "\n" (List.map Scope.show_item items) ^ "\n");
              if !deps then print caps (String.concat " " (Resolve.units_named ()) ^ "\n");
              if !dast || !dscope || !deps then 0
              else
                match if !unsafe then [] else (let ts = Typing.unit_ name items in Typing.checks items; ts) with
                | exception Typing.Error (l, m) -> fail (Printf.sprintf "%s:%d: %s" (Fpath.to_string file) l m)
                | types when !show_types -> List.iter (fun (x, t) -> print caps (Printf.sprintf "val %s : %s\n" x t)) types; 0
                | _ ->
                match (fun u -> if !ssa_stack then Ssa_build.unit_ u else u)
                        (Opti.run !opti (lower caps ~unsafe:!unsafe (Gen.arch !mach) (Fpath.parent (outfile file)) (Fpath.parent file :: incs) name items)) with
                | exception Failure m -> fail (Printf.sprintf "%s: %s" (Fpath.to_string file) m)
                | u ->
                    if !dssa then List.iter (fun fn -> print caps (Ssa_build.show (Emit.ssa (Gen.arch !mach) fn))) u.funcs;
                    if !dir then
                      List.iter (fun (fn : Ir.func) ->
                        print caps (fn.name ^ ":\n" ^ String.concat "" (List.map (fun i -> "\t" ^ Ir.show i ^ "\n") fn.code))) u.funcs;
                    (* -ssa: the functions ssa's, the data simple's *)
                    let text () =
                      if !ssa then Emit.unit_ (Gen.arch !mach) u ^ Gen.unit_ !mach { u with funcs = [] }
                      else Gen.unit_ !mach u
                    in
                    match text () with
                    | exception Failure m -> fail (Printf.sprintf "%s: %s" (Fpath.to_string file) m)
                    | text ->
                        if !dir || !dssa then 0
                        else begin
                          let acid = if !debug && not !unsafe then Acid_ml.decls ~text (Typing.global_types ()) (Resolve.exceptions ()) else [] in
                          output caps !mach ~listing:!listing ~out:(outfile file) ~file ~acid text;
                          if !Lower.inline_most > 0 && not !listing then write_summary caps (outfile file) file name items;
                          0
                        end)))
  | _ -> eprint caps (usage ^ "\n"); 2
  | exception Failure m -> fail ("mini-ml: " ^ m)
