(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Kcap.mli *)

type switch_power = unit
type device_power = unit
type user_power = unit
type mem_frames_power = unit

type switch = < switch : switch_power >
type device = < device : device_power >
type user = < user : user_power >
type mem_frames = < mem_frames : mem_frames_power >

(* the one place a value of the caps is made: nothing in it, no
 * function reads one *)
let main_called = ref false
let main (f : < switch; device; user; mem_frames > -> 'a) : 'a =
  if !main_called then failwith "Kcap.main() already called";
  main_called := true;
  f (Obj.magic ())
