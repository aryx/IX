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
  mutable trap : int;
  mutable hp : int;
  mutable hl : int;
  limit : int;  (* the heap's end, the stack's bottom *)
  hook : int;  (* the slot of the collector's closure, 0 if none *)
  mutable in_hook : bool;
  ops : Opcode.t array;
  trace : bool;
  mutable disk : bytes;  (* its sectors, empty when none *)
  mutable disk_file : out_channel option;  (* where a write goes too *)
  mutable show : string -> unit;  (* a screen's pixels to the host *)
  mutable wait : int -> event;  (* the next event, in ms at most *)
  mutable event : event;  (* the last one *)
  mutable entry : int;  (* the kernel's entry: a word the kernel sets *)
}

(* create megs image trace: a machine of megs MiB, the image's words at
 * address 0, pc where the image says; trace: each instruction printed
 * on stderr as it runs. *)
val create : int -> int list -> bool -> t

(* attach m file: the disk of m is file's sectors of 1024 bytes, a new
 * file of 2 MiB if there is none; each sector written goes to the file
 * at once. *)
val attach : t -> string -> unit

(* The screen: width by height pixels, a byte each, red, green and
 * blue in 3, 3 and 2 bits. *)
val width : int
val height : int

val step : t -> unit

(* run m: the instructions until HALT, the console's exit, an uncaught
 * exception (status 2) or a fault (3, said on stderr); the status. *)
val run : t -> int
