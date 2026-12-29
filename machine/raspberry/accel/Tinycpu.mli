(* tiny-machine's processor run by mini-qemu itself, for tiny-machine
 * on mini-9pi (plan_nested_emulators_speed.md, "/dev/tinycpu"): the
 * lowest emulator runs the upper machine's instructions natively, as
 * the Turtles project's KVM runs a nested guest's (OSDI 2010).
 *
 * The device is a control page, then tiny-machine's memory, 256 MB, at
 * a physical address the board chooses (Board.tinycpu, which the
 * firmware's mailbox tells: a tag of mini-qemu's own). mini-9pi maps
 * both into
 * tiny-machine's process (a segment of class "tinycpu"), so the memory
 * tiny-machine's devices read and write is the one run here. A run is
 * what tiny-machine's JIT hook does (TinyMachineDevices.jit): the
 * registers, the pc and the stretch's window written in the control
 * page, then a store to its run word (of its last byte: mini-ml writes
 * an int32 of a Bigarray a byte at a time, and the page answers bytes
 * too). The store returns when k
 * instructions ran, or before one that needs the machine around the
 * processor: an access outside the window, a system call, an
 * instruction of the machine's own. How many ran is read back from the
 * run word, with the registers and the pc.
 *
 *     word    the control page (words of 32 bits)
 *     0-15    the registers
 *     16      the pc
 *     17-20   the window: lo, hi, off, top (TinyMachineCPU.step_in)
 *     21      k, the most to run
 *     22      run: a store runs; a load gives how many ran
 *     23      a load gives magic: the device is there
 *
 * The run is inside the guest's store, as a coprocessor's instruction:
 * no interrupt, no system call of mini-9pi's. QEMU and a Pi have no such
 * device, and tiny-machine runs its processor itself there. *)

(* its memory at [memory_at] from its address, [size] in all *)
val memory_at : int
val size : int
val magic : int

(* the device at [base], its two ranges mapped by
 * [map name base size device] *)
val create :
  base:int -> map:(string -> int -> int -> Memory.device -> unit) -> unit
