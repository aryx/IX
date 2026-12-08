(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Kcap.mli *)

type user_power = unit
type fs_power = unit
type screen_power = unit
type sound_power = unit
type disk_power = unit
type usb_power = unit
type image_power = unit
type random_power = unit
type procs_power = unit

type user = < user : user_power >
type fs = < fs : fs_power >
type screen = < screen : screen_power >
type sound = < sound : sound_power >
type disk = < disk : disk_power >
type usb = < usb : usb_power >
type image = < image : image_power >
type random = < random : random_power >
type procs = < procs : procs_power >

type all = < user; fs; screen; sound; disk; usb; image; random; procs >

(* the one place a value of the caps is made: nothing in it, no
 * function reads one *)
let main_called = ref false
let main (f : all -> 'a) : 'a =
  if !main_called then failwith "Kcap.main() already called";
  main_called := true;
  f (Obj.magic ())
