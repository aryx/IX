(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *)

(* What a command is given: the capabilities it may use. A u-ML module
 * has no functors, so it cannot receive capabilities when it is
 * initialized; a global holding them would give them to every module
 * (ambient authority). So a command takes the environment as its first
 * argument, and the toplevel has one bound to the name env. A command
 * typed or clicked in a text is then written
 *
 *     Edit.search env "word"
 *
 * and what it may touch is visible in its type.
 *)

type t = { disk : Cap.disk; screen : Cap.screen }
