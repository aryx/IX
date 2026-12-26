(*s: micro/kernel/devices/Disk.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The disk's driver: a sector between the disk and a bytes, by the
 * machine's device 2 (micro/docs/machine.md). No cache: the machine's
 * disk is the host's memory, and the files read and write whole
 * sectors.
 *
 * The device copies to or from an address, the bytes' own, which
 * Mem.addr() gives: it holds until the next allocation, and nothing
 * allocates between it and the device's call. Every function takes
 * the disk's capability; the driver does nothing with it, the
 * protection being that a caller without one cannot call.
 *
 * dropped:
 * Against tiny-kernel's disks (KMachine's disk_dev and disk2_dev): the
 * second disk.
 *)

(*****************************************************************************)
(* Sectors *)
(*****************************************************************************)

(*s: constants [[Disk]] sectors *)
let sector_size : int = 1024

let sectors (_ : Cap.read) : int = io_ 2 2 0 0
(*e: constants [[Disk]] sectors *)

(*s: function [[Disk.check]] *)
let check (b : bytes) (off : int) : unit =
  if off < 0 || off + sector_size > Bytes.length b then
    invalid_arg "Disk: not a sector's bytes"
(*e: function [[Disk.check]] *)

(*s: function [[Disk.read]] *)
(* [read d s b off]: the sector s copied into b at off. Invalid_argument
 * when b has not sector_size bytes from off. A string's bytes start one
 * word after its address, after its length (micro/docs/machine.md). *)
let read (_ : Cap.read) (s : int) (b : bytes) (off : int) : unit =
  check b off;
  ignore (io_ 2 0 s (Mem.addr b + 4 + off))
(*e: function [[Disk.read]] *)

(*s: function [[Disk.write]] *)
(* [write d s b off]: the sector s becomes b's sector_size bytes at
 * off. *)
let write (_ : Cap.disk) (s : int) (b : bytes) (off : int) : unit =
  check b off;
  ignore (io_ 2 1 s (Mem.addr b + 4 + off))
(*e: function [[Disk.write]] *)
(*e: micro/kernel/devices/Disk.ml *)
