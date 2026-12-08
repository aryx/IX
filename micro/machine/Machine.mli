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
 * Allocation is a bump of hp until the stack's bottom, and nothing is
 * ever freed: stage 4 calls the collector, written in u-ML, instead.
 *)

type t = {
  mem : bytes;
  mutable pc : int;
  mutable sp : int;
  mutable fp : int;
  mutable trap : int;
  mutable hp : int;
  hl : int;
  ops : Opcode.t array;
  trace : bool;
}

(* create megs image trace: a machine of megs MiB, the image's words at
 * address 0, pc where the image says; trace: each instruction printed
 * on stderr as it runs. *)
val create : int -> int list -> bool -> t

val step : t -> unit

(* run m: the instructions until HALT, the console's exit, an uncaught
 * exception (status 2) or a fault (3, said on stderr); the status. *)
val run : t -> int
