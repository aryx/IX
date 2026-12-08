(* The physical memory, as mini-9pi's modules reach it: lib_machine's
 * Machine.Phys, each access naming an area whose type says the cap it
 * needs, as tiny-kernel's KRaw does (plan_kernel_caps.md, C2):
 *
 *     Kphys.read caps Kphys.disk_area pa n   types only if caps has
 *                                            Kcap.disk
 *
 * An area says which memory a function means, and its cap who may mean
 * it. The buffers at fixed addresses are ranges too (C3), each access
 * checked within them, Error raised out of them; a process's pages and
 * the boot image are kinds of memory, at any address (Fault's tables
 * hold the pages' addresses). The pages a driver allocates for itself
 * (Kfs's cache, the speaker's blocks) are Kpage's, not areas.
 *
 *     user_area    a process's pages (Fault, Usermem, Main)   Kcap.user
 *     screen_area  the framebuffer (Kdraw's to_screen)        Kcap.screen
 *     disk_area    the SD card's two DMA pages (Emmc)         Kcap.disk
 *     usb_area     USB's two pages of transfers (Usbdwc)      Kcap.usb
 *     image_area   the boot image's files (Devroot)           Kcap.image
 *
 * Machine.Phys stays lib_machine's, for lib_machine itself and the
 * other kernels; in mini-9pi only this module names it (analyze.dl).
 * A cap is () under mini-ml: what a call costs more is its two arguments
 * and, in a range's area, the check.
 *)

type 'c area
val user_area : < Kcap.user; .. > area
val screen_area : < Kcap.screen; .. > area
val disk_area : < Kcap.disk; .. > area
val usb_area : < Kcap.usb; .. > area
val image_area : < Kcap.image; .. > area

(* [screen caps pa n]: the framebuffer, n bytes at pa (Kdraw.init()) *)
val screen : < Kcap.screen; .. > -> int -> int -> unit

(* [read caps a pa n]: n bytes at pa; [write caps a pa s];
 * [write_sub caps a pa s off n], s's n bytes from off *)
val read : 'c -> 'c area -> int -> int -> string
val write : 'c -> 'c area -> int -> string -> unit
val write_sub : 'c -> 'c area -> int -> string -> int -> int -> unit

(* [copy caps a dst src n]: n bytes, both in a *)
val copy : 'c -> 'c area -> int -> int -> int -> unit

(* a half-word, a word *)
val set16 : 'c -> 'c area -> int -> int -> unit
val set32 : 'c -> 'c area -> int -> int -> unit

(* [sync caps a pa n]: n bytes a process wrote and will run, put in
 * memory and out of the instructions' cache (Machine.Phys's sync) *)
val sync : 'c -> 'c area -> int -> int -> unit
