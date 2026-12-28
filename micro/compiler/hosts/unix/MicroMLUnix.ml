(*s: micro/compiler/hosts/unix/MicroMLUnix.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * micro-ml: the modules of a program, the library's first, compiled
 * whole to an image of micro-machine. This file is the host's command
 * line: reading files, writing the image.
 *)

(*s: constant [[MicroMLUnix.help]] *)
let help : string =
  "usage: micro-ml [-S] -L dir... [-o out] [-map file] file.ml...\n\
   Compiles a u-ML program (micro/docs/language.md), its modules in the\n\
   order given, after the libraries' (-L: a directory with its order\n\
   file, micro/lib, then micro/kernel for the collector), to an image\n\
   for micro-machine: out (a.img), or its text on stdout with -S.\n\
   -map: the image's functions written to file, the address of each one's\n\
   code and its name a line, for micro-machine -profile.\n"
(*e: constant [[MicroMLUnix.help]] *)

(*s: function [[MicroMLUnix.chars_word]] *)
(* Four bytes as a number: the host prints the text, its ints holding
 * 32 bits. *)
let rec chars_word (s : string) (k : int) : int =
  if k < 0 then 0
  else
    chars_word s (k - 1)
    + ((if k < String.length s then Char.code s.[k] else 0) lsl (8 * k))
(*e: function [[MicroMLUnix.chars_word]] *)

(*s: function [[MicroMLUnix.show_operand]] *)
let show_operand (o : Emit.operand) : string =
  match o with
  | Emit.Num n -> string_of_int n
  | Int n -> "$" ^ string_of_int n
  | Chars s -> string_of_int (chars_word s 3)
  | Lab l -> l
(*e: function [[MicroMLUnix.show_operand]] *)

(*s: function [[MicroMLUnix.listing]] *)
(* The items as micro-machine's text. *)
let listing (items : Emit.item list) : string =
  String.concat ""
    (List.map
       (fun i ->
         match i with
         | Emit.Label l -> l ^ ":\n"
         | Ins (op, o) -> "  " ^ Opcode.name op ^ " " ^ show_operand o ^ "\n"
         | Word o -> "  .word " ^ show_operand o ^ "\n")
       items)
(*e: function [[MicroMLUnix.listing]] *)

(*s: functions [[MicroMLUnix]] files *)
let read_file (file : string) : string =
  let ic = open_in_bin file in
  let s = really_input_string ic (in_channel_length ic) in
  close_in ic;
  s
(*e: functions [[MicroMLUnix]] files *)

(*s: function [[MicroMLUnix.module_name]] *)
let module_name (file : string) : string =
  String.capitalize_ascii (Filename.remove_extension (Filename.basename file))
(*e: function [[MicroMLUnix.module_name]] *)

(*s: function [[MicroMLUnix.image_names]] *)
(* The image's functions, each with its code's address, as the image
 * places them: main and the modules' initializations, which follow it,
 * as (main). *)
let image_names (st : Emit.state) (items : Emit.item list) : (int * string) list =
  let addrs = Hashtbl.create 1024 in
  ignore (Compile.place_labels addrs 40 items);
  List.map (fun (lab, n) -> (Hashtbl.find addrs lab, n)) (("main", "(main)") :: st.names)
(*e: function [[MicroMLUnix.image_names]] *)

(*s: function [[MicroMLUnix.write_image]] *)
let write_image (file : string) (image : string) : unit =
  let oc = open_out_bin file in
  output_string oc image;
  close_out oc
(*e: function [[MicroMLUnix.write_image]] *)

(*s: function [[MicroMLUnix.()]] *)
let () =
  let text = ref false and libs = ref [] in
  let out = ref "a.img" and files = ref [] and map = ref "" in
  let rec args (l : string list) : unit =
    match l with
    | "-S" :: rest -> text := true; args rest
    | "-map" :: f :: rest -> map := f; args rest
    | "-L" :: d :: rest -> libs := d :: !libs; args rest
    | "-o" :: f :: rest -> out := f; args rest
    | f :: rest when Filename.check_suffix f ".ml" ->
        files := f :: !files;
        args rest
    | [] -> ()
    | _ -> print_string help; exit 1
  in
  args (List.tl (Array.to_list Sys.argv));
  if !files = [] || !libs = [] then begin print_string help; exit 1 end;
  let lib_files =
    List.concat_map
      (fun lib ->
        let order = read_file (Filename.concat lib "order") in
        List.map
          (fun m -> Filename.concat lib (m ^ ".ml"))
          (String.split_on_char ' ' (String.trim order)))
      (List.rev !libs)
  in
  let ts = Types.create () and st = Emit.create () in
  try
    List.iter
      (fun f ->
        let m = module_name f in
        let items = Parser.parse f (read_file f) in
        Compile.compile_module st f m (Types.check_module ts f m items))
      (lib_files @ List.rev !files);
    let items = Compile.finish st in
    if !map <> "" then
      write_image !map
        (String.concat ""
           (List.map (fun (a, n) -> string_of_int a ^ " " ^ n ^ "\n")
              (image_names st items)));
    if !text then print_string (listing items)
    else write_image !out (Compile.assemble items)
  with
  | Lexer.Error (f, l, m) ->
      prerr_endline (f ^ ":" ^ string_of_int l ^ ": " ^ m);
      exit 1
  | Emit.Error (f, m) ->
      prerr_endline (f ^ ": " ^ m);
      exit 1
(*e: function [[MicroMLUnix.()]] *)
(*e: micro/compiler/hosts/unix/MicroMLUnix.ml *)
