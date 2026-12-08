(* The devices' registers, as mini-9pi's drivers reach them:
 * lib_machine's Machine.io_ externals, each access naming its device's
 * registers, whose type says the cap it needs, as Kphys does for the
 * memory (plan_kernel_caps.md, C4):
 *
 *     Kio.get16 caps Kio.sd (base + status) false    types only if
 *                                                    caps has Kcap.disk
 *
 * A device's registers are the ranges of offsets (from the peripherals'
 * base, Machine.io_get16()'s) that its driver uses, and an access out of
 * them is refused with Error: the SD driver cannot write the PWM's, nor
 * a wrong constant another device's. The ranges are the boards' (the Pi
 * 1, 2 and 3's peripherals: the same offsets).
 *
 *     sd      the SD controller (0x300000), DMA channel 4's      Kcap.disk
 *     usb     the DWC controller (0x980000)                      Kcap.usb
 *     sound   GPIO's pins 40 to 49, the PWM's clock, the PWM,    Kcap.sound
 *             DMA channel 5's
 *     random  the generator (0x104000)                           Kcap.random
 *
 * The DMA's enable register (0x7ff0) is the channels' together: in both
 * sd's and sound's. Machine.io_ stays lib_machine's (its timer, its
 * UART, the C runtime's USB transfers are below the caps); in mini-9pi
 * only this module names it (analyze.dl).
 *)

type 'c regs
val sd : < Kcap.disk; .. > regs
val usb : < Kcap.usb; .. > regs
val sound : < Kcap.sound; .. > regs
val random : < Kcap.random; .. > regs

(* Machine.io_probe(), io_get16(), io_set32(), io_run(), io_read_fifo()
 * and io_write_fifo(), each after its offset's check *)
val probe : 'c -> 'c regs -> int -> bool
val get16 : 'c -> 'c regs -> int -> bool -> int
val set32 : 'c -> 'c regs -> int -> int -> int -> unit
val run : 'c -> 'c regs -> int -> int -> int -> int -> int -> int
val read_fifo : 'c -> 'c regs -> int -> int -> string
val write_fifo : 'c -> 'c regs -> int -> string -> unit
