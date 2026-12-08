(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * micro-ml: the modules of a program, the library's first, compiled
 * whole to an image of micro-machine. This file is the host's command
 * line: reading files, writing the image.
 *)

let help : string =
  "usage: micro-ml [-S] -L dir... [-o out] file.ml...\n\
   Compiles a u-ML program (micro/docs/language.md), its modules in the\n\
   order given, after the libraries' (-L: a directory with its order\n\
   file, micro/lib, then micro/kernel for the collector), to an image\n\
   for micro-machine: out (a.img), or its text on stdout with -S. A\n\
   module's X.mli, next to its X.ml, is checked and is what the next\n\
   modules see.\n"

let read_file (file : string) : string =
  let ic = open_in_bin file in
  let s = really_input_string ic (in_channel_length ic) in
  close_in ic;
  s

let module_name (file : string) : string =
  String.capitalize_ascii (Filename.remove_extension (Filename.basename file))

let write_image (file : string) (image : string) : unit =
  let oc = open_out_bin file in
  output_string oc image;
  close_out oc

let () =
  let text = ref false and libs = ref [] in
  let out = ref "a.img" and files = ref [] in
  let rec args (l : string list) : unit =
    match l with
    | "-S" :: rest -> text := true; args rest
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
  let ts = Types.create () and st = Compile.create () in
  try
    List.iter
      (fun f ->
        let m = module_name f in
        let items = Parser.parse f (read_file f) in
        Compile.compile_module st f m (Types.check_module ts f m items);
        let mli = f ^ "i" in
        if Sys.file_exists mli then
          Types.check_interface ts mli m (Parser.parse mli (read_file mli)))
      (lib_files @ List.rev !files);
    let items = Compile.finish st in
    if !text then print_string (Compile.text items)
    else write_image !out (Compile.assemble items)
  with
  | Lexer.Error (f, l, m) ->
      prerr_endline (f ^ ":" ^ string_of_int l ^ ": " ^ m);
      exit 1
  | Compile.Error (f, m) ->
      prerr_endline (f ^ ": " ^ m);
      exit 1
