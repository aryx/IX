(*s: micro/examples/Fact.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The factorial, a recursion to follow with the debugger's trace: each
 * call is said in the Log with its argument, inside its caller's, then
 * what it returns.
 *
 *     Trace.on "Fact.fact"
 *     Fact.fact 3
 *)

(*s: function [[Fact.fact]] *)
let rec fact (n : int) : int = if n = 0 then 1 else n * fact (n - 1)
(*e: function [[Fact.fact]] *)
(*e: micro/examples/Fact.ml *)
