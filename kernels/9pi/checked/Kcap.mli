(* mini-9pi's capabilities (docs/plans/done/plan_kernel_caps.md), as xix's
 * Cap for a program: a function says in its first parameter's type
 * which of the kernel's powers it may use, < Kcap.user; .. >, and only
 * [main], which Main calls, makes the object of them all; Main hands
 * each module what it needs, a driver's [init] keeping its own in the
 * closures it registers.
 *
 * This file is OCaml's (dune's checked library types the kernel with
 * it); mini-ml compiles core/kcap/Kcap.ml, where a cap is () and its
 * types are not looked at. So the caps cost the kernel an argument,
 * and its behaviour is the same.
 *
 * The physical memory, named by what is reached in it, as tiny-kernel's
 * areas are (Kphys.mli): a process's pages ([user]), the screen
 * ([screen]), the SD card's DMA ([disk]), USB's ([usb]), the boot
 * image's files ([image]); the pages a driver allocates are Kpage's,
 * by the file system's cap ([fs]) or the speaker's ([sound]). A device's registers are its driver's cap's too (Kio.mli):
 * the SD controller's [disk], the USB controller's [usb], the PWM's
 * [sound], and the generator's [random]. The process table's walks and
 * slots are [procs]'s (Proc.mli). One power of all the memory would be
 * held by most of the kernel: a system call that checks a user's
 * address may page memory in (Fault.validaddr()).
 *)

type user_power
type fs_power
type screen_power
type sound_power
type disk_power
type usb_power
type image_power
type random_power
type procs_power

type user = < user : user_power >
type fs = < fs : fs_power >
type screen = < screen : screen_power >
type sound = < sound : sound_power >
type disk = < disk : disk_power >
type usb = < usb : usb_power >
type image = < image : image_power >
type random = < random : random_power >
type procs = < procs : procs_power >

type all = < user; fs; screen; sound; disk; usb; image; random; procs >

(* [main f] calls f with all the caps; a second call fails *)
val main : (all -> 'a) -> 'a
