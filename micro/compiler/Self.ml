(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * micro-ml as u-IX runs it, the compiler compiling itself from the
 * disk (stages 4 and 5). MicroML is the host's command line, with files
 * and options; this one reads the sources that the disk's file build
 * lists, one per line, the library's first, each X.ml followed by its
 * X.mli when there is one. The image goes to the disk, as
 * micro-ml.img, and is read back from there to the console, where
 * micro/tests/self.sh compares it with the host's.
 *)

let caps : Cap.t = Cap.boot ()
let d : Cap.disk = caps.disk

let compile_file (ts : Types.state) (st : Compile.state) (f : string) : unit =
  let m = Sources.module_name f in
  let items = Parser.parse f (Files.read d f) in
  if Sources.is_interface f then Types.check_interface ts f m items
  else Compile.compile_module st f m (Types.check_module ts f m items)

let main () : unit =
  let ts = Types.create () and st = Compile.create () in
  try
    List.iter
      (fun (f : string) ->
        compile_file ts st f;
        if Files.exists d (f ^ "i") then compile_file ts st (f ^ "i"))
      (Sources.lines (Files.read d "build"));
    Files.write d "micro-ml.img" (Compile.assemble (Compile.finish st));
    print_string (Files.read d "micro-ml.img")
  with
  | Lexer.Error (f, l, m) ->
      print_string (f ^ ":" ^ string_of_int l ^ ": " ^ m ^ "\n");
      exit 1
  | Compile.Error (f, m) ->
      print_string (f ^ ": " ^ m ^ "\n");
      exit 1
  | Not_found ->
      print_string "self: build, or a file it lists, not on the disk\n";
      exit 1

let () = main ()
