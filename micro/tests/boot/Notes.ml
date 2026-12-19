(* A program that keeps a file from one boot to the next: each run adds
 * a line to notes, so the second boot prints two (tests/boot.sh). It
 * calls Cap.boot() itself, as a test may; with the toplevel, the
 * capability will be handed to it. *)
let () =
  let caps : Cap.t = Cap.boot () in
  let d = caps.disk in
  let old = try Files.read caps.read "notes" with Not_found -> "" in
  print_string ("notes had " ^ string_of_int (String.length old) ^ " bytes\n");
  Files.write d "notes" (old ^ "a line\n");
  print_string (Files.read caps.read "notes")
