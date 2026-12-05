(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Exit.mli *)

type code = [%mli]

type t = [%mli]

exception ExitCode of code
