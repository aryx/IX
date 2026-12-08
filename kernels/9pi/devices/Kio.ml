(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Kio.mli *)

(* a device's name, for the error, and its ranges [lo, hi) *)
type 'c regs = { name : string; ranges : (int * int) list }

let sd : < Kcap.disk; .. > regs =
  { name = "sd";
    ranges = [ 0x300000, 0x300100; 0x7400, 0x7500; 0x7ff0, 0x7ff4 ] }
let usb : < Kcap.usb; .. > regs =
  { name = "usb"; ranges = [ 0x980000, 0x981000 ] }
let sound : < Kcap.sound; .. > regs =
  { name = "sound";
    ranges = [ 0x200010, 0x200014; 0x1010a0, 0x1010a8; 0x20c000, 0x20c028;
               0x7500, 0x7600; 0x7ff0, 0x7ff4 ] }
let random : < Kcap.random; .. > regs =
  { name = "random"; ranges = [ 0x104000, 0x104028 ] }

(* the word at off within one of the ranges *)
let check (r : 'c regs) off =
  if not (List.exists (fun (lo, hi) -> off >= lo && off + 4 <= hi) r.ranges)
  then raise (Errors.Error (Printf.sprintf "%s: no register 0x%x" r.name off))

let probe (_ : 'c) (r : 'c regs) off = check r off; Machine.io_probe off
let get16 (_ : 'c) (r : 'c regs) off high =
  check r off; Machine.io_get16 off high
let set32 (_ : 'c) (r : 'c regs) off hi lo =
  check r off; Machine.io_set32 off hi lo
let run (_ : 'c) (r : 'c regs) off hi lo mask busy =
  check r off; Machine.io_run off hi lo mask busy
let read_fifo (_ : 'c) (r : 'c regs) off n =
  check r off; Machine.io_read_fifo off n
let write_fifo (_ : 'c) (r : 'c regs) off s =
  check r off; Machine.io_write_fifo off s
