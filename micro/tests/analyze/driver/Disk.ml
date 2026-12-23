(* kernel/devices/Disk.ml's functions, and one more, size, that takes no
 * capability: anyone may ask the disk its size through it, so
 * tests/analyze.sh expects rule 5's report on it. *)
let sector_size : int = 1024

let sectors (_ : Cap.read) : int = io_ 2 2 0 0
let size () : int = io_ 2 2 0 0

let read (_ : Cap.read) (s : int) (b : bytes) (off : int) : unit =
  ignore (io_ 2 0 s (Mem.addr b + 4 + off))

let write (_ : Cap.disk) (s : int) (b : bytes) (off : int) : unit =
  ignore (io_ 2 1 s (Mem.addr b + 4 + off))
