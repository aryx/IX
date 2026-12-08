(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Cap.mli
 *)

type disk = int
type screen = int
type input = int

type t = { disk : disk; screen : screen; input : input }

let boot () : t = { disk = 0; screen = 0; input = 0 }
