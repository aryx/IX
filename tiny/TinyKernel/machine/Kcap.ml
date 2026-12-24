(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Kcap.mli *)

(* the one place a value of the caps is made, by "%identity": the
 * kernel has no Obj *)
type all = < >

external caps_ : unit -> all = "%identity"
let main_called = ref false
let main (f : all -> 'a) : 'a =
  if !main_called then failwith "Kcap.main() already called";
  main_called := true;
  f (caps_ ())
