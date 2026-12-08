(* The machine's devices, by the one instruction that asks the host:
 * io device operation a b, which returns an int. Like Mem, only the
 * kernel's modules use it: the drivers, which take a capability and
 * then call io().
 *
 * On the host (this directory's Device.ml), the disk is simulated: a
 * Bytes of sectors, copied to and from Mem.
 *)

val disk : int

(* The disk's operations: read sector address, write sector address
 * (a sector of sector_size bytes, to or from the memory at address);
 * and its size in sectors. *)
val read : int
val write : int
val sectors : int

val sector_size : int

(* io device operation a b *)
val io : int -> int -> int -> int -> int

(* The host's only: the count of sectors read and written, for the
 * tests to see the cache work. *)
val transfers : int ref
