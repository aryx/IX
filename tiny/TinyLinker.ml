(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See TinyLinker.mli
 *)
module M = TinyLibMachine
module E = TinyLibExecutable
module TSys = TinyLibSystem

(* what tiny-ld asks for: the objects read, the image written, the
 * current directory (Cap.cwd, for -map's manifest) *)
type caps = < Cap.open_in; Cap.open_out; Cap.cwd; Cap.stdout; Cap.stderr >

(* an address in memory, an offset in the image too (terminology: in
 * TinyLinker.mli) *)
type address = int

let usage =
  "usage: tiny-ld [-raw | -a megabytes] [-map [-project dir]] [-debug]\n"
  ^ "              -o out file.o|lib.a..."
(* -h: how, by examples, each one as it runs *)
let help = usage ^ {|

The objects of tiny-as, tiny-cc and tiny-ml to a texe (tiny's executable) for
tiny-kernel: an image from address 0, the files' text one after the other,
then their data from the next 4 KB, their labels one name space, each place a
label's address goes filled. A texe is a header (a magic number, the image's
size, the memory it asks for, 1 MB or -a's, the text's size, which
tiny-kernel's segments and pages protect and share), the image, then its
labels but the compilers' local ones (what debug reads). With -raw, the image
alone, for tiny-cpu and tiny-machine (the kernel's own). With -map, out.map
too: each label's address, by address (what tiny-prof reads); and
out.manifest: the objects linked and their sources, from the project's top
(-project: where it is from here, . by default; for mini-analyze).
With -debug, each object's items said (-v, -quiet: TSys.logging's).
A library, tiny-ar's archive (lib.a), is its objects, all linked, in its order.
A label's line is its address in hexadecimal and its name. In
tiny/tests/TinyCPU_tests/, for example:
  tiny-as hello.s && tiny-ld -raw -o hello hello.o
  tiny-cpu hello                           Hello, world
  tiny-ld -a 10 -o prog start.o prog.o      a texe of 10 MB, for tiny-kernel
An error names the label: undefined label main
|}

(*****************************************************************************)
(* The pipeline: read, link, the output *)
(*****************************************************************************)

(* See TinyLinker.mli *)
type input = {
  name : string;
  obj : M.obj;
  taken : E.taken;
  flags : string list;
}

(* an object file's lines (TinyLibExecutable.Object.decode()), each said
 * with -debug; an archive's objects, all of them, in its order, as if
 * each were given (a library: no member left out, sweep does it) *)
let read (chan : Chan.i) : input list =
  let f = Chan.origin chan in
  let items name s =
    let items =
      try E.Object.decode s with M.Error e -> M.error (name ^ ": " ^ e) in
    List.iter (fun it ->
      Logs.debug (fun m -> m "%s: %s" name (M.show_line it))) items;
    items in
  let s = In_channel.input_all chan.ic in
  if E.Archive.is s then
    let members =
      try E.Archive.decode s with M.Error e -> M.error (f ^ ": " ^ e) in
    List.map (fun (name, o) ->
      { name; obj = items (f ^ "(" ^ name ^ ")") o;
        taken = E.Archive_member f; flags = E.Object.flags o })
      members
  else
    [ { name = f; obj = items f s;
        taken = E.Command_line; flags = E.Object.flags s } ]

(* Each piece its section: an object starts in the text, and a piece
 * goes on in the section its object was in (sweep keeps or drops it
 * whole, with its section) *)
let sectioned (items : M.line list) : M.line list =
  let section in_data : M.line =
    if in_data then SectionData else SectionCode in
  (* (tail-recursive: an image's items are many, the kernel's tens of
   * thousands, and tiny-kernel's stack is small) *)
  let rec go in_data (l : M.line list) (acc : M.line list) =
    match l with
    | [] -> List.rev acc
    | Piece :: l -> go in_data l (section in_data :: Piece :: acc)
    | SectionCode :: l -> go false l (SectionCode :: acc)
    | SectionData :: l -> go true l (SectionData :: acc)
    | it :: l -> go in_data l (it :: acc) in
  go false items [ SectionCode ]

(* What nothing reaches, left out. A piece is what follows a piece line
 * (tiny-ml's: a function, a static block) up to the next one, or the
 * object's end; an object without one is one piece, and is kept, as is
 * what comes before an object's first piece line. A piece is kept when
 * a kept one names one of its labels, so what is kept is what the
 * objects without pieces reach (the start, the C runtime, which calls
 * ml_start). Each piece kept starts on a word. *)
let sweep (objects : M.line list list) : M.line list =
  let pieces = List.concat_map (fun items ->
    let rec split cur acc (l : M.line list) = match l with
      | [] -> List.rev (List.rev cur :: acc)
      | Piece :: l -> split [ M.Align 4 ] (List.rev cur :: acc) l
      | it :: l -> split (it :: cur) acc l in
    match split [] [] items with
    | first :: rest -> (true, first) :: List.map (fun p -> false, p) rest
    | [] -> []) objects in
  let pieces = Array.of_list pieces in
  let where = Hashtbl.create 256 in
  for i = 0 to Array.length pieces - 1 do
    List.iter (fun (it : M.line) ->
      match it with
      | Label l ->
          if Hashtbl.mem where l then
            M.error (Printf.sprintf "label %s defined twice" l);
          Hashtbl.replace where l i
      | _ -> ()) (snd pieces.(i))
  done;
  let kept = Array.map fst pieces in
  let rec keep i =
    snd pieces.(i) |> List.iter (fun (it : M.line) -> match it with
      | Chunk (_, relocs) ->
          List.iter (fun ((_, _, t) : int * M.place * M.target) ->
            match (match t with Name l -> Hashtbl.find_opt where l
                              | Address _ -> None) with
            | Some j when not kept.(j) -> kept.(j) <- true; keep j
            | _ -> ()) relocs
      | _ -> ()) in
  (* (the roots, as they were before keep marks more) *)
  let roots = Array.copy kept in
  for i = 0 to Array.length roots - 1 do if roots.(i) then keep i done;
  Array.to_list pieces
  |> List.map snd
  |> List.filteri (fun i _ -> kept.(i))
  |> List.concat

(* The text first, then the data from the next 4 KB (a page: the
 * kernel's segments, plan_tiny_memory.md), Unix's 0410 (whose ld -n
 * rounded the data to the PDP-11's 8 KB). One SectionData is left
 * between them, where layout notes the data's start; with no data,
 * none, and no rounding (a hand-written .s, all text) *)
let gather (items : M.line list) : M.line list =
  let text = ref [] and data = ref [] and in_data = ref false in
  let add it = if !in_data then data := it :: !data else text := it :: !text in
  List.iter (fun (it : M.line) ->
    match it with
    | SectionCode -> in_data := false; add (M.Align 4)
    | SectionData -> in_data := true; add (M.Align 4)
    | it -> add it) items;
  (* (an empty data is the Align 4 its SectionData added) *)
  let data = List.rev !data in
  if List.for_all (fun (it : M.line) -> it = M.Align 4) data then
    List.rev !text
  else List.rev !text @ [ M.Align 4096; M.SectionData ] @ data

(* the first pass: each item its address, each label its own (and the
 * labels in their order, which is their addresses'), and where the data
 * starts (-n; 0 otherwise) *)
type layout = {
  labels : (E.label, address) Hashtbl.t;
  order : (E.label * address) list;
  placed : (address * M.line) list;
  data_at : address;
}

let layout (items : M.line list) : layout =
  let labels = Hashtbl.create 64 and order = ref [] in
  let pc = ref 0 and placed = ref [] and data_at = ref 0 in
  items |> List.iter (fun (it : M.line) ->
    match it with
    (* (a label defined twice: sweep, before, said so) *)
    | Label l ->
        Hashtbl.replace labels l !pc;
        order := (l, !pc) :: !order
    | Align n ->
        let a = (!pc + n - 1) / n * n in
        placed := (!pc, M.Space (a - !pc)) :: !placed;
        pc := a
    | Space n -> placed := (!pc, it) :: !placed; pc := !pc + n
    | Chunk (s, _) ->
        placed := (!pc, it) :: !placed; pc := !pc + String.length s
    | SectionData -> data_at := !pc
    | Piece | SectionCode -> ()
    (* (one type for lines and objects: an instruction or a datum not
     * encoded is not an object's, which tiny-as's are) *)
    | _ -> M.error ("not an object's line: " ^ String.trim (M.print_line it)));
  { labels; order = List.rev !order; placed = List.rev !placed;
    data_at = !data_at }

(* a word in the code's bytes, the low first; an instruction's, which
 * fits in an int on both sides (its opcode under 0x40) *)
let get_word (s : bytes) (off : int) : M.instr_word =
  List.fold_right (fun i w -> (w lsl 8) lor Char.code (Bytes.get s (off + i)))
    [ 0; 1; 2; 3 ] 0
(* a word put at off, its bytes libmach's: an address, an instruction's
 * word, a header's number, each 32 bits *)
let set_word (s : bytes) (off : int) (w : M.word) : unit =
  Bytes.blit_string (M.word_bytes w) 0 s off 4

(* a word with an address, or what an address makes, in its place: the
 * whole word, or the instruction made again with it as its immediate,
 * so that encode says what does not fit *)
let fill (s : bytes) (off : int) (kind : M.place) (pc : address)
    (v : address) : unit =
  let imm v (i : M.instr) : M.instr = match i with
    | Alui (op, d, a, _) -> Alui (op, d, a, v) | Lui (d, _) -> Lui (d, v)
    | Load (s, d, a, _) -> Load (s, d, a, v)
    | Store (s, d, a, _) -> Store (s, d, a, v)
    | Branch (c, d, a, _) -> Branch (c, d, a, v) | Jal (d, _) -> Jal (d, v)
    | Jalr (d, a, _) -> Jalr (d, a, v) | Sys _ -> Sys v
    | Alu _ -> M.error ("no immediate in " ^ M.hex (get_word s off)) in
  let v = match kind with
    | Full | Abs -> v | Hi -> (v asr 16) land 0xffff
    | Lo -> v land 0xffff
    | Pc ->
        if v land 3 <> 0 then M.error ("unaligned target " ^ M.hex v);
        (v - (pc + 4)) / 4 in
  if kind = M.Full then set_word s off (Int32.of_int v)
  else match M.decode (get_word s off) with
    | Some i -> set_word s off (Int32.of_int (M.encode (imm v i)))
    | None -> M.error ("not an instruction at " ^ M.hex pc)

(* a link's result: the image; the labels, each with its address, by
 * address; where the data starts (0: no data) *)
type linked = {
  image : Common.blob;
  addresses : (E.label * address) list;
  data_start : address;
}

let link (objects : M.line list list) : linked =
  let lay = layout (gather (sweep (List.map sectioned objects))) in
  let resolve (t : M.target) : address =
    match t with
    | Address n -> n
    | Name l ->
        (match Hashtbl.find_opt lay.labels l with
         | Some n -> n | None -> M.error ("undefined label " ^ l)) in
  let b = Buffer.create 4096 in
  (* a target as an error says it *)
  let said (t : M.target) =
    match t with Name l -> l | Address n -> M.hex n in
  lay.placed |> List.iter (fun ((a, it) : address * M.line) ->
    match it with
    | Space n -> Buffer.add_string b (String.make n '\000')
    | Chunk (s, relocs) ->
        let s = Bytes.of_string s in
        List.iter (fun (off, k, t) ->
          try fill s off k (a + off) (resolve t)
          with M.Error e ->
            M.error (e ^ " (" ^ said t ^ ")")) relocs;
        Buffer.add_string b (Bytes.to_string s)
    | _ -> ());
  (* the labels in the layout's order, not the table's, whose order
   * differs between OCaml's Hashtbl and TinyLibCore's *)
  { image = Buffer.contents b; addresses = lay.order;
    data_start = lay.data_at }

(* A texe, the executable for tiny-kernel: a header of four words, then
 * the image, linked at 0 (no entry point: a program starts at 0). The
 * words are a magic number, the image's size, how much memory the
 * program asks for, in bytes (tiny-kernel gives it a partition of that
 * size), and the text's size (the data's start, 0 with no data), which
 * segments share and pages protect. This plays the role of Unix's 0410
 * a.out header, whose bss size said how much memory a program needed
 * beyond its file. *)
let texe_magic = 0x7a0ce6

let texe (memory : int) (l : linked) : Common.blob =
  let words =
    [ texe_magic; String.length l.image; memory; l.data_start ] in
  let h = Bytes.make (4 * List.length words) '\000' in
  List.iteri (fun i v -> set_word h (4 * i) (Int32.of_int v)) words;
  Bytes.to_string h ^ l.image

(* what the output file is: the image alone, for tiny-cpu and
 * tiny-machine; or a texe for tiny-kernel, asking for that much memory
 * in bytes (-a), its labels after the image but the compilers' local
 * ones *)
type output = Raw_exe | Texe of int

(* the labels' lines, each its address in hexadecimal and its name *)
let label_lines (ls : (E.label * address) list) : string =
  String.concat ""
    (List.map (fun (l, a) -> Printf.sprintf "%x %s\n" a l) ls)

(* -map's: every label's line *)
let map (l : linked) : string = label_lines l.addresses

(* the output file's bytes *)
let contents (out : output) (l : linked) : Common.blob =
  match out with
  | Raw_exe -> l.image
  | Texe memory ->
      texe memory l
      ^ label_lines
          (List.filter (fun (x, _) -> not (E.local x)) l.addresses)

(*****************************************************************************)
(* The manifest (-map) *)
(*****************************************************************************)

(* an object's source, for the manifest: x.o's x.ml, x.c or x.s beside
 * it, an archive member's beside the archive; a start object's none *)
let source (caps : < Cap.open_in; .. >) (o : string) (t : E.taken) :
    string option =
  let beside =
    match t with E.Command_line -> o | E.Archive_member a -> a in
  let dir = Filename.dirname beside in
  let stem = Filename.remove_extension (Filename.basename o) in
  let file ext =
    if dir = "." then stem ^ ext else Filename.concat dir (stem ^ ext) in
  List.find_opt (fun f -> TSys.exists caps (Fpath.v f))
    (List.map file [ ".ml"; ".c"; ".s" ])

(* a path with its . and .. gone: TinyKernel/../TinyLibCore/List.ml is
 * TinyLibCore/List.ml *)
let clean_path (p : string) : string =
  let step (acc : string list) (c : string) : string list =
    match c, acc with
    | ("" | "."), _ -> acc
    | "..", x :: rest when x <> ".." -> rest
    | _ -> c :: acc in
  let parts = List.rev (List.fold_left step [] (String.split_on_char '/' p)) in
  (if p <> "" && p.[0] = '/' then "/" else "") ^ String.concat "/" parts

(* where here is in the project whose top is [top] (-project, from here):
 * TinyKernel for .., "" for . *)
let in_project (caps : < Cap.cwd; .. >) (top : string) : string =
  let here = clean_path (Fpath.to_string (TSys.getcwd caps)) in
  let top =
    clean_path (if Filename.is_relative top then here ^ "/" ^ top else top) in
  let n = String.length top + 1 in
  if String.length here >= n && String.sub here 0 n = top ^ "/" then
    String.sub here n (String.length here - n)
  else ""

(* -map's x.manifest: the objects linked, each with its source and its
 * flags, the paths from the project's top (-project: where it is from
 * here), as mini-ld's *)
let manifest (caps : < Cap.open_in; Cap.cwd; .. >) (project : string)
    (out : Fpath.t) (inputs : input list) : string =
  let at = in_project caps project in
  let top (f : string) : string =
    clean_path (if at = "" then f else at ^ "/" ^ f) in
  let from_top (o : string) (t : E.taken) : string option =
    Option.map top (source caps o t) in
  (* (an -I a directory from the project's top too) *)
  let flag (x : string) : string =
    if String.length x > 2 && String.sub x 0 2 = "-I" then
      "-I" ^ top (String.sub x 2 (String.length x - 2))
    else x in
  E.Manifest.encode
    (E.manifest (Filename.basename (Fpath.to_string out))
       (List.map (fun (i : input) -> (i.name, i.taken, List.map flag i.flags))
          inputs)
       from_top)

(*****************************************************************************)
(* main *)
(*****************************************************************************)

(* the command line's options: -a's megabytes, -raw, -map, -project *)
type options = {
  megabytes : int;  (* -a's, 1 by default *)
  raw : bool;
  map : bool;
  project : string;  (* -project: the project's top, from here *)
}

(* -raw's or -a's output *)
let output (o : options) : output =
  if o.raw then Raw_exe else Texe (o.megabytes * 0x100000)

let main (caps : < caps; .. >) (argv : string array) : Exit.t =
  let write = TSys.write_file caps in
  let megabytes n =
    match int_of_string_opt n with
    | Some n -> n > 0 && n <= 100
    | None -> false in
  let rec args o l = match l with
    | "-a" :: n :: r when megabytes n ->
        args { o with megabytes = int_of_string n } r
    | "-raw" :: r -> args { o with raw = true } r
    | "-map" :: r -> args { o with map = true } r
    | "-project" :: d :: r -> args { o with project = d } r
    | "-o" :: out :: files when files <> [] ->
        Some (o, Fpath.v out, Fpath_.of_strings files)
    | _ -> None in
  let none =
    { megabytes = 1; raw = false; map = false; project = "." } in
  match List.tl (Array.to_list argv) with
  | ("-h" | "--help") :: _ -> TSys.print caps help; Exit.OK
  | l ->
      match args none (TSys.logging l) with
      | None ->
          TSys.eprint caps (usage ^ "   (-h: how)\n"); Exit.Code 2
      | Some (o, out, files) ->
          try
            (* the pipeline: the objects' paths, their channels, their
             * items, linked, the output's bytes *)
            let inputs = List.concat_map (TSys.with_open_in caps read) files in
            let linked = link (List.map (fun (i : input) -> i.obj) inputs) in
            write out (contents (output o) linked);
            if o.map then begin
              let beside (ext : string) : Fpath.t =
                Fpath.v (Fpath.to_string out ^ ext) in
              write (beside ".map") (map linked);
              write (beside ".manifest") (manifest caps o.project out inputs)
            end;
            Exit.OK
          with M.Error e -> Exit.Err e

let () = TSys.main "tiny-ld" main
