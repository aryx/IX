(* The machine of u-IX: its state, its instructions run one at a time,
 * its console. What each instruction does, the layout of an image, of
 * a frame and of a block are in micro/docs/machine.md, the file to
 * read with this one.
 *
 * This module is the host's, written in OCaml for the host (it reads
 * and writes words of 32 bits with Int32), like t-IX's TinyMachine:
 * the hardware u-IX runs on, not a part of u-IX. Its only u-ML part is
 * Opcode, which micro-ml shares.
 *
 * Allocation is a bump of hp until hl. When a block does not fit, the
 * machine calls the collector, a function of u-ML that the image names
 * (its hook), which collects or gives a new range [hp, hl); without a
 * hook, nothing is ever freed.
 *)

(* What the user does, as the host gives it: a key's byte, the mouse
 * at x y with its buttons (1 left, 2 middle, 4 right), nothing in the
 * time waited, or the end of the input. *)
type event = Key of int | Mouse of int * int * int | Timeout | End

type t = {
  mem : bytes;
  mutable pc : int;
  mutable sp : int;
  mutable fp : int;
  mutable hp : int;
  mutable hl : int;
  limit : int;  (* the heap's end, the stack's bottom *)
  hook : int;  (* the slot of the collector's closure, 0 if none *)
  mutable in_hook : bool;
  ops : Opcode.t array;
  trace : bool;
  mutable disk : bytes;  (* its sectors, empty when none *)
  (* The host, which the machine reaches only through these, so that
   * any host can run it (unix/, tiny/): *)
  mutable put : char -> unit;  (* a byte to the console *)
  mutable get : unit -> int;  (* the console's next byte, -1 at its end *)
  mutable say : string -> unit;  (* the machine's own messages *)
  mutable written : int -> unit;  (* the disk's sector at that offset *)
  mutable show : string -> unit;  (* a screen's pixels *)
  mutable wait : int -> event;  (* the next event, in ms at most *)
  mutable event : event;  (* the last one *)
  mutable entry : int;  (* the kernel's entry: a word the kernel sets *)
  mutable width : int;  (* the screen's, the host's choice (1024 by 768) *)
  mutable height : int;
  mutable screen : int;  (* the address last shown, 0 if none *)
}

(* create megs image trace: a machine of megs MiB, the image's bytes at
 * address 0, pc where the image says; trace: each instruction said as
 * it runs. The host's fields do nothing until the host sets them. *)
val create : int -> string -> bool -> t

(* The disk's sectors, in bytes. *)
val sector_size : int

val step : t -> unit

(* Pause: raised by the host in a device's call (the console's read,
 * the events' wait),
 * the machine stops before the instruction that called it, which runs
 * again when the machine resumes: run raises it. state m: its registers,
 * its screen's size and memory, as a file; resume s trace: the machine of such a state,
 * as it was (the disk apart, the host's: the same file as then). *)
exception Pause
val state : t -> string
val resume : string -> bool -> t

(* shown m: the pixels at the address last shown, "" if none: what a
 * host shows on resuming, the screen of then. *)
val shown : t -> string

(* run m: the instructions until HALT or the console's exit (the
 * program's status: micro-ml's images exit with 2 on an uncaught
 * exception), or a fault (3, said); the status. *)
val run : t -> int

(* counted m: run, and the instructions it ran (the one that stopped it
 * not counted), by opcode (Opcode.code's index). A run is the same each
 * time, to the instruction, when its input is (micro/tests/speed.sh,
 * micro/tests/measure.sh). *)
val counted : t -> int * int array
