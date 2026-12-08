(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Kcap.mli *)

type switch_power = unit
type device_power = unit
type user_power = unit
type trapframes_power = unit
type fs_power = unit
type screen_power = unit
type sound_power = unit

type switch = < switch : switch_power >
type device = < device : device_power >
type user = < user : user_power >
type trapframes = < trapframes : trapframes_power >
type fs = < fs : fs_power >
type screen = < screen : screen_power >
type sound = < sound : sound_power >

(* the one place a value of the caps is made: nothing in it, no
 * function reads one *)
let main_called = ref false
type all = < switch; device; user; trapframes; fs; screen; sound >

let main (f : all -> 'a) : 'a =
  if !main_called then failwith "Kcap.main() already called";
  main_called := true;
  f (Obj.magic ())
