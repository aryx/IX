(* The snapshots (apps/Vcs), through the toplevel as Shell: each boot
 * commits, so the second sees the first's snapshot, the notes changed
 * since (Notes), and restores them as they were. *)
let () =
  List.iter
    (fun (p : string) -> print_endline (p ^ "   " ^ Command.run p))
    [ "Vcs.commit env \"a boot\""; "Vcs.log env"; "Vcs.changed env 1";
      "Files.write env.disk \"x\" \"1\""; "Vcs.changed env 1";
      "Vcs.get env 1 \"notes\""; "Vcs.get env 1 \"none\"";
      "Vcs.restore env 1 \"notes\""; "Utils.cat env \"notes\"" ]
