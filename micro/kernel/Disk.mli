(* The disk's driver: a sector between the disk and a bytes, by the
 * machine's device 2 (micro/docs/machine.md). No cache: the machine's
 * disk is the host's memory, and the files read and write whole
 * sectors.
 *
 * The device copies to or from an address, the bytes' own, which
 * Mem.addr() gives: it holds until the next allocation, and nothing
 * allocates between it and the IO instruction. Every function takes
 * the disk's capability; the driver does nothing with it, the
 * protection being that a caller without one cannot call.
 *)

val sector_size : int

val sectors : Cap.disk -> int

(* read d s b off: the sector s copied into b at off. Invalid_argument
 * when b has not sector_size bytes from off. *)
val read : Cap.disk -> int -> bytes -> int -> unit

(* write d s b off: the sector s becomes b's sector_size bytes at
 * off. *)
val write : Cap.disk -> int -> bytes -> int -> unit
