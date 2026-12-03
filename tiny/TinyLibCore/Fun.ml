(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Fun.mli *)

let protect finally work =
  let x = try work () with e -> finally (); raise e in
  finally ();
  x
