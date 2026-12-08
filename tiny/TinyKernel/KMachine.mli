(* TinyKernel's machine: how the kernel, written in ML, reaches
 * tiny-machine. It is made of the externals of three files:
 * - kentry.s runs a process until it traps, and handles the timer and
 *   the interrupts;
 * - kcopy.s copies and zeroes bytes;
 * - kruntime.c reads and writes words, and moves strings to and from
 *   memory.
 * It also gives the addresses of the devices, at the top of memory.
 *
 *     the kernel in ML   ──peek/poke──►   a device's words (-16 is the
 *                                         last 16 bytes, whatever the size)
 *                        ──k_run──────►   a process runs until its trap;
 *                                         the cause (Trap_sys, Trap_fault...)
 *                                         comes back
 *
 * The first 32 MB belong to the kernel (kruntime.c explains how they
 * are used): its image, the processes' frames, the images it draws in,
 * the screen, and its heap. The processes' memory is above, managed by
 * KMemory. A device's address is a negative number, which the machine
 * takes modulo its memory size, so the kernel works whatever that
 * size is.
 *
 * others:
 * Plan 9's kernel reaches its hardware the same way, through a few
 * functions in assembly (each port's l.s) below the C code. Here they
 * are below ML, and the devices are words at fixed addresses.
 *)

(* The kernel's capabilities, Kcap's: a function says in its first
 * parameter's type what it may reach, < Kcap.switch; .. >, given by
 * the boot, which Kcap.main() alone gives them. The memory's peek and
 * poke take none yet: the kernel's own tables are in memory, every
 * module's (plan_kernel_caps.md's C8). *)

(* From kentry.s. k_run runs a process's frame until a trap and returns
 * the cause; k_step runs one instruction. *)
val k_init : < Kcap.switch; .. > -> unit
val k_run : < Kcap.switch; .. > -> int -> int
val k_step : < Kcap.switch; .. > -> int -> int
val k_tval : < Kcap.switch; .. > -> int
val k_timer : < Kcap.switch; .. > -> int -> unit
external k_clock : unit -> int = "k_clock"

(* From kcopy.s and kruntime.c. k_end is where the kernel's image ends. *)
external k_copy : int -> int -> int -> unit = "k_copy"
external k_zero : int -> int -> unit = "k_zero"
external k_end : unit -> int = "k_end"
external peek : int -> int = "peek"
external poke : int -> int -> unit = "poke"
external k_string : int -> int -> string = "k_string"
external k_blit : string -> int -> int -> int -> unit = "k_blit"
(* [k_console caps a n] writes memory's n bytes at a on the console *)
val k_console : < Kcap.console; .. > -> int -> int -> unit
external k_font : unit -> int = "k_font"
external k_font_size : unit -> int = "k_font_size"

(* [frame slot] is where kentry.s saves the slot's registers. *)
val nslots : int
val frame : int -> int

(* The devices, a word each or several: [dev_get caps d off] reads d's
 * word at the byte offset off, [dev_set caps d off v] writes it. A
 * device is not an address: peek cons_in does not type. Its type says
 * the cap it needs, 'c in 'c dev, which the caps given must have:
 * dev_get caps net_dev 4 is typed only if caps has Kcap.network.
 * date_dev holds the date at boot. net_buf, where a packet is, and
 * ring_at, the speaker's ring, are memory. *)
type 'c dev
val dev_get : 'c -> 'c dev -> int -> int
val dev_set : 'c -> 'c dev -> int -> int -> unit
val cons_in : < Kcap.console; .. > dev
val mouse_dev : < Kcap.mouse; .. > dev
val net_dev : < Kcap.network; .. > dev
val net_buf : int
val speaker_dev : < Kcap.speaker; .. > dev
val ring_at : int
val disk_dev : < Kcap.disk; .. > dev
val disk2_dev : < Kcap.disk; .. > dev
val date_dev : < Kcap.clock; .. > dev
val seed_dev : < Kcap.random; .. > dev

(* The cores (plan_tiny_multicore.md); ipi_dev interrupts another core. *)
val cores : int
val ipi_dev : < Kcap.switch; .. > dev
val mailbox : int -> int

(* Chooses which interrupts are taken; with several cores, ipi is
 * added. *)
val k_ie : < Kcap.switch; .. > -> int -> unit

(* [cause_of n] decodes the number k_run, k_step or a mailbox gives; it
 * is read once. [cause_code] gives the number back, for a message. *)
type cause = Trap_sys | Trap_illegal | Trap_fault | Trap_intr
val cause_of : int -> cause
val cause_code : cause -> int

(* The timer's period is a 400th of a second, counted in machine
 * instructions. *)
val tick : int

(* [puts caps s] writes s on the console. [halt caps status] commits
 * the disks' changes, then stops the machine. *)
val puts : < Kcap.console; .. > -> string -> unit
val halt : < Kcap.switch; Kcap.fs; .. > -> int -> unit
