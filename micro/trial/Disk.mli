(* The disk's driver: sectors read and written through a cache of a few
 * sectors, written back on sync() or when a slot is wanted for another
 * sector (the least recently used one). The files are built on it.
 *
 * Every function takes the disk's capability. The driver does nothing
 * with it: the protection is that a caller without one cannot call.
 *
 * The cache's buffers are in memory that the boot gives to init(),
 * outside the heap, so that the device copies to an address that does
 * not move and that the collector does not look at. A sector goes
 * between a buffer and a Bytes byte by byte, through Mem.
 *)

exception Bad_sector of int

(* init d area: the cache's buffers at the address area, slots *
 * Device.sector_size bytes. *)
val init : Cap.disk -> int -> unit

val slots : int

val sectors : Cap.disk -> int

(* get d s into: the sector s copied into the bytes into. *)
val get : Cap.disk -> int -> bytes -> unit

(* put d s from: the bytes from become the sector s, in the cache. *)
val put : Cap.disk -> int -> bytes -> unit

val sync : Cap.disk -> unit
