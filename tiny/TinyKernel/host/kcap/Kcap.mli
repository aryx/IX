(* tiny-kernel's capabilities, as OCaml checks them (as xix's caps
 * library is Cap's for ix's programs; docs/plans/done/plan_kernel_caps.md's
 * C8). A function of the kernel says in its first parameter's type
 * what it may reach, < Kcap.switch; .. >, and OCaml checks it in
 * dune's build (../dune's tiny_kernel_checked). tiny-ml and mini-ml
 * compile ../machine/Kcap.ml instead, where a cap is (): they read an object
 * type without its names.
 *
 * A power is an abstract type: Kcap alone makes a value of the caps,
 * in main, once, which the boot (TinyKernel.ml) is given and hands
 * down to each module what it needs:
 * - switch: running a process (KMachine.k_run(), k_step(), k_tval()),
 *   the timer, the interrupts taken and those between cores
 *   (KMachine.ipi_dev), the machine's halt: KScheduler, KCalls and the
 *   boot.
 * A device's words (KMachine.dev_get(), dev_set()) need the cap its
 * type says, < Kcap.network; .. > dev for net_dev:
 * - console: the keys typed, the text written (KMachine.puts(),
 *   k_console()): KScheduler, KIO, the boot;
 * - mouse: where it is, and its look: KScheduler, KDevices's init;
 * - network: the packets' device: KIO, KCalls, KScheduler;
 * - disk: the two disks' words, the boot's alone: KFS is given their
 *   operation, a closure, and needs no cap of a device;
 * - speaker: the samples played: KDevices, the boot;
 * - clock: the date at boot (KDevices.date()): KCalls, KIO by it;
 * - random: the machine's seed for the programs: KCalls.
 * - user: a process's memory, its bytes read and written
 *   (KProcs.user(), ustr(), KMemory.mem_fetch(), mem_store()...):
 *   KCalls, KIO, KScheduler and the boot.
 * On tiny-machine every cap guards memory (a device's words are at
 * negative addresses, a process's above 32 MB); the next ones are each
 * a region of the kernel's own memory, which its module alone reaches
 * by peek and poke, named by what it holds:
 * - trapframes: a process's registers, where kentry.s saves them at a
 *   trap, as xv6's struct trapframe (KProcs.reg(), set_reg()): KCalls,
 *   KIO, KScheduler;
 * - fs: the file system's buffers, superblocks and maps
 *   (KFS.fs_mount(), fs_read_at()...), and the boot image's files
 *   (KFiles.load(), contents()): KCalls, KIO, the boot, KMachine's
 *   halt (its sync);
 * - screen: the screen's pixels and the images' (KGraphics.draw(),
 *   font_mask(), messages()): KIO (a write of /dev/draw), KDevices
 *   (the font, made in its init);
 * - sound: the sound's ring (KAudio.mix(), mix_sound()): KDevices.
 *
 * design:
 * Three ways to say who may do what:
 * - an abstract type: its module alone makes a value of it or looks
 *   inside, as KMemory.uaddr#, a user's address. It guards data, not
 *   an effect: an .mli says what a module offers, not who may call;
 * - a resource: a value of an abstract type that stands for what is
 *   reached, made by one function and handed down, as a KFS.fs#, made
 *   by KFS.fs_mount(), stands for a disk. Holding one could be the
 *   right to use it, with no cap besides;
 * - a token, a cap of Kcap: a value that carries nothing, made once
 *   by Kcap.main() and handed down from the boot.
 * What a token brings, and an .mli alone does not, is the chain of
 * callers that need the power, written in their types: KScheduler
 * never draws, KFiles.walk() reads the disks. One object holds
 * several, cut to what a function needs (< Kcap.screen; Kcap.sound >
 * for the SDL TinyLibSystem).
 * A resource shows that chain only where it is in the signature, and
 * it often is not: the disk's fs is inside a KFiles.node#, which
 * walk(), dir_of() and the calls that open or remove a name take. So
 * the kernel's caps are all tokens, one consistent set (the devices,
 * a process's memory, the kernel's regions, the disks), and a KFS.fs
 * says which disk, not whether one may be used: as xix's Cap.open_in
 * goes with a path. *)

type switch_power
type console_power
type mouse_power
type network_power
type disk_power
type speaker_power
type clock_power
type random_power
type user_power
type trapframes_power
type fs_power
type screen_power
type sound_power

type switch = < switch : switch_power >
type console = < console : console_power >
type mouse = < mouse : mouse_power >
type network = < network : network_power >
type disk = < disk : disk_power >
type speaker = < speaker : speaker_power >
type clock = < clock : clock_power >
type random = < random : random_power >
type user = < user : user_power >
type trapframes = < trapframes : trapframes_power >
type fs = < fs : fs_power >
type screen = < screen : screen_power >
type sound = < sound : sound_power >

(* [main f] calls f with all the caps; a second call fails *)
(* all the caps, the boot's, the scheduler's *)
type all =
  < switch; console; mouse; network; disk; speaker; clock; random; user;
    trapframes; fs; screen; sound >

val main : (all -> 'a) -> 'a
