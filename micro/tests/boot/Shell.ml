(* The toplevel, as a loaded program reaches it (Command): phrases run
 * and printed with their types, an error, an exception. *)
let () =
  List.iter
    (fun (p : string) -> print_endline (p ^ "   " ^ Command.run p))
    [ "1 + 2"; "\"u-\" ^ \"IX\""; "List.map (fun x -> x * 2) [ 1; 2; 3 ]";
      "(1, 'c', true, Some \"x\")"; "Files.exists env.read \"init\"";
      "fun (x : int) -> x"; "1 + \"a\""; "List.hd []";
      "Utils.wc (Utils.cat env.read \"micro/tests/corpus/hello.ml\")";
      "Utils.grep \"fib\" (Utils.cat env.read \"micro/tests/corpus/fact.ml\")";
      "Utils.cp env.disk \"init\" \"init.old\"";
      "List.mem \"init\" (Utils.ls env.read)";
      "Utils.head 2 (Utils.cat env.read \"init.old\")"; "Utils.rm env.disk \"init.old\"";
      "Utils.sort \"b\\nc\\na\\n\"" ]
