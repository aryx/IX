(* The physical memory, as mini-9pi's modules reach it: lib_machine's
 * Machine.Phys, each access naming an area whose type says the cap it
 * needs, as tiny-kernel's KRaw does (plan_kernel_caps.md, C2):
 *
 *     Kphys.read caps Kphys.fs_area pa n     types only if caps has
 *                                            Kcap.fs
 *
 * An area is a kind of memory, not a range: a process's pages, the file
 * system's cache, the DMA buffers are pages allocated anywhere
 * (Mmu.kalloc()), so the address is not checked against it; the area
 * says which memory a function means, and its cap who may mean it.
 *
 *     user_area    a process's pages (Fault, Usermem, Main)   Kcap.user
 *     fs_area      Kfs's cache                                Kcap.fs
 *     screen_area  the screen (Kdraw's to_screen)             Kcap.screen
 *     sound_area   the speaker's DMA blocks (Devaudio)        Kcap.sound
 *     disk_area    the SD card's DMA (Emmc)                   Kcap.disk
 *     usb_area     USB's buffers (Usbdwc)                     Kcap.usb
 *     image_area   the boot image's files (Devroot)           Kcap.image
 *
 * Machine.Phys stays lib_machine's, for lib_machine itself and the
 * other kernels; in mini-9pi only this module names it (analyze.dl).
 * An area is (), and a cap too under mini-ml: what a call costs more is
 * its two arguments.
 *)

type 'c area
val user_area : < Kcap.user; .. > area
val fs_area : < Kcap.fs; .. > area
val screen_area : < Kcap.screen; .. > area
val sound_area : < Kcap.sound; .. > area
val disk_area : < Kcap.disk; .. > area
val usb_area : < Kcap.usb; .. > area
val image_area : < Kcap.image; .. > area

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
