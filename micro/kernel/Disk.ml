(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Disk.mli
 *)

let sector_size : int = 1024

let sectors (_ : Cap.disk) : int = io_ 2 2 0 0

(* A string's bytes start one word after its address, after its
 * length (micro/docs/machine.md). *)
let check (b : bytes) (off : int) : unit =
  if off < 0 || off + sector_size > Bytes.length b then
    invalid_arg "Disk: not a sector's bytes"

let read (_ : Cap.disk) (s : int) (b : bytes) (off : int) : unit =
  check b off;
  ignore (io_ 2 0 s (Mem.addr b + 4 + off))

let write (_ : Cap.disk) (s : int) (b : bytes) (off : int) : unit =
  check b off;
  ignore (io_ 2 1 s (Mem.addr b + 4 + off))
