(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * micro-ml on t-IX: the compiler (Lexer, Parser, Types, Compile, built
 * by tiny-ml) given t-IX's files and command line, as MicroML.ml gives
 * it Unix's; the same image, byte for byte (micro/tests/tiny.sh).
 *)
module TSys = TinyLibSystem

let help : string =
  "usage: micro-ml -L dir... [-o out] file.ml...\n\
   Compiles a u-ML program (micro/docs/language.md), its modules in the\n\
   order given, after the libraries' (-L: a directory with its order\n\
   file), to an image for micro-machine, out (a.img). A module's X.mli,\n\
   next to its X.ml, is checked and is what the next modules see.\n"

type caps = < Cap.open_in; Cap.open_out; Cap.stdout; Cap.stderr >

let module_name (file : string) : string =
  String.capitalize_ascii (Filename.remove_extension (Filename.basename file))

let main (caps : caps) (argv : string array) : Exit.t =
  let libs = ref [] and out = ref "a.img" and files = ref [] in
  let rec args (l : string list) : bool =
    match l with
    | "-L" :: d :: rest -> libs := d :: !libs; args rest
    | "-o" :: f :: rest -> out := f; args rest
    | f :: rest when Filename.check_suffix f ".ml" ->
        files := f :: !files;
        args rest
    | [] -> !files <> [] && !libs <> []
    | _ -> false
  in
  if not (args (List.tl (Array.to_list argv))) then Exit.Err help
  else begin
    let read (f : string) : string = TSys.read_file caps (Fpath.v f) in
    let lib_files =
      List.concat_map
        (fun lib ->
          List.map
            (fun m -> Filename.concat lib (m ^ ".ml"))
            (String.split_on_char ' '
               (String.trim (read (Filename.concat lib "order")))))
        (List.rev !libs)
    in
    let ts = Types.create () and st = Compile.create () in
    try
      List.iter
        (fun f ->
          let m = module_name f in
          let items = Parser.parse f (read f) in
          Compile.compile_module st f m (Types.check_module ts f m items);
          let mli = f ^ "i" in
          if TSys.exists caps (Fpath.v mli) then
            Types.check_interface ts mli m (Parser.parse mli (read mli)))
        (lib_files @ List.rev !files);
      TSys.write_file caps (Fpath.v !out)
        (Compile.assemble (Compile.finish st));
      Exit.OK
    with
    | Lexer.Error (f, l, m) -> Exit.Err (f ^ ":" ^ string_of_int l ^ ": " ^ m)
    | Compile.Error (f, m) -> Exit.Err (f ^ ": " ^ m)
  end

let () = TSys.main "micro-ml" (fun caps argv -> main (caps :> caps) argv)
