(* A guest's memory. It is made of segments of bytes at addresses, and
 * every access is checked against them. It is the bus that the CPU
 * loads and stores through (plan_arm.md, decision 4). An access outside
 * every segment raises Fault, which is the guest's segmentation fault.
 *
 *   map m ~base:0x80a0 ~size:0x6ee8 "text"
 *   load32 m 0x80cc                       reads the word at the entry
 *
 * Addresses and values are words (Bits). They are compared unsigned,
 * so that the same code is right under js_of_ocaml. The memory is
 * little-endian. Unaligned words and halfwords are allowed, as ARMv6
 * and later allow them to user programs.
 *
 * There are two kinds of segment, and the CPU cannot tell which kind
 * it touches:
 *
 *     a Plan 9 program's (mini-5i)       a board's (mini-qemu's Pi 1)
 *     0x1000    "text"   bytes           0x00000000  "ram"   bytes
 *     then      "data"   bytes           0x20003000  "systimer"  a device
 *     then      "heap"   bytes, grown    0x20201000  "uart0"     a device
 *     at the top "stack" bytes           ...
 *
 * Bytes are an array. A device is two functions, read and write. A
 * store to 0x20201000 stores nothing: it calls the UART's write with
 * offset 0, which prints a character. Nothing else connects the
 * processor to its devices, here or on the board.
 *
 * Where it stands: the cores (Arm32, Arm64) load and store through
 * it, with physical addresses (the MMUs translate the addresses
 * before). The personalities (Linux, Plan9) read a system call's
 * strings and buffers from it, and grow its heap. A board maps its RAM
 * and each device of machine/raspberry/ once, at its address.
 *
 * design:
 * Memory-mapped I/O. A device's registers answer at addresses, and
 * the instructions that drive a disk or a screen are the ordinary load
 * and store. No instruction of the processor is about I/O, a driver is
 * C code that writes through a pointer, and one protection mechanism,
 * the MMU, covers both memory and devices. The PDP-11 worked this way
 * (its top 8 KB were the devices), and so does ARM. The other school
 * gives I/O its own instructions and its own space of port numbers
 * (the 8080's in and out, which every x86 kept).
 *
 * worse-is-better:
 * An unmapped address is a fault, and nothing is subtler than that.
 * A bus error is not told apart from a segmentation fault, a segment
 * has no access rights (the text can be written), and there is no
 * alignment trap. When a real system would refuse an access and this
 * module allows it, a wrong program runs here. Rights are the MMU's
 * work when there is one. *)

type t

exception Fault of int

val create : unit -> t

(* maps a zeroed segment *)
val map : t -> base:int -> size:int -> string -> unit

(* maps a segment made of the caller's bytes (a board's RAM) *)
val map_bytes : t -> base:int -> string -> Bytes.t -> unit

(* a device, which answers loads and stores of 1, 2 or 4 bytes by
 * their offset in its range (a board's registers). Where ranges
 * overlap, the last one mapped wins. *)
type device = { read : int -> int -> int; write : int -> int -> int -> unit }

val map_device : t -> base:int -> size:int -> string -> device -> unit

(* resize grows or shrinks the segment's end (brk); segment_end gives
 * its end *)
val resize : t -> string -> size:int -> unit
val segment_end : t -> string -> int

(* takes out the RAM segment at [base] (munmap) *)
val unmap : t -> base:int -> unit

val load8 : t -> int -> int
val load16 : t -> int -> int
val load32 : t -> int -> int
val store8 : t -> int -> int -> unit
val store16 : t -> int -> int -> unit
val store32 : t -> int -> int -> unit

(* arm64's doublewords, as Int64, because an int has 63 bits, or 32
 * under js_of_ocaml *)
val load64 : t -> int -> int64
val store64 : t -> int -> int64 -> unit

val write_string : t -> int -> string -> unit
val read_string : t -> int -> int -> string

(* the RAM's own bytes that hold the [n] bytes at an address, and
 * their offset in them. It is read_string without the copy. *)
val direct : t -> int -> int -> Bytes.t * int

(* a NUL-terminated string at the address *)
val read_cstring : t -> int -> string

(* set when a debugger wrote the memory, for example a breakpoint in
 * the text (mini-5i's /proc, Proc9), and by Plan 9's segflush
 * (Plan9). The processor's cache of decoded
 * instructions is then dropped (Cpu); no store does that otherwise. *)
val code_written : bool ref
