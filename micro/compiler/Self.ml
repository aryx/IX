(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * micro-ml as micro-machine runs it, the compiler compiling itself
 * (stage 4). MicroML is the host's command line, with files and
 * options; this one has only the console, so the files come on the
 * input, the library's first, as Sources reads them
 * (micro/tests/self.sh writes them). The image goes to the output, as
 * MicroML writes it in a file.
 *)

let rec compile (ts : Types.state) (st : Compile.state) : unit =
  match Sources.next () with
  | None -> ()
  | Some (f, text) ->
      let m = Sources.module_name f in
      let items = Parser.parse f text in
      if Sources.is_interface f then Types.check_interface ts f m items
      else Compile.compile_module st f m (Types.check_module ts f m items);
      compile ts st

let main () : unit =
  let ts = Types.create () and st = Compile.create () in
  try
    compile ts st;
    print_string (Compile.assemble (Compile.finish st))
  with
  | Lexer.Error (f, l, m) ->
      print_string (f ^ ":" ^ string_of_int l ^ ": " ^ m ^ "\n");
      exit 1
  | Compile.Error (f, m) ->
      print_string (f ^ ": " ^ m ^ "\n");
      exit 1

let () = main ()
