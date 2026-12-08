(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Kcap.mli *)

type switch_power = unit
type console_power = unit
type mouse_power = unit
type network_power = unit
type disk_power = unit
type speaker_power = unit
type clock_power = unit
type random_power = unit
type user_power = unit
type trapframes_power = unit
type fs_power = unit
type screen_power = unit
type sound_power = unit

type switch = < switch : switch_power >
type console = < console : console_power >
type mouse = < mouse : mouse_power >
type network = < network : network_power >
type disk = < disk : disk_power >
type speaker = < speaker : speaker_power >
type clock = < clock : clock_power >
type random = < random : random_power >
type user = < user : user_power >
type trapframes = < trapframes : trapframes_power >
type fs = < fs : fs_power >
type screen = < screen : screen_power >
type sound = < sound : sound_power >

(* the one place a value of the caps is made: nothing in it, no
 * function reads one *)
let main_called = ref false
type all =
  < switch; console; mouse; network; disk; speaker; clock; random; user;
    trapframes; fs; screen; sound >

let main (f : all -> 'a) : 'a =
  if !main_called then failwith "Kcap.main() already called";
  main_called := true;
  f (Obj.magic ())
