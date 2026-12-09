(* A module whose initialization raises a loaded module's exception:
 * the boot names its file (Boot.load_file). *)
let () = ignore (List.assoc 3 [ (1, 2) ])
