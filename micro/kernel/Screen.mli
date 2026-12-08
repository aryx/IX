(* The screen's driver, by the machine's device 3: width by height
 * pixels, a byte each (red, green and blue in 3, 3 and 2 bits), which
 * the machine shows when given them. The pixels are a bytes of the
 * heap, Graphics' bitmap: show() gives the device their address, which
 * holds since IO does not allocate (as Disk does). *)

val width : Cap.screen -> int
val height : Cap.screen -> int

(* show s pixels: the screen becomes pixels, width * height bytes, a
 * row after the other. *)
val show : Cap.screen -> bytes -> unit
