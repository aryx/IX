(* The snapshots (tools/Vcs), through the toplevel as Shell: each boot
 * commits, so the second sees the first's snapshot, the notes changed
 * since (Notes), and restores them as they were. *)
let () =
  List.iter
    (fun (p : string) -> print_endline (p ^ "   " ^ Command.run p))
    [ "Vcs.commit \"a boot\""; "Vcs.log"; "Vcs.changed 1";
      "Files.write \"x\" \"1\""; "Vcs.changed 1";
      "Vcs.get 1 \"notes\""; "Vcs.get 1 \"none\"";
      "Vcs.restore 1 \"notes\""; "Utils.cat \"notes\"" ]
