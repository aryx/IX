(*s: micro/compiler/hosts/uix/MicroMLUix.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * micro-ml as u-IX runs it, the compiler compiling itself from the
 * disk (stages 4 and 5). MicroMLUnix is the host's command line, with files
 * and options; this one reads the sources that the disk's file build
 * lists, one per line, the library's first. The image goes to the disk,
 * as micro-ml.img, and is read back from there to the console, where
 * micro/tests/self.sh compares it with the host's.
 *)

(*****************************************************************************)
(* The compiler on u-IX *)
(*****************************************************************************)

(*s: constant [[MicroMLUix.caps]] *)
let caps : Cap.t = Cap.boot ()
(*e: constant [[MicroMLUix.caps]] *)
(*s: constant [[MicroMLUix.d]] *)
let d : Cap.disk = caps.disk
(*e: constant [[MicroMLUix.d]] *)

(*s: function [[MicroMLUix.compile_file]] *)
let compile_file (ts : Types.state) (st : Emit.state) (f : string) : unit =
  let m = Sources.module_name f in
  let items = Parser.parse f (Files.read caps.read f) in
  Compile.compile_module st f m (Types.check_module ts f m items)
(*e: function [[MicroMLUix.compile_file]] *)

(*s: function [[MicroMLUix.main]] *)
let main () : unit =
  let ts = Types.create () and st = Emit.create () in
  try
    let files = Sources.lines (Files.read caps.read "build") in
    List.iter (compile_file ts st) files;
    Files.write d "micro-ml.img" (Compile.assemble (Compile.finish st));
    print_string (Files.read caps.read "micro-ml.img")
  with
  | Lexer.Error (f, l, m) ->
      print_string (f ^ ":" ^ string_of_int l ^ ": " ^ m ^ "\n");
      exit 1
  | Emit.Error (f, m) ->
      print_string (f ^ ": " ^ m ^ "\n");
      exit 1
  | Not_found ->
      print_string "self: build, or a file it lists, not on the disk\n";
      exit 1
(*e: function [[MicroMLUix.main]] *)

(*s: toplevel [[MicroMLUix._1]] *)
let () = main ()
(*e: toplevel [[MicroMLUix._1]] *)
(*e: micro/compiler/hosts/uix/MicroMLUix.ml *)
