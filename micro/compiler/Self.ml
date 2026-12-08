(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * micro-ml as micro-machine runs it, the compiler compiling itself
 * (stage 4). MicroML is the host's command line, with files and
 * options; this one has only the console, so the files come on the
 * input, each as a line with its name, a line with its number of
 * lines, then its lines, the library's first, and an empty line at the
 * end (micro/tests/self.sh writes them). The image goes to the output,
 * as MicroML writes it in a file.
 *)

(* The index of the last c in s before i, -1 if none. *)
let rec last (s : string) (c : char) (i : int) : int =
  if i < 0 || s.[i] = c then i else last s c (i - 1)

(* lib/List.ml is the module List: micro/'s files have their module's
 * name. *)
let module_name (file : string) : string =
  let start = last file '/' (String.length file - 1) + 1 in
  let stop = last file '.' (String.length file - 1) in
  String.sub file start (stop - start)

let rec read_lines (b : Buffer.t) (n : int) : unit =
  if n > 0 then begin
    Buffer.add_string b (read_line ());
    Buffer.add_char b '\n';
    read_lines b (n - 1)
  end

(* The next file, None at the empty line that ends the input. *)
let read_file () : (string * string) option =
  let name = read_line () in
  if name = "" then None
  else begin
    let b = Buffer.create 4096 in
    read_lines b (int_of_string (read_line ()));
    Some (name, Buffer.contents b)
  end

let rec compile (ts : Types.state) (st : Compile.state) : unit =
  match read_file () with
  | None -> ()
  | Some (f, text) ->
      let m = module_name f in
      let items = Parser.parse f text in
      Compile.compile_module st f m (Types.check_module ts f m items);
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
