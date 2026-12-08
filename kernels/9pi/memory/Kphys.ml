(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Kphys.mli *)

type 'c area = unit
let user_area : < Kcap.user; .. > area = ()
let fs_area : < Kcap.fs; .. > area = ()
let screen_area : < Kcap.screen; .. > area = ()
let sound_area : < Kcap.sound; .. > area = ()
let disk_area : < Kcap.disk; .. > area = ()
let usb_area : < Kcap.usb; .. > area = ()
let image_area : < Kcap.image; .. > area = ()

let read (_ : 'c) (_ : 'c area) pa n = Machine.Phys.read pa n
let write (_ : 'c) (_ : 'c area) pa s = Machine.Phys.write pa s
let write_sub (_ : 'c) (_ : 'c area) pa s off n =
  Machine.Phys.write_sub pa s off n
let copy (_ : 'c) (_ : 'c area) dst src n = Machine.Phys.copy dst src n
let set16 (_ : 'c) (_ : 'c area) pa v = Machine.Phys.set16 pa v
let set32 (_ : 'c) (_ : 'c area) pa v = Machine.Phys.set32 pa v
let sync (_ : 'c) (_ : 'c area) pa n = Machine.Phys.sync pa n
