(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See KMachine.mli *)

(*****************************************************************************)
(* The machine: kentry.s's, kcopy.s's and kruntime.c's functions *)
(*****************************************************************************)

external k_init_ : unit -> unit = "k_init"
external k_run_ : int -> int = "k_run"
external k_step_ : int -> int = "k_step"
external k_tval_ : unit -> int = "k_tval"
external k_timer_ : int -> unit = "k_timer"
external k_ie_ : int -> unit = "k_ie"
external k_clock : unit -> int = "k_clock"
external k_rate : unit -> int = "k_rate"
external k_cores : unit -> int = "k_cores"
external k_end : unit -> int = "k_end"
(* the devices' words and the console's byte, raw: KRaw's memory
 * otherwise (analyze.dl's rule) *)
external peek_ : int -> int = "peek"
external poke_ : int -> int -> unit = "poke"
external pokeb_ : int -> int -> unit = "pokeb"
external k_console_ : int -> int -> unit = "k_console"
external k_font : unit -> int = "k_font"
external k_font_size : unit -> int = "k_font_size"

let k_init (_ : < Kcap.switch; .. >) = k_init_ ()
let k_run (_ : < Kcap.switch; .. >) f = k_run_ f
let k_step (_ : < Kcap.switch; .. >) f = k_step_ f
let k_tval (_ : < Kcap.switch; .. >) = k_tval_ ()
let k_timer (_ : < Kcap.switch; .. >) n = k_timer_ n
let k_console (_ : < Kcap.console; .. >) a n = k_console_ a n

(* a device: its address, a negative number; 'c, the caps it needs, is
 * only in its type, so the caps given to dev_get must have them *)
type 'c dev = int
let dev_get (_ : 'c) (d : 'c dev) off = peek_ (d + off)
let dev_set (_ : 'c) (d : 'c dev) off v = poke_ (d + off) v

(* The memory. The first 32 MB are the kernel's (kruntime.c says how they
 * are used): its image, the processes' frames, the images it draws, the
 * screen, its heap. The processes' memory is above, KMemory's:
 * a partition of the size a program asks for (1 MB if it does not say),
 * found when it starts. There are at most [nslots] processes; a slot is
 * a process's frame: tiny-build -j 4 alone runs four rc and four
 * compilers of 32 MB *)
let nslots = 16
let frame slot = KRaw.trapframes_at + (slot * 68)
(* The devices are at the top of memory. Their addresses are written as
 * negative numbers, which the machine takes modulo its memory size, so
 * the kernel works whatever that size is (-16 is the last 16 bytes). *)
let cons_out : < Kcap.console; .. > dev = -16
let halt_dev : < Kcap.switch; .. > dev = -12
let cons_in : < Kcap.console; .. > dev = -8
let mouse_dev : < Kcap.mouse; .. > dev = -4
(* the network's four words (an address, a length, a command, whether
 * there is a wire), and a packet's place in memory, after the frames *)
let net_dev : < Kcap.network; .. > dev = -48
let net_buf = KRaw.net_at
(* the speaker's word (its ring's address written, the samples played
 * read), and its ring, in the megabytes nothing else uses *)
let speaker_dev : < Kcap.speaker; .. > dev = -52
let ring_at = KRaw.ring_at
(* a disk's four words: a block, an address, a command, a status; the
 * first, read, is the disk's size in blocks (0: no disk). The first
 * disk's, the root's, and the second's, the sources' *)
let disk_dev : < Kcap.disk; .. > dev = -32
let disk2_dev : < Kcap.disk; .. > dev = -80
(* the date at the boot, seconds since 2000-01-01 (the machine's) *)
let date_dev : < Kcap.clock; .. > dev = -56
(* the seed, for the programs' first random numbers (the machine's;
 * 0: none) *)
let seed_dev : < Kcap.random; .. > dev = -60
(* The cores (plan_tiny_multicore.md): the kernel is core 0's, the
 * others run processes only (kentry.s's slave). Core k's mailbox: the
 * frame to run (0: none), the window (base, size), the slice; then
 * the trap's cause and value, posted. The interrupt between cores:
 * core k's raised by storing k at -64(r0); read, the cores that raised
 * this one's. *)
let cores = k_cores ()
let ipi_dev : < Kcap.switch; .. > dev = -64
(* micro-cpu, u-IX's machine, run by this one (TinyMachineDevices's
 * micro_dev): eight words, pc, sp, fp, the stack's limit, the memory's
 * address and size, the most instructions to run, then the command (1
 * runs it; read, whether the machine has one) *)
let micro_dev : < Kcap.switch; .. > dev = -112
let mailbox k = KRaw.mailbox_at + (64 * k)
(* the interrupts taken, the cores' always when there are several *)
let k_ie (_ : < Kcap.switch; .. >) sources =
  k_ie_ (if cores > 1 then sources lor 32 else sources)

(* a trap's cause, the machine's number (TinyMachineDevices's 1 to 4)
 * read once, where k_run, k_step or a core's mailbox gives it *)
type cause = Trap_sys | Trap_illegal | Trap_fault | Trap_intr
let cause_of n =
  match n with
  | 1 -> Trap_sys
  | 2 -> Trap_illegal
  | 3 -> Trap_fault
  | _ -> Trap_intr
(* the number again, for a message *)
let cause_code c =
  match c with
  | Trap_sys -> 1
  | Trap_illegal -> 2
  | Trap_fault -> 3
  | Trap_intr -> 4

(* the timer's period *)
(* The timer's period is 2.5 ms of the machine's time, whatever its
 * speed: 20,000 instructions at 8 million a second. The programs count
 * time in these ticks (a game's frames, IL's waits, ping), so they run
 * at the same pace on a faster machine. *)
let tick = let r = k_rate () in if r < 400 then 20000 else r / 400

let puts (_ : < Kcap.console; .. >) s =
  for i = 0 to String.length s - 1 do pokeb_ cons_out (Char.code s.[i]) done
(* (what the disk has not been told yet is told first) *)
let halt (caps : < Kcap.switch; Kcap.fs; .. >) status =
  KFS.fs_sync caps; dev_set caps halt_dev 0 status
