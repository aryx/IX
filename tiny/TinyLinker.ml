(*s: tiny/TinyLinker.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See TinyLinker.mli
 *)
module M = TinyLibMachine
module E = TinyLibExecutable
module TSys = TinyLibSystem

(*s: type [[TinyLinker.caps]] *)
(* What tiny-lk asks for: it reads the objects, writes the image, and
 * gets the current directory (Cap.cwd) for -map's manifest. *)
type caps = < Cap.open_in; Cap.open_out; Cap.cwd; Cap.stdout; Cap.stderr >
(*e: type [[TinyLinker.caps]] *)

(*s: type [[TinyLinker.address]] *)
(* an address in memory, which is an offset in the image too
 * (terminology: in TinyLinker.mli) *)
type address = int
(*e: type [[TinyLinker.address]] *)

(*s: constant [[TinyLinker.usage]] *)
let usage =
  "usage: tiny-lk [-raw | -a megabytes] [-map [-project dir]] [-debug]\n"
  ^ "              -o out file.o|lib.a..."
(*e: constant [[TinyLinker.usage]] *)
(*s: constant [[TinyLinker.help]] *)
(* What -h prints: what tiny-lk does, and examples *)
let help = usage ^ {|

tiny-lk links the objects of tiny-as, tiny-cc and tiny-ml into a texe, tiny's
executable for tiny-kernel. The image starts at address 0: the files' text
one after the other, then their data from the next 4 KB. Their labels share
one name space, and each place where a label's address goes is filled.
A texe is a header, then the image, then its labels except the compilers'
local ones (debug reads them). The header holds a magic number, the image's
size, the memory the program asks for (1 MB, or -a's), and the text's size,
which tiny-kernel's segments share and its pages protect.
With -raw, the output is the image alone, for tiny-cpu and tiny-machine (the
kernel's own). With -map, tiny-lk also writes beside out, in place of its
extension (as.texe: as.map), a .map, each label's address in address order
(tiny-prof reads it), and a .manifest, the objects linked and their sources
as paths from the project's top (-project says where the top is from here,
. by default; mini-analyze reads it).
With -debug, it prints each object's items (-v and -quiet too, as
TinyLibSystem.logging reads them).
A library, tiny-ar's archive (lib.a), stands for its objects, all linked, in
its order.
A label's line is its address in hexadecimal, then its name.

In tiny/tests/TinyCPU_tests/, for example:
  tiny-as hello.s && tiny-lk -raw -o hello hello.o
  tiny-cpu hello                           Hello, world
  tiny-lk -a 10 -o prog start.o prog.o      a texe of 10 MB, for tiny-kernel
An error names the label: undefined label main
|}
(*e: constant [[TinyLinker.help]] *)

(*****************************************************************************)
(* The pipeline: read, link, the output *)
(*****************************************************************************)

(*s: type [[TinyLinker.input]] *)
(* See TinyLinker.mli *)
type input = {
  name : string;
  obj : E.obj;
  taken : E.taken;
  flags : string list;
}
(*e: type [[TinyLinker.input]] *)

(*s: function [[TinyLinker.read]] *)
(* Reads an object file's items (TinyLibExecutable.Object.decode()),
 * printing each one with -debug. An archive gives all its objects, in
 * its order, as if each were given: no member of a library is left out
 * here, since sweep() leaves out what nothing reaches. *)
let read (chan : Chan.i) : input list =
  let f = Chan.origin chan in
  let items name s =
    let items =
      try E.Object.decode s with M.Error e -> M.error (name ^ ": " ^ e) in
    List.iter (fun it ->
      Logs.debug (fun m -> m "%s: %s" name (E.show_item it))) items;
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
(*e: function [[TinyLinker.read]] *)

(*s: function [[TinyLinker.sectioned]] *)
(* Gives each piece its section: an object starts in the text, and a
 * piece stays in the section its object was in, so that sweep() keeps
 * or drops it whole, with its section. *)
let sectioned (items : E.item list) : E.item list =
  let section in_data : E.item =
    E.Layout (if in_data then M.SectionData else M.SectionCode) in
  (* (tail-recursive: an image's items are many, the kernel's tens of
   * thousands, and tiny-kernel's stack is small) *)
  let rec go in_data (l : E.item list) (acc : E.item list) =
    match l with
    | [] -> List.rev acc
    | E.Layout M.Piece :: l ->
        go in_data l (section in_data :: E.Layout M.Piece :: acc)
    | E.Layout M.SectionCode :: l -> go false l (section false :: acc)
    | E.Layout M.SectionData :: l -> go true l (section true :: acc)
    | it :: l -> go in_data l (it :: acc) in
  go false items [ section false ]
(*e: function [[TinyLinker.sectioned]] *)

(*s: function [[TinyLinker.sweep]] *)
(* Leaves out what nothing reaches. A piece is what follows a piece item
 * (tiny-ml's: a function, a static block) up to the next one or the
 * object's end. An object without piece items is one piece and is kept,
 * as is what comes before an object's first piece item. A piece is kept
 * when a kept one names one of its labels, so what is kept is what the
 * objects without pieces reach (the start, the C runtime, which calls
 * ml_start). Each kept piece starts on a word. *)
let sweep (objects : E.obj list) : E.item list =
  let pieces = List.concat_map (fun items ->
    let rec split cur acc (l : E.item list) = match l with
      | [] -> List.rev (List.rev cur :: acc)
      | E.Layout M.Piece :: l ->
          split [ E.Layout (M.Align 4) ] (List.rev cur :: acc) l
      | it :: l -> split (it :: cur) acc l in
    match split [] [] items with
    | first :: rest -> (true, first) :: List.map (fun p -> false, p) rest
    | [] -> []) objects in
  let pieces = Array.of_list pieces in
  let where = Hashtbl.create 256 in
  for i = 0 to Array.length pieces - 1 do
    List.iter (fun (it : E.item) ->
      match it with
      | E.Layout (M.Label l) ->
          if Hashtbl.mem where l then
            M.error (Printf.sprintf "label %s defined twice" l);
          Hashtbl.replace where l i
      | _ -> ()) (snd pieces.(i))
  done;
  let kept = Array.map fst pieces in
  let rec keep i =
    snd pieces.(i) |> List.iter (fun (it : E.item) -> match it with
      | Chunk (_, relocs) ->
          List.iter (fun ((_, _, t) : int * M.place * M.target) ->
            match t with
            | Name [%view Hashtbl.find_opt where (Some j)] when not kept.(j) ->
                kept.(j) <- true; keep j
            | _ -> ()) relocs
      | _ -> ()) in
  (* (the roots, as they were before keep marks more) *)
  let roots = Array.copy kept in
  for i = 0 to Array.length roots - 1 do if roots.(i) then keep i done;
  Array.to_list pieces
  |> List.map snd
  |> List.filteri (fun i _ -> kept.(i))
  |> List.concat
(*e: function [[TinyLinker.sweep]] *)

(*s: function [[TinyLinker.gather]] *)
(* Puts the text first, then the data from the next 4 KB (a page: the
 * kernel's segments, plan_tiny_memory.md), as Unix's 0410 did (its ld
 * -n rounded the data to the PDP-11's 8 KB). One SectionData is left
 * between them, where layout() notes the data's start. With no data
 * there is none, and no rounding (a hand-written .s, all text). *)
let gather (items : E.item list) : E.item list =
  let text = ref [] and data = ref [] and in_data = ref false in
  let add it = if !in_data then data := it :: !data else text := it :: !text in
  List.iter (fun (it : E.item) ->
    match it with
    | E.Layout M.SectionCode -> in_data := false; add (E.Layout (M.Align 4))
    | E.Layout M.SectionData -> in_data := true; add (E.Layout (M.Align 4))
    | it -> add it) items;
  (* (empty data is only the Align 4 that its SectionData added) *)
  let data = List.rev !data in
  if List.for_all (fun (it : E.item) -> it = E.Layout (M.Align 4)) data then
    List.rev !text
  else
    List.rev !text @ [ E.Layout (M.Align 4096); E.Layout M.SectionData ]
    @ data
(*e: function [[TinyLinker.gather]] *)

(*s: type [[TinyLinker.layout]] *)
(* The first pass gives each item its address and each label its own,
 * keeping the labels in their order, which is their addresses', and
 * notes where the data starts (0: no data). *)
type layout = {
  labels : (E.label, address) Hashtbl.t;
  order : (E.label * address) list;
  placed : (address * E.item) list;
  data_at : address;
}
(*e: type [[TinyLinker.layout]] *)

(*s: function [[TinyLinker.layout]] *)
let layout (items : E.item list) : layout =
  let labels = Hashtbl.create 64 and order = ref [] in
  let pc = ref 0 and placed = ref [] and data_at = ref 0 in
  items |> List.iter (fun (it : E.item) ->
    match it with
    (* (sweep() has already reported a label defined twice) *)
    | E.Layout (M.Label l) ->
        Hashtbl.replace labels l !pc;
        order := (l, !pc) :: !order
    | E.Layout (M.Align n) ->
        let a = (!pc + n - 1) / n * n in
        placed := (!pc, E.Layout (M.Space (a - !pc))) :: !placed;
        pc := a
    | E.Layout (M.Space n) -> placed := (!pc, it) :: !placed; pc := !pc + n
    | Chunk (s, _) ->
        placed := (!pc, it) :: !placed; pc := !pc + String.length s
    | E.Layout M.SectionData -> data_at := !pc
    | E.Layout (M.Piece | M.SectionCode) -> ());
  { labels; order = List.rev !order; placed = List.rev !placed;
    data_at = !data_at }
(*e: function [[TinyLinker.layout]] *)

(*s: function [[TinyLinker.get_word]] *)
(* Reads a word in the code's bytes, low byte first. It is an
 * instruction's, which fits in tiny-ml's 31-bit int as in OCaml's (its
 * opcode is under 0x40). *)
let get_word (s : bytes) (off : int) : M.instr_word =
  List.fold_right (fun i w -> (w lsl 8) lor Char.code (Bytes.get s (off + i)))
    [ 0; 1; 2; 3 ] 0
(*e: function [[TinyLinker.get_word]] *)
(*s: function [[TinyLinker.set_word]] *)
(* Puts a word at off, in libmach's byte order: an address, an
 * instruction's word or a header's number, each 32 bits. *)
let set_word (s : bytes) (off : int) (w : M.word) : unit =
  Bytes.blit_string (E.word_bytes w) 0 s off 4
(*e: function [[TinyLinker.set_word]] *)

(*s: function [[TinyLinker.fill]] *)
(* Fills a place with an address, or with what an address makes: the
 * whole word, or the instruction encoded again with it as its
 * immediate, so that encode() reports a value that does not fit. *)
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
(*e: function [[TinyLinker.fill]] *)

(*s: type [[TinyLinker.linked]] *)
(* A link's result: the image, the labels with their addresses in
 * address order, and where the data starts (0: no data). *)
type linked = {
  image : Common.blob;
  addresses : (E.label * address) list;
  data_start : address;
}
(*e: type [[TinyLinker.linked]] *)

(*s: function [[TinyLinker.link]] *)
let link (objects : E.obj list) : linked =
  let lay = layout (gather (sweep (List.map sectioned objects))) in
  let resolve (t : M.target) : address =
    match t with
    | Address n -> n
    | Name l ->
        (match Hashtbl.find_opt lay.labels l with
         | Some n -> n | None -> M.error ("undefined label " ^ l)) in
  let b = Buffer.create 4096 in
  (* how an error names a target *)
  let said (t : M.target) =
    match t with Name l -> l | Address n -> M.hex n in
  lay.placed |> List.iter (fun ((a, it) : address * E.item) ->
    match it with
    | E.Layout (M.Space n) -> Buffer.add_string b (String.make n '\000')
    | Chunk (s, relocs) ->
        let s = Bytes.of_string s in
        List.iter (fun (off, k, t) ->
          try fill s off k (a + off) (resolve t)
          with M.Error e ->
            M.error (e ^ " (" ^ said t ^ ")")) relocs;
        Buffer.add_string b (Bytes.to_string s)
    | _ -> ());
  (* The labels come in the layout's order, not the table's: a table's
   * order differs between OCaml's Hashtbl and TinyLibCore's. *)
  { image = Buffer.contents b; addresses = lay.order;
    data_start = lay.data_at }
(*e: function [[TinyLinker.link]] *)

(*s: constant [[TinyLinker.texe_magic]] *)
(* A texe, the executable for tiny-kernel: a header of four words, then
 * the image, linked at 0 (no entry point: a program starts at 0). The
 * words are a magic number, the image's size, how much memory the
 * program asks for, in bytes (tiny-kernel gives it a partition of that
 * size), and the text's size (the data's start, 0 with no data), which
 * segments share and pages protect. This plays the role of Unix's 0410
 * a.out header, whose bss size said how much memory a program needed
 * beyond its file. *)
let texe_magic = 0x7a0ce6
(*e: constant [[TinyLinker.texe_magic]] *)

(*s: function [[TinyLinker.texe]] *)
let texe (memory : int) (l : linked) : Common.blob =
  let words =
    [ texe_magic; String.length l.image; memory; l.data_start ] in
  let h = Bytes.make (4 * List.length words) '\000' in
  List.iteri (fun i v -> set_word h (4 * i) (Int32.of_int v)) words;
  Bytes.to_string h ^ l.image
(*e: function [[TinyLinker.texe]] *)

(*s: type [[TinyLinker.output]] *)
(* The output file is either the image alone, for tiny-cpu and
 * tiny-machine, or a texe for tiny-kernel that asks for that much
 * memory in bytes (-a), with its labels after the image except the
 * compilers' local ones. *)
type output = Raw_exe | Texe of int
(*e: type [[TinyLinker.output]] *)

(*s: function [[TinyLinker.label_lines]] *)
(* the labels' lines, each with its address in hexadecimal and its
 * name *)
let label_lines (ls : (E.label * address) list) : string =
  String.concat ""
    (List.map (fun (l, a) -> Printf.sprintf "%x %s\n" a l) ls)
(*e: function [[TinyLinker.label_lines]] *)

(*s: function [[TinyLinker.map]] *)
(* -map's file: every label's line *)
let map (l : linked) : string = label_lines l.addresses
(*e: function [[TinyLinker.map]] *)

(*s: function [[TinyLinker.contents]] *)
(* the output file's bytes *)
let contents (out : output) (l : linked) : Common.blob =
  match out with
  | Raw_exe -> l.image
  | Texe memory ->
      texe memory l
      ^ label_lines
          (List.filter (fun (x, _) -> not (E.local x)) l.addresses)
(*e: function [[TinyLinker.contents]] *)

(*****************************************************************************)
(* The manifest (-map) *)
(*****************************************************************************)

(*s: function [[TinyLinker.source]] *)
(* An object's source, for the manifest: for x.o, the x.ml, x.c or x.s
 * beside it, or beside the archive for a member. A start object has
 * none. *)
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
(*e: function [[TinyLinker.source]] *)

(*s: function [[TinyLinker.clean_path]] *)
(* Removes a path's . and ..: TinyKernel/../TinyLibCore/List.ml becomes
 * TinyLibCore/List.ml. *)
let clean_path (p : string) : string =
  let step (acc : string list) (c : string) : string list =
    match c, acc with
    | ("" | "."), _ -> acc
    | "..", x :: rest when x <> ".." -> rest
    | _ -> c :: acc in
  let parts = List.rev (List.fold_left step [] (String.split_on_char '/' p)) in
  (if p <> "" && p.[0] = '/' then "/" else "") ^ String.concat "/" parts
(*e: function [[TinyLinker.clean_path]] *)

(*s: function [[TinyLinker.in_project]] *)
(* Where the current directory is in the project whose top is top
 * (-project, a path from here): TinyKernel when top is .., "" when it
 * is . *)
let in_project (caps : < Cap.cwd; .. >) (top : string) : string =
  let here = clean_path (Fpath.to_string (TSys.getcwd caps)) in
  let top =
    clean_path (if Filename.is_relative top then here ^ "/" ^ top else top) in
  let n = String.length top + 1 in
  if String.length here >= n && String.sub here 0 n = top ^ "/" then
    String.sub here n (String.length here - n)
  else ""
(*e: function [[TinyLinker.in_project]] *)

(*s: function [[TinyLinker.manifest]] *)
(* Makes -map's x.manifest: the objects linked, each with its source and
 * its flags, as paths from the project's top (-project says where it is
 * from here), as mini-ld does. *)
let manifest (caps : < Cap.open_in; Cap.cwd; .. >) (project : string)
    (out : Fpath.t) (inputs : input list) : Common.blob =
  let at = in_project caps project in
  let top (f : string) : string =
    clean_path (if at = "" then f else at ^ "/" ^ f) in
  let from_top (o : string) (t : E.taken) : string option =
    Option.map top (source caps o t) in
  (* (an -I's directory is made a path from the project's top too) *)
  let flag (x : string) : string =
    match x with
    | [%s "-I" ^ dir] when dir <> "" -> "-I" ^ top dir
    | _ -> x in
  E.Manifest.encode
    (E.manifest (Filename.basename (Fpath.to_string out))
       (List.map (fun (i : input) -> (i.name, i.taken, List.map flag i.flags))
          inputs)
       from_top)
(*e: function [[TinyLinker.manifest]] *)

(*****************************************************************************)
(* main *)
(*****************************************************************************)

(*s: type [[TinyLinker.options]] *)
(* the command line's options: -a's megabytes, -raw, -map, -project *)
type options = {
  megabytes : int;  (* -a's, 1 by default *)
  raw : bool;
  map : bool;
  project : string;  (* -project: the project's top, from here *)
}
(*e: type [[TinyLinker.options]] *)

(*s: function [[TinyLinker.output]] *)
(* the output -raw or -a asks for *)
let output (o : options) : output =
  if o.raw then Raw_exe else Texe (o.megabytes * 0x100000)
(*e: function [[TinyLinker.output]] *)

(*s: function [[TinyLinker.main]] *)
let main (caps : < caps; .. >) (argv : string array) : Exit.t =
  let write = TSys.write_file caps in
  let rec args o l = match l with
    | "-a" :: [%view int_of_string_opt (Some n)] :: r when n > 0 && n <= 100 ->
        args { o with megabytes = n } r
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
            (* the pipeline: from the objects' paths to their channels,
             * their items, the linked image, and the output's bytes *)
            let inputs = List.concat_map (TSys.with_open_in caps read) files in
            let linked = link (List.map (fun (i : input) -> i.obj) inputs) in
            write out (contents (output o) linked);
            if o.map then begin
              let beside (ext : string) : Fpath.t = Fpath.set_ext ext out in
              write (beside ".map") (map linked);
              write (beside ".manifest") (manifest caps o.project out inputs)
            end;
            Exit.OK
          with M.Error e -> Exit.Err e
(*e: function [[TinyLinker.main]] *)

(*s: toplevel [[TinyLinker]] *)
let () = TSys.main "tiny-lk" main
(*e: toplevel [[TinyLinker]] *)
(*e: tiny/TinyLinker.ml *)
