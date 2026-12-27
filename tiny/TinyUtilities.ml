(*s: tiny/TinyUtilities.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * testing:
 * tests/TinyUtilities_test.sh runs each utility and its
 * twin, mini-wc, mini-xd..., on the same arguments, and compares what
 * they print and their exit status: the twins' output is kept where it
 * costs nothing.
 *)
module TSys = TinyLibSystem
module Regex = TinyLibRegex (* grep's patterns *)
open Common
(*s: [[TinyUtilities]] shortcuts *)
let ( !! ) = Fpath.to_string
(*e: [[TinyUtilities]] shortcuts *)

(*****************************************************************************)
(* Types *)
(*****************************************************************************)

type caps = [%mli]

(*s: type [[TinyUtilities.filter]] *)
(* Each utility says in its type which capabilities it asks for, so that
 * the table shows what each may do: one that only prints takes
 * < Cap.stdout; .. >, and one that changes files takes
 * < Cap.stderr; Cap.open_out; .. >, printing only when it fails. A
 * filter reads its files or the standard input, prints, and reports
 * what failed. *)
type filter = < Cap.open_in; Cap.stdin; Cap.stdout; Cap.stderr >
(*e: type [[TinyUtilities.filter]] *)

type status = [%mli]

(*s: exception [[TinyUtilities.Usage]] *)
exception Usage
(*e: exception [[TinyUtilities.Usage]] *)

(*****************************************************************************)
(* Helpers *)
(*****************************************************************************)

(*s: function [[TinyUtilities.print]] *)
let print caps s = TSys.print caps s
(*e: function [[TinyUtilities.print]] *)
(*s: function [[TinyUtilities.complain]] *)
let complain caps tool s = TSys.eprint caps (tool ^ ": " ^ s ^ "\n")
(*e: function [[TinyUtilities.complain]] *)

(*s: function [[TinyUtilities.path]] *)
(* Makes the operands into paths, as a utility reads its arguments. They
 * are printed as Fpath.to_string() says them (a//b as a/b), and the
 * empty word is the utility's Failure. *)
let path (w : string) : Fpath.t =
  if w = "" then failwith "no file name" else Fpath.v w
(*e: function [[TinyUtilities.path]] *)
(*s: function [[TinyUtilities.paths_of]] *)
let paths_of ws = List.map path ws
(*e: function [[TinyUtilities.paths_of]] *)

(*s: function [[TinyUtilities.last_part]] *)
(* Returns what follows the last slash of a path. *)
let last_part (path : string) : string =
  match String.rindex_opt path '/' with
  | Some i -> String.sub path (i + 1) (String.length path - i - 1)
  | None -> path
(*e: function [[TinyUtilities.last_part]] *)

(*s: function [[TinyUtilities.quote]] *)
(* Returns a name as rc reads it back: between quotes, with a quote
 * doubled, when it is empty or has a space, a control character or a
 * quote. *)
let quote (name : string) : string =
  if name <> "" && not (String.exists (fun c -> c <= ' ' || c = '\'') name)
  then name
  else "'" ^ String.concat "''" (String.split_on_char '\'' name) ^ "'"
(*e: function [[TinyUtilities.quote]] *)

(*s: function [[TinyUtilities.options]] *)
let options (letters : string) (args : string list) : char list * string list =
  let rec go acc args =
    match args with
    | "--" :: rest -> acc, rest
    | a :: rest when String.length a > 1 && a.[0] = '-' ->
        let given = List.init (String.length a - 1) (fun i -> a.[i + 1]) in
        if List.for_all (fun c -> String.contains letters c) given
        then go (acc @ given) rest
        else raise Usage
    | _ -> acc, args in
  go [] args
(*e: function [[TinyUtilities.options]] *)

(*****************************************************************************)
(* Filters, each_input() *)
(*****************************************************************************)

(*s: function [[TinyUtilities.piece]] *)
(* [piece c n] returns what the channel gives next, up to n bytes,
 * without waiting for more, and "" at the end. [pieces c f] calls f on
 * each piece as soon as it is read, until the end. *)
let piece (c : Chan.i) (n : int) : string =
  let b = Bytes.make n ' ' in
  Bytes.sub_string b 0 (In_channel.input c.ic b 0 n)
(*e: function [[TinyUtilities.piece]] *)
(*s: function [[TinyUtilities.pieces]] *)
let pieces (c : Chan.i) (f : string -> unit) : unit =
  let b = Bytes.make 8192 ' ' in
  let rec go () =
    let n = In_channel.input c.ic b 0 8192 in
    if n > 0 then begin f (Bytes.sub_string b 0 n); go () end in
  go ()
(*e: function [[TinyUtilities.pieces]] *)

(*s: function [[TinyUtilities.lines]] *)
(* [lines c f] calls f on each line of c as soon as it is whole, without
 * its newline, and says whether a newline ended it: the last line may
 * have none. *)
let lines (c : Chan.i) (f : string -> bool -> unit) : unit =
  let rest = ref "" in
  pieces c (fun s ->
    let s = !rest ^ s in
    let rec go i =
      match String.index_from_opt s i '\n' with
      | Some j -> f (String.sub s i (j - i)) true; go (j + 1)
      | None -> rest := String.sub s i (String.length s - i) in
    go 0);
  if !rest <> "" then f !rest false
(*e: function [[TinyUtilities.lines]] *)

(*s: function [[TinyUtilities.named]] *)
(* [named name g] calls g, and puts the name before its Failure's
 * message. *)
let named name g = try g () with Failure m -> failwith (name ^ ": " ^ m)
(*e: function [[TinyUtilities.named]] *)

(*s: function [[TinyUtilities.each_input]] *)
(* A failure is reported as "name: reason" (an open's failure already
 * names its file). *)
let each_input caps tool (files : Fpath.t list) (f : Chan.i -> unit)
    : status =
  let one status run =
    try run (); status with Failure m -> complain caps tool m; 1 in
  if files = [] then
    one 0 (fun () -> named "stdin" (fun () -> f (TSys.stdin caps)))
  else
    files |> List.fold_left (fun status file ->
      one status (fun () ->
        TSys.with_open_in caps
          (fun c -> named !!file (fun () -> f c)) file)) 0
(*e: function [[TinyUtilities.each_input]] *)

(*s: function [[TinyUtilities.name_of]] *)
(* Returns the file a channel reads, None for the standard input. *)
let name_of (c : Chan.i) : Fpath.t option =
  match c.origin with Chan.File p -> Some p | _ -> None
(*e: function [[TinyUtilities.name_of]] *)

(*****************************************************************************)
(* cat, wc *)
(*****************************************************************************)

(*s: function [[TinyUtilities.cat]] *)
let cat (caps : < filter; .. >) args =
  let _, files = options "" args in
  each_input caps "cat" (paths_of files) (fun c ->
    pieces c (fun s -> print caps s; TSys.flush caps))
(*e: function [[TinyUtilities.cat]] *)

(*s: type [[TinyUtilities.counts]] *)
(* The counts so far, and whether the last byte counted was inside a
 * word, since the end of a piece can cut a word in two. *)
type counts = {
  mutable lines : int;
  mutable words : int;
  mutable bytes : int;
  mutable inword : bool;
}
(*e: type [[TinyUtilities.counts]] *)

(*s: function [[TinyUtilities.counts]] *)
let counts () = { lines = 0; words = 0; bytes = 0; inword = false }
(*e: function [[TinyUtilities.counts]] *)

(*s: function [[TinyUtilities.count]] *)
(* Adds a piece of the input to the counts. *)
let count c s =
  for i = 0 to String.length s - 1 do
    let k = Char.code s.[i] in
    if k = 10 then c.lines <- c.lines + 1;
    if k = 32 || (k >= 9 && k <= 13) then c.inword <- false
    else if not c.inword then begin c.words <- c.words + 1; c.inword <- true end
  done;
  c.bytes <- c.bytes + String.length s
(*e: function [[TinyUtilities.count]] *)

(*s: function [[TinyUtilities.wc]] *)
let wc (caps : < filter; .. >) args =
  let asked, files = options "lwc" args in
  let asked = if asked = [] then [ 'l'; 'w'; 'c' ] else asked in
  let report c name =
    let columns =
      List.filter (fun (letter, _) -> List.mem letter asked)
        [ 'l', c.lines; 'w', c.words; 'c', c.bytes ] in
    let columns = List.map (fun (_, n) -> Printf.sprintf "%7d" n) columns in
    print caps (String.concat " " (columns @ Option.to_list name) ^ "\n") in
  let total = counts () and files_counted = ref 0 in
  let status =
    each_input caps "wc" (paths_of files) (fun chan ->
      let c = counts () in
      pieces chan (count c);
      report c (Option.map Fpath.to_string (name_of chan));
      incr files_counted;
      total.lines <- total.lines + c.lines;
      total.words <- total.words + c.words;
      total.bytes <- total.bytes + c.bytes) in
  if !files_counted > 1 then report total (Some "total");
  status
(*e: function [[TinyUtilities.wc]] *)

(*****************************************************************************)
(* tail, tee, xd *)
(*****************************************************************************)

(*s: function [[TinyUtilities.lines_of]] *)
(* Returns the text from its nth line from the end, or from its nth line
 * (+n). tail is the one filter that reads all its input first: until
 * the end, it cannot know which lines are the last. *)
let lines_of from_end n s =
  (* The newline that ends the text starts no line. *)
  let nl = s <> "" && s.[String.length s - 1] = '\n' in
  let all =
    String.split_on_char '\n'
      (if nl then String.sub s 0 (String.length s - 1) else s) in
  let skip = if from_end then List.length all - n else n - 1 in
  match List.filteri (fun i _ -> i >= skip) all with
  | [] -> ""
  | kept -> String.concat "\n" kept ^ (if nl then "\n" else "")
(*e: function [[TinyUtilities.lines_of]] *)

(*s: function [[TinyUtilities.tail]] *)
let tail (caps : < filter; .. >) args =
  let from_end, n, files =
    match args with
    | "-n" :: n :: rest -> true, n, rest
    | [%s "-" ^ n] :: rest when n <> "" -> true, n, rest
    | [%s "+" ^ n] :: rest when n <> "" -> false, n, rest
    | _ -> true, "10", args in
  match int_of_string_opt n, files with
  | Some n, ([] | [ _ ]) when n >= 0 ->
      each_input caps "tail" (paths_of files) (fun (c : Chan.i) ->
        print caps (lines_of from_end n (In_channel.input_all c.ic)))
  | _ -> raise Usage
(*e: function [[TinyUtilities.tail]] *)

(*s: function [[TinyUtilities.tee]] *)
let tee (caps : < Cap.stdout; Cap.stderr; Cap.stdin; Cap.open_out; .. >) args =
  let _, files = options "" args in
  let status = ref 0 in
  let fds =
    List.concat_map (fun file ->
      try [ TSys.open_out caps file ]
      with Failure m ->
        complain caps "tee" (!!file ^ ": " ^ m); status := 1; [])
      (paths_of files) in
  (* The files are written as the input comes, several at once, so tee
   * keeps their descriptors. *)
  pieces (TSys.stdin caps) (fun s ->
    print caps s;
    TSys.flush caps;
    List.iter (fun fd -> TSys.write fd s) fds);
  List.iter TSys.close fds;
  !status
(*e: function [[TinyUtilities.tee]] *)

(*s: function [[TinyUtilities.character]] *)
(* Returns a byte as xd -c shows it, in three columns. *)
let character c =
  let k = Char.code c in
  if k = 9 then " \\t"
  else if k = 13 then " \\r"
  else if k = 10 then " \\n"
  else if k = 8 then " \\b"
  else if k < 32 || k >= 127 then Printf.sprintf " %02x" k
  else "  " ^ String.make 1 c
(*e: function [[TinyUtilities.character]] *)

(*s: function [[TinyUtilities.xd]] *)
(* xd prints 16 bytes a line after their address: as numbers of 4 bytes,
 * the last one filled with zeros, or each byte (-b), or each character
 * (-c). The bytes of a line not yet complete are kept from one piece to
 * the next. *)
let xd (caps : < filter; .. >) args =
  let flags, files = options "bc" args in
  let size, show =
    if List.mem 'c' flags then 1, (fun g -> character g.[0])
    else if List.mem 'b' flags then
      1, (fun g -> Printf.sprintf " %02x" (Char.code g.[0]))
    else
      4, (fun g ->
        " " ^ String.concat "" (List.init 4 (fun i ->
          if i < String.length g then Printf.sprintf "%02x" (Char.code g.[i])
          else "00"))) in
  let address a = Printf.sprintf "%07x " a in
  each_input caps "xd" (paths_of files) (fun c ->
    let pending = ref "" and addr = ref 0 in
    let line s =
      let groups =
        List.init ((String.length s + size - 1) / size) (fun j ->
          show
            (String.sub s (j * size) (min size (String.length s - (j * size)))))
      in
      print caps (address !addr ^ String.concat "" groups ^ "\n") in
    let rec whole_lines () =
      if String.length !pending >= 16 then begin
        line (String.sub !pending 0 16);
        addr := !addr + 16;
        pending := String.sub !pending 16 (String.length !pending - 16);
        whole_lines ()
      end in
    pieces c (fun s -> pending := !pending ^ s; whole_lines ());
    (* At the end comes the line shorter than 16, which is empty after a
     * text of whole lines, then the address alone. *)
    line !pending;
    print caps (address (!addr + String.length !pending) ^ "\n"))
(*e: function [[TinyUtilities.xd]] *)

(*s: function [[TinyUtilities.data2s]] *)
(* data2s name prints the standard input's bytes as assembly: the label
 * name, .byte lines of 16 bytes, then the label name_end. tiny-as then
 * puts the bytes of a file, such as a font, in an object. Plan 9's
 * data2s (principia's assemblers/misc/data2s.c) writes them as DATA
 * lines for its assemblers. *)
let data2s (caps : < filter; .. >) args =
  match args with
  | [ name ] ->
      print caps (name ^ ":\n");
      let count = ref 0 in
      let status =
        each_input caps "data2s" [] (fun c ->
          pieces c (fun s ->
            let b = Buffer.create (5 * String.length s) in
            String.iter (fun ch ->
              Buffer.add_string b
                (if !count mod 16 = 0 then "\t.byte\t" else ", ");
              Buffer.add_string b (string_of_int (Char.code ch));
              if !count mod 16 = 15 then Buffer.add_char b '\n';
              incr count) s;
            print caps (Buffer.contents b))) in
      if !count mod 16 <> 0 then print caps "\n";
      print caps (name ^ "_end:\n\t.align\t4\n");
      status
  | _ -> raise Usage
(*e: function [[TinyUtilities.data2s]] *)

(*****************************************************************************)
(* grep, sort *)
(*****************************************************************************)

(*s: function [[TinyUtilities.grep]] *)
(* grep prints the lines that match. -v prints those that do not, -i
 * ignores the letters' case, -n prints the lines' numbers, -c how many
 * lines match, and -l the files' names. The status is 0 when a line was
 * found. *)
let grep (caps : < filter; .. >) args =
  let flags, rest = options "vincl" args in
  match rest with
  | [] -> raise Usage
  | pattern :: files ->
      let fold s = if List.mem 'i' flags then String.lowercase_ascii s else s in
      let re = Regex.compile (fold pattern) in
      let named name = if List.length files > 1 then name ^ ":" else "" in
      let found = ref false in
      let status =
        each_input caps "grep" (paths_of files) (fun c ->
          let name = Option.map Fpath.to_string (name_of c) ||| "" in
          let count = ref 0 and number = ref 0 in
          lines c (fun line ended ->
            incr number;
            if Regex.matches re (fold line) <> List.mem 'v' flags then begin
              incr count;
              found := true;
              if not (List.mem 'c' flags || List.mem 'l' flags) then
                print caps
                  (named name
                   ^ (if List.mem 'n' flags then string_of_int !number ^ ": "
                      else "")
                   ^ line ^ (if ended then "\n" else ""))
            end);
          if List.mem 'c' flags then
            print caps (named name ^ string_of_int !count ^ "\n");
          if List.mem 'l' flags && !count > 0 then print caps (name ^ "\n")) in
      if status <> 0 then status else if !found then 0 else 1
(*e: function [[TinyUtilities.grep]] *)

(*s: function [[TinyUtilities.number_of]] *)
(* Returns the number a text starts with after blanks, a sign and
 * digits, or 0 when there is none. *)
let number_of text =
  let n = String.length text in
  let rec blanks i =
    if i < n && (text.[i] = ' ' || text.[i] = '\t') then blanks (i + 1)
    else i in
  let i = blanks 0 in
  let negative = i < n && text.[i] = '-' in
  let rec digits i acc =
    if i < n && text.[i] >= '0' && text.[i] <= '9' then
      digits (i + 1) ((acc * 10) + Char.code text.[i] - 48)
    else acc in
  let v = digits (if negative then i + 1 else i) 0 in
  if negative then - v else v
(*e: function [[TinyUtilities.number_of]] *)

(*s: function [[TinyUtilities.from_field]] *)
(* Returns a line from its field k on, skipping k times some blanks then
 * what is not blank. *)
let from_field k line =
  let n = String.length line in
  let rec skip i k =
    if k = 0 then i
    else begin
      let rec over p i = if i < n && p line.[i] then over p (i + 1) else i in
      let blank c = c = ' ' || c = '\t' in
      skip (over (fun c -> not (blank c)) (over blank i)) (k - 1)
    end in
  let i = skip 0 k in
  String.sub line i (n - i)
(*e: function [[TinyUtilities.from_field]] *)

(*s: function [[TinyUtilities.sort]] *)
(* sort prints the lines of all the inputs in order: by their bytes, or
 * with -n by the number they start with. +k sorts from field k (the
 * first is 0), -r reverses the order, and -u prints one of the lines
 * that the order says are equal. A line's key is made once, as a pair
 * that the sort compares, then the line itself, so that lines with
 * equal keys are in the order of their bytes. *)
let sort (caps : < filter; .. >) args =
  let flags, rest = options "nru" args in
  let field, files =
    match rest with
    | [%s "+" ^ (k : int)] :: l when k >= 0 -> k, l
    | [%s "+" ^ k] :: _ when k <> "" -> raise Usage
    | _ -> 0, rest in
  let all = ref [] in
  let status =
    each_input caps "sort" (paths_of files) (fun c ->
      lines c (fun line _ -> all := line :: !all)) in
  let key line =
    let text = from_field field line in
    if List.mem 'n' flags then (number_of text, "") else (0, text) in
  let keyed = List.map (fun line -> key line, line) !all in
  let order a b = if List.mem 'r' flags then compare b a else compare a b in
  let sorted = List.sort order keyed in
  (* With -u, a line whose key is the one before's is left out. *)
  let rec unique = function
    | (k1, l1) :: (k2, _) :: rest when k1 = k2 -> unique ((k1, l1) :: rest)
    | x :: rest -> x :: unique rest
    | [] -> [] in
  List.iter (fun (_, line) -> print caps (line ^ "\n"))
    (if List.mem 'u' flags then unique sorted else sorted);
  status
(*e: function [[TinyUtilities.sort]] *)

(*****************************************************************************)
(* Walkers, fold(), each_path() *)
(*****************************************************************************)

(*s: function [[TinyUtilities.entries]] *)
(* Returns a directory's entries, their names sorted. here() returns the
 * current directory's as paths, as ls and walk print them: a, not ./a. *)
let entries caps (dir : Fpath.t) : string list =
  List.sort compare (TSys.readdir caps dir)
(*e: function [[TinyUtilities.entries]] *)
(*s: function [[TinyUtilities.here]] *)
let here caps : Fpath.t list = List.map Fpath.v (entries caps (Fpath.v "."))
(*e: function [[TinyUtilities.here]] *)

(*s: function [[TinyUtilities.fold]] *)
let rec fold caps (p : Fpath.t) f =
  let (st : TSys.stat) = TSys.stat caps p in
  let is_dir = st.st_dir and size = st.st_size in
  f p is_dir size (fun () ->
    if is_dir then
      List.map (fun e -> fold caps (Fpath.add_seg p e) f) (entries caps p)
    else [])
(*e: function [[TinyUtilities.fold]] *)

(*s: function [[TinyUtilities.each_path]] *)
(* [each_path caps tool paths f] calls f on each path. A path that fails
 * is reported, and the status is then 1. *)
let each_path caps tool (paths : Fpath.t list) f : status =
  List.fold_left (fun status p ->
    try f p; status
    with Failure m -> complain caps tool (!!p ^ ": " ^ m); 1) 0 paths
(*e: function [[TinyUtilities.each_path]] *)

(*****************************************************************************)
(* ls, walk, du *)
(*****************************************************************************)

(*s: function [[TinyUtilities.ls]] *)
(* ls prints a directory's entries, or a file's name, all sorted
 * together and quoted for rc. -l prints each with its kind (d for a
 * directory), its links and its size. The links say how many names the
 * file has: with more than one, the other names are the same file. *)
let ls (caps : < Cap.stdout; Cap.stderr; Cap.open_in; Cap.readdir; .. >) args =
  let flags, paths = options "l" args in
  let names = ref [] in
  let status =
    if paths = [] then begin names := here caps; 0 end
    else
      each_path caps "ls" (paths_of paths) (fun p ->
        let (st : TSys.stat) = TSys.stat caps p in
        names :=
          (if st.st_dir then List.map (Fpath.add_seg p) (entries caps p)
           else [ p ])
          @ !names) in
  let long name =
    if not (List.mem 'l' flags) then ""
    else begin
      let (st : TSys.stat) = TSys.stat caps name in
      (if st.st_dir then "d" else "-")
      ^ Printf.sprintf "%4d%9d " (TSys.links caps name) st.st_size
    end in
  List.iter (fun name -> print caps (long name ^ quote !!name ^ "\n"))
    (List.sort compare !names);
  status
(*e: function [[TinyUtilities.ls]] *)

(*s: function [[TinyUtilities.walk]] *)
(* walk prints every path under a directory, a directory before what it
 * has. With no directory named, it walks the current one and prints the
 * paths without "./". *)
let walk
    (caps : < Cap.stdout; Cap.stderr; Cap.open_in; Cap.readdir; .. >) args =
  let _, paths = options "" args in
  let pre p _ _ entries = print caps (!!p ^ "\n"); ignore (entries ()) in
  if paths = [] then begin
    List.iter (fun e -> fold caps e pre) (here caps); 0
  end
  else
    each_path caps "walk" (paths_of paths) (fun p ->
      let (st : TSys.stat) = TSys.stat caps p in
      if st.st_dir then
        List.iter (fun e -> fold caps (Fpath.add_seg p e) pre) (entries caps p)
      else print caps (!!p ^ "\n"))
(*e: function [[TinyUtilities.walk]] *)

(*s: function [[TinyUtilities.du]] *)
(* du prints the kilobytes under each directory, after what it has; -a
 * prints each file too. *)
let du (caps : < Cap.stdout; Cap.stderr; Cap.open_in; Cap.readdir; .. >) args =
  let flags, paths = options "a" args in
  let paths = if paths = [] then [ Fpath.v "." ] else paths_of paths in
  each_path caps "du" paths (fun root ->
    ignore
      (fold caps root (fun p is_dir size entries ->
         let k =
           List.fold_left (fun a b -> a + b)
             (if is_dir then 0 else (size + 1023) / 1024) (entries ()) in
         if is_dir || p = root || List.mem 'a' flags then
           print caps (string_of_int k ^ "\t" ^ quote !!p ^ "\n");
         k)))
(*e: function [[TinyUtilities.du]] *)

(*****************************************************************************)
(* rm, mkdir, cp, mv, ln, touch *)
(*****************************************************************************)

(*s: function [[TinyUtilities.rm]] *)
(* rm -r removes a directory with what it has, its entries first. With
 * -f, a path that is not there is skipped silently and is not a
 * failure: a clean target's rm -f *.o leaves the glob as it is when
 * nothing matches. *)
let rm
    (caps : < Cap.stderr; Cap.open_in; Cap.readdir; Cap.open_out; .. >) args =
  let flags, paths = options "rf" args in
  if paths = [] then raise Usage;
  let paths = paths_of paths in
  let paths =
    if List.mem 'f' flags then List.filter (TSys.exists caps) paths
    else paths in
  each_path caps "rm" paths (fun root ->
    if List.mem 'r' flags then
      fold caps root (fun p _ _ entries ->
        ignore (entries ()); TSys.remove caps p)
    else TSys.remove caps root)
(*e: function [[TinyUtilities.rm]] *)

(*s: function [[TinyUtilities.mkdir]] *)
(* mkdir -p makes the directories above too, and does not complain when
 * the directory is there. *)
let mkdir (caps : < Cap.stderr; Cap.readdir; Cap.open_out; .. >) args =
  let flags, dirs = options "p" args in
  if dirs = [] then raise Usage;
  each_path caps "mkdir" (paths_of dirs) (fun dir ->
    if List.mem 'p' flags then begin
      (* It makes the directory above first, up to one that is there. *)
      let rec make d =
        if Filename.dirname d <> d && not (TSys.is_directory caps (path d))
        then begin make (Filename.dirname d); TSys.mkdir caps (path d) end in
      make !!dir
    end
    else TSys.mkdir caps dir)
(*e: function [[TinyUtilities.mkdir]] *)

(*s: function [[TinyUtilities.into_last]] *)
(* [into_last caps tool paths f] calls f from dest for each path but the
 * last. dest is the last path, or the source's name in it when the last
 * path is a directory. Several sources need a directory. *)
let into_last caps tool (paths : Fpath.t list) f : status =
  match List.rev paths with
  | dest :: sources when sources <> [] ->
      let into = TSys.is_directory caps dest in
      if List.length sources > 1 && not into then begin
        complain caps tool (!!dest ^ ": not a directory"); 1
      end
      else
        each_path caps tool (List.rev sources) (fun from ->
          f from (if into then Fpath.add_seg dest (last_part !!from) else dest))
  | _ -> raise Usage
(*e: function [[TinyUtilities.into_last]] *)

(*s: function [[TinyUtilities.resolved]] *)
(* Returns a path's names from the root, the current directory's first
 * when the path is relative, with "." dropped and ".." resolved by the
 * text. *)
let resolved caps (p : Fpath.t) =
  let p = !!p in
  let p =
    if p <> "" && p.[0] = '/' then p
    else !!(TSys.getcwd caps) ^ "/" ^ p in
  List.fold_left (fun acc n ->
      if n = "" || n = "." then acc
      else if n = ".." then (match acc with [] -> [] | _ :: r -> r)
      else n :: acc)
    [] (String.split_on_char '/' p)
(*e: function [[TinyUtilities.resolved]] *)

(*s: function [[TinyUtilities.cp]] *)
(* The copy is written a piece at a time as the file is read, so a file
 * of any size is copied in a little memory. A file copied onto itself
 * is refused, as Plan 9's cp does: opening the copy would empty the file
 * before it is read. Only the same path is seen; two names of one file
 * (ln) are not. *)
let cp
    (caps : < Cap.stderr; Cap.open_in; Cap.open_out; Cap.readdir; Cap.cwd; .. >)
    args =
  let _, paths = options "" args in
  into_last caps "cp" (paths_of paths) (fun from dest ->
    let (st : TSys.stat) = TSys.stat caps from in
    if st.st_dir then failwith "is a directory";
    if resolved caps from = resolved caps dest then failwith "the same file";
    (* It uses descriptors, not channels: each_path reports a failure
     * after the source's name, where a channel's open would name its
     * own file again. *)
    let src = TSys.open_in caps from in
    let fd =
      (try TSys.open_out caps dest
       with Failure m -> TSys.close src; failwith m) in
    let rec copy () =
      let s = TSys.read src 8192 in
      if s <> "" then begin TSys.write fd s; copy () end in
    copy ();
    TSys.close fd;
    TSys.close src)
(*e: function [[TinyUtilities.cp]] *)

(*s: function [[TinyUtilities.mv]] *)
let mv (caps : < Cap.stderr; Cap.readdir; Cap.open_out; .. >) args =
  let _, paths = options "" args in
  into_last caps "mv" (paths_of paths) (fun from dest ->
    TSys.rename caps from dest)
(*e: function [[TinyUtilities.mv]] *)

(*s: function [[TinyUtilities.ln]] *)
(* ln gives a file a second name. Its bytes are not copied, and a change
 * by one name is seen by the other. *)
let ln (caps : < Cap.stderr; Cap.readdir; Cap.open_out; .. >) args =
  let _, paths = options "" args in
  into_last caps "ln" (paths_of paths) (fun from dest ->
    TSys.link caps from dest)
(*e: function [[TinyUtilities.ln]] *)

(*s: function [[TinyUtilities.touch]] *)
let touch (caps : < Cap.stderr; Cap.open_in; Cap.open_out; .. >) args =
  let _, files = options "" args in
  if files = [] then raise Usage;
  each_path caps "touch" (paths_of files) (fun file ->
    TSys.touch caps file)
(*e: function [[TinyUtilities.touch]] *)

(*****************************************************************************)
(* Processes, ps, kill *)
(*****************************************************************************)

(*s: function [[TinyUtilities.ps]] *)
(* ps reads the processes from /dev/ps, or from the file given, a copy
 * of it. Each line there gives a process's pid, its parent's, its
 * state, its core (- when on none), its memory in KB and its command
 * line, in the scheduler's order. ps prints them by pid, in columns
 * under their names, the numbers to the right, and a program by its
 * name alone; -a prints its whole command line, as Plan 9's ps -a. *)
let ps (caps : < filter; .. >) args =
  let flags, files = options "a" args in
  let file =
    match files with
    | [] -> Fpath.v "/dev/ps" | [ f ] -> path f | _ -> raise Usage in
  let rows = ref [] in
  let status =
    each_input caps "ps" [ file ] (fun c ->
      lines c (fun line _ ->
        match String.split_on_char ' ' line with
        | pid :: parent :: state :: core :: kb :: cmd ->
            let cmd =
              if List.mem 'a' flags then String.concat " " cmd
              else match cmd with c :: _ -> last_part c | [] -> "" in
            rows := [ pid; parent; state; core; kb; cmd ] :: !rows
        | _ -> ())) in
  let pid row = int_of_string_opt (List.hd row) ||| 0 in
  let all =
    [ "PID"; "PARENT"; "STATE"; "CORE"; "KB"; "CMD" ]
    :: List.sort (fun a b -> compare (pid a) (pid b)) !rows in
  let width i =
    List.fold_left (fun w row -> max w (String.length (List.nth row i))) 0
      all in
  (* Each column but the last is padded to its width: STATE (the 3rd) on
   * the right, the numbers on the left. *)
  let cell i s =
    let pad = String.make (width i - String.length s) ' ' in
    if i = 2 then s ^ pad else pad ^ s in
  if status = 0 then
    List.iter (fun row ->
      print caps
        (String.concat " "
           (List.mapi (fun i s -> if i = 5 then s else cell i s) row)
         ^ "\n")) all;
  status
(*e: function [[TinyUtilities.ps]] *)

(*s: function [[TinyUtilities.kill]] *)
(* kill ends each process named by its pid, as a fault ends one. *)
let kill (caps : < Cap.stderr; Cap.kill; .. >) args =
  if args = [] then raise Usage;
  List.fold_left (fun status a ->
    match int_of_string_opt a with
    | Some pid when TSys.kill caps pid -> status
    | _ -> complain caps "kill" (a ^ ": no such process"); 1) 0 args
(*e: function [[TinyUtilities.kill]] *)

(*****************************************************************************)
(* The rest *)
(*****************************************************************************)

(*s: function [[TinyUtilities.pwd]] *)
let pwd (caps : < Cap.stdout; Cap.cwd; .. >) args =
  if args <> [] then raise Usage;
  print caps (!!(TSys.getcwd caps) ^ "\n");
  0
(*e: function [[TinyUtilities.pwd]] *)

(*s: function [[TinyUtilities.sleep]] *)
(* sleep takes seconds, and thousandths after a point: sleep .5 waits for
 * half a second. *)
let sleep (caps : < Cap.clock; .. >) args =
  match args with
  | [ a ] ->
      let whole, fraction = String_.cut '.' a ||| (a, "") in
      let thousandths = String.sub (fraction ^ "000") 0 3 in
      (match
         int_of_string_opt ("0" ^ whole), int_of_string_opt thousandths
       with
       | Some s, Some ms when ms >= 0 ->
           TSys.sleep caps ((s * 1000) + ms); 0
       | _ -> raise Usage)
  | _ -> raise Usage
(*e: function [[TinyUtilities.sleep]] *)

(*s: constant [[TinyUtilities.day_names]] *)
(* date prints the date as Plan 9's date writes it, in GMT: now, or the
 * seconds given since 2000-01-01, as the system counts them
 * (TinyLibSystem.time(), Unix's minus 946,684,800). -n prints the
 * seconds. *)
let day_names = [ "Sun"; "Mon"; "Tue"; "Wed"; "Thu"; "Fri"; "Sat" ]
(*e: constant [[TinyUtilities.day_names]] *)
(*s: constant [[TinyUtilities.month_names]] *)
let month_names =
  [ "Jan"; "Feb"; "Mar"; "Apr"; "May"; "Jun";
    "Jul"; "Aug"; "Sep"; "Oct"; "Nov"; "Dec" ]
(*e: constant [[TinyUtilities.month_names]] *)

(*s: function [[TinyUtilities.date]] *)
let date (caps : < Cap.stdout; Cap.clock; .. >) args =
  let flags, rest = options "n" args in
  let t =
    match rest with
    | [] -> TSys.time caps
    | [ [%view int_of_string_opt (Some t)] ] when t >= 0 -> t
    | _ -> raise Usage in
  if List.mem 'n' flags then print caps (string_of_int t ^ "\n")
  else begin
    let days = t / 86400 and secs = t mod 86400 in
    let leap y = (y mod 4 = 0 && y mod 100 <> 0) || y mod 400 = 0 in
    (*s: [[TinyUtilities.date()]] compute the year and the month *)
    (* The year, then the month, are taken off the days while they last. *)
    let rec year y d =
      let n = if leap y then 366 else 365 in
      if d < n then y, d else year (y + 1) (d - n) in
    let y, d = year 2000 days in
    let rec month m d lengths =
      match lengths with
      | n :: rest when d >= n -> month (m + 1) (d - n) rest
      | _ -> m, d in
    let m, d =
      month 0 d
        [ 31; (if leap y then 29 else 28); 31; 30; 31; 30;
          31; 31; 30; 31; 30; 31 ] in
    (*e: [[TinyUtilities.date()]] compute the year and the month *)
    let two n = (if n < 10 then "0" else "") ^ string_of_int n in
    (* 2000-01-01 was a Saturday. *)
    print caps
      (List.nth day_names ((days + 6) mod 7) ^ " " ^ List.nth month_names m
       ^ " " ^ (if d < 9 then " " else "") ^ string_of_int (d + 1) ^ " "
       ^ two (secs / 3600) ^ ":" ^ two (secs / 60 mod 60) ^ ":"
       ^ two (secs mod 60) ^ " GMT " ^ string_of_int y ^ "\n")
  end;
  0
(*e: function [[TinyUtilities.date]] *)

(*s: function [[TinyUtilities.number]] *)
let number s = match int_of_string_opt s with Some n -> n | None -> raise Usage
(*e: function [[TinyUtilities.number]] *)

(*s: function [[TinyUtilities.test]] *)
(* test answers a question about files, strings or numbers by its status
 * alone. Its arguments are an expression, read by recursive descent: -o
 * binds less than -a, which binds less than !.
 *
 *     either   := both [-o either]
 *     both     := negation [-a both]
 *     negation := ! negation | primary
 *     primary  := ( either ) | -e f | -f f | -d f | -s f | -n s | -z s
 *               | s = s | s != s | n -eq n (-ne -gt -lt -ge -le) | s
 *
 * The questions kept are those that tiny-kernel can answer: it has no
 * permissions and no times. The grammar decides before the words are
 * looked at, so test $x = a goes wrong when $x is -f or !. *)
let test (caps : < Cap.open_in; .. >) args =
  let rest = ref args in
  let peek () = match !rest with a :: _ -> Some a | [] -> None in
  let next () = match !rest with a :: l -> rest := l; a | [] -> raise Usage in
  (* Says whether the file is there and p is true of its stat. *)
  let file (p : TSys.stat -> bool) f =
    try p (TSys.stat caps (path f)) with Failure _ -> false in
  let comparison op =
    List.assoc_opt op [ "-eq", ( = ); "-ne", ( <> ); "-gt", ( > );
                        "-lt", ( < ); "-ge", ( >= ); "-le", ( <= ) ] in
  (* q is parsed even when p decides, since its words must be read. *)
  let rec either () =
    let p = both () in
    if peek () = Some "-o" then (ignore (next ()); let q = either () in p || q)
    else p
  and both () =
    let p = negation () in
    if peek () = Some "-a" then (ignore (next ()); let q = both () in p && q)
    else p
  and negation () =
    if peek () = Some "!" then begin ignore (next ()); not (negation ()) end
    else primary ()
  (*s: [[TinyUtilities.test()]] primary *)
  and primary () =
    match next () with
    | "(" -> let p = either () in if next () <> ")" then raise Usage; p
    | "-e" -> file (fun _ -> true) (next ())
    | "-f" -> file (fun st -> not st.st_dir) (next ())
    | "-d" -> file (fun st -> st.st_dir) (next ())
    | "-s" -> file (fun st -> st.st_size > 0) (next ())
    | "-n" -> next () <> ""
    | "-z" -> next () = ""
    | a -> begin
        match peek () with
        | Some "=" -> ignore (next ()); a = next ()
        | Some "!=" -> ignore (next ()); a <> next ()
        | Some [%view comparison (Some cmp)] ->
            ignore (next ());
            let m = number a and n = number (next ()) in
            cmp m n
        | _ -> a <> ""
      end in
  (*e: [[TinyUtilities.test()]] primary *)
  if args = [] then 1
  else begin
    let p = either () in
    if !rest <> [] then raise Usage;
    if p then 0 else 1
  end
(*e: function [[TinyUtilities.test]] *)

(*s: function [[TinyUtilities.bracket]] *)
(* The command [ is test with a last argument ], which it checks. *)
let bracket (caps : < Cap.open_in; .. >) args =
  match List.rev args with
  | "]" :: l -> test caps (List.rev l)
  | _ -> raise Usage
(*e: function [[TinyUtilities.bracket]] *)

(*s: function [[TinyUtilities.echo]] *)
let echo (caps : < Cap.stdout; .. >) args =
  let newline, words =
    match args with "-n" :: rest -> false, rest | _ -> true, args in
  print caps (String.concat " " words ^ (if newline then "\n" else ""));
  0
(*e: function [[TinyUtilities.echo]] *)

(*s: function [[TinyUtilities.seq]] *)
let seq (caps : < Cap.stdout; .. >) args =
  let first, step, last =
    match List.map number args with
    | [ l ] -> 1, 1, l
    | [ f; l ] -> f, 1, l
    | [ f; s; l ] -> f, s, l
    | _ -> raise Usage in
  if step = 0 then raise Usage;
  let rec go i =
    if (step > 0 && i <= last) || (step < 0 && i >= last) then begin
      print caps (string_of_int i ^ "\n"); go (i + step)
    end in
  go first;
  0
(*e: function [[TinyUtilities.seq]] *)

(*s: function [[TinyUtilities.basename]] *)
(* basename prints the last part of a path, without the suffix; -d
 * prints all but the last part. *)
let basename (caps : < Cap.stdout; .. >) args =
  let dir, args =
    match args with "-d" :: rest -> true, rest | _ -> false, args in
  let name, suffix =
    match args with [ n ] -> n, "" | [ n; s ] -> n, s | _ -> raise Usage in
  let last = last_part name in
  print caps
    ((if dir then
        (match String.rindex_opt name '/' with
         | Some i -> String.sub name 0 i
         | None -> ".")
      else if suffix <> "" && Filename.check_suffix last suffix then
        String.sub last 0 (String.length last - String.length suffix)
      else last) ^ "\n");
  0
(*e: function [[TinyUtilities.basename]] *)

(*s: type [[TinyUtilities.compared]] *)
(* cmp prints the first byte where two files differ, or the file that
 * ends first; -s gives only the status. The files are read a piece at a
 * time, side by side, since a compiler's output can be more than a
 * program's 1 MB on tiny-kernel. *)
type compared = Same_bytes | Differ_at of int | Ends_first of string * int
(*e: type [[TinyUtilities.compared]] *)

(*s: function [[TinyUtilities.cmp]] *)
let cmp (caps : < Cap.stdout; Cap.stderr; Cap.open_in; .. >) args =
  let flags, files = options "s" args in
  match files with
  | [ f1; f2 ] -> begin
      let f1 = path f1 and f2 = path f2 in
      (*s: [[TinyUtilities.cmp()]] compare *)
      (* pos bytes are the same so far; sa and sb are what was read past
       * them. *)
      let compare fa fb =
        let rec go pos sa sb =
          let sa = if sa = "" then piece fa 4096 else sa
          and sb = if sb = "" then piece fb 4096 else sb in
          let n = min (String.length sa) (String.length sb) in
          let rec first i =
            if i < n && sa.[i] = sb.[i] then first (i + 1) else i in
          let i = first 0 in
          if i < n then Differ_at (pos + i)
          else if n = 0 then
            (if sa = "" && sb = "" then Same_bytes
             else Ends_first (!!(if sa = "" then f1 else f2), pos))
          else
            go (pos + n) (String.sub sa n (String.length sa - n))
              (String.sub sb n (String.length sb - n)) in
        go 0 "" "" in
      (*e: [[TinyUtilities.cmp()]] compare *)
      (* An open's failure names its file: "cmp: f1: reason". *)
      match
        (try
           Some
             (TSys.with_open_in caps (fun fa ->
                TSys.with_open_in caps (compare fa) f2)
                f1)
         with Failure m -> complain caps "cmp" m; None)
      with
      | None -> 1
      | Some r ->
          let say s = if not (List.mem 's' flags) then print caps (s ^ "\n") in
          match r with
          | Same_bytes -> 0
          | Differ_at i ->
              say (Printf.sprintf "%s %s differ: char %d" !!f1 !!f2 (i + 1));
              1
          | Ends_first (f, n) ->
              say ("EOF on " ^ f ^ " after " ^ string_of_int n ^ " bytes"); 1
    end
  | _ -> raise Usage
(*e: function [[TinyUtilities.cmp]] *)

(*****************************************************************************)
(* The driver *)
(*****************************************************************************)

type utility = [%mli]

(*s: function [[TinyUtilities.utility]] *)
let utility name usage what run = { name; usage; what; run }
(*e: function [[TinyUtilities.utility]] *)

(*s: constant [[TinyUtilities.utilities]] *)
let utilities =
  [ utility "basename" "[-d] name [suffix]" "the last part of a path" basename;
    utility "cat" "[file ...]" "the files, one after the other" cat;
    utility "[" "expression ]" "test" bracket;
    utility "cmp" "[-s] file1 file2" "where two files differ" cmp;
    utility "cp" "from to | from ... dir" "files copied" cp;
    utility "data2s" "name" "the input's bytes as assembly, at a label"
      data2s;
    utility "date" "[-n] [seconds]"
      "the date, now or of seconds since 2000" date;
    utility "du" "[-a] [path ...]" "the kilobytes under each directory" du;
    utility "echo" "[-n] [word ...]" "the words" echo;
    utility "grep" "[-vincl] pattern [file ...]" "the lines that match" grep;
    utility "kill" "pid ..." "processes ended" kill;
    utility "ln" "old new | old ... dir" "second names for files" ln;
    utility "ls" "[-l] [path ...]" "a directory's entries, sorted" ls;
    utility "mkdir" "[-p] dir ..." "new directories" mkdir;
    utility "mv" "from to | from ... dir" "files renamed" mv;
    utility "ps" "[-a] [file]" "the processes, from /dev/ps" ps;
    utility "pwd" "" "the directory the process is in" pwd;
    utility "rm" "[-rf] path ..." "files removed" rm;
    utility "seq" "[first [step]] last" "the numbers from first to last" seq;
    utility "sleep" "seconds[.thousandths]" "nothing, for that long" sleep;
    utility "sort" "[-nru] [+field] [file ...]" "the lines in order" sort;
    utility "tail" "[-n N | -N | +N] [file]"
      "the last lines, or from line N" tail;
    utility "tee" "[file ...]" "the input, to the files too" tee;
    utility "test" "expression" "whether it is true, by the status" test;
    utility "touch" "file ..." "files written now, or made" touch;
    utility "walk" "[path ...]" "every path under a directory" walk;
    utility "wc" "[-lwc] [file ...]" "the lines, words and bytes" wc;
    utility "xd" "[-b | -c] [file ...]" "the bytes, in hexadecimal" xd ]
(*e: constant [[TinyUtilities.utilities]] *)

(*s: function [[TinyUtilities.find]] *)
let find name = List.find_opt (fun u -> u.name = name) utilities
(*e: function [[TinyUtilities.find]] *)

(*s: function [[TinyUtilities.help]] *)
let help () =
  "usage: tiny-utils name [arg ...]\n\
  \       name [arg ...]      (by a link named after the utility)\n"
  ^ String.concat "" (List.map (fun u ->
      let line = u.name ^ " " ^ u.usage in
      "  " ^ line ^ String.make (max 1 (32 - String.length line)) ' ' ^ u.what
      ^ "\n")
      utilities)
(*e: function [[TinyUtilities.help]] *)

(*s: function [[TinyUtilities.main]] *)
let main (caps : < caps; .. >) (argv : string array) : Exit.t =
  let status =
    match Array.to_list argv with
    | [] -> 1
    | arg0 :: args -> begin
        (* The utility is the name the program was run by, else its first
         * argument. *)
        let called = last_part arg0 in
        let name, args =
          match find called, args with
          | Some _, _ -> called, args
          | None, n :: rest -> n, rest
          | None, [] -> "", [] in
        match find name with
        | Some u -> begin
            try u.run (caps :> caps) args with
            | Usage ->
                TSys.eprint caps ("usage: " ^ u.name ^ " " ^ u.usage ^ "\n");
                1
            | Failure m -> complain caps u.name m; 1
          end
        | None when name = "-h" || name = "--help" ->
            TSys.print caps (help ()); 0
        | None -> TSys.eprint caps (help ()); 1
      end in
  TSys.flush caps;
  match status with 0 -> Exit.OK | n -> Exit.Code n
(*e: function [[TinyUtilities.main]] *)

(*s: toplevel [[TinyUtilities]] *)
let () = TSys.main "tiny-utils" main
(*e: toplevel [[TinyUtilities]] *)
(*e: tiny/TinyUtilities.ml *)
