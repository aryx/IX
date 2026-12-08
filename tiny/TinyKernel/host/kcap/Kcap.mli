(* tiny-kernel's capabilities, as OCaml checks them (as xix's caps
 * library is Cap's for ix's programs; docs/plans/plan_kernel_caps.md's
 * C8). A function of the kernel says in its first parameter's type
 * what it may reach, < Kcap.switch; .. >, and OCaml checks it in
 * dune's build (../dune's tiny_kernel_checked). tiny-ml and mini-ml
 * compile ../Kcap.ml instead, where a cap is (): they read an object
 * type without its names.
 *
 * A power is an abstract type: Kcap alone makes a value of the caps,
 * in main, once, which the boot (TinyKernel.ml) is given and hands
 * down to each module what it needs:
 * - switch: running a process (KMachine.k_run(), k_step(), k_tval()),
 *   the timer, the interrupts taken: KScheduler and the boot;
 * - device: a device's words (KMachine.dev_get(), dev_set()), the
 *   console, the halt: KDevices, KCalls, KIO, KScheduler and the boot.
 *   KFS holds none: it is given the disk's operation, a closure;
 * - user: a process's memory, its bytes read and written
 *   (KProcs.user(), ustr(), KMemory.mem_fetch(), mem_store()...):
 *   KCalls, KIO, KScheduler and the boot.
 * On tiny-machine every cap guards memory (a device's words are at
 * negative addresses, a process's above 32 MB); the next ones are each
 * a region of the kernel's own memory, which its module alone reaches
 * by peek and poke, named by what it holds:
 * - frames: a process's registers, where kentry.s saves them
 *   (KProcs.reg(), set_reg()): KCalls, KIO, KScheduler;
 * - fs: the file system's buffers, superblocks and maps
 *   (KFS.fs_mount(), fs_read_at()...), and the boot image's files
 *   (KFiles.load(), contents()): KCalls, KIO, the boot, KMachine's
 *   halt (its sync);
 * - screen: the screen's pixels and the images' (KGraphics.draw(),
 *   font_mask(), messages()): KIO (a write of /dev/draw), KDevices
 *   (the font, made in its init);
 * - sound: the sound's ring (KAudio.mix(), mix_sound()): KDevices. *)

type switch_power
type device_power
type user_power
type frames_power
type fs_power
type screen_power
type sound_power

type switch = < switch : switch_power >
type device = < device : device_power >
type user = < user : user_power >
type frames = < frames : frames_power >
type fs = < fs : fs_power >
type screen = < screen : screen_power >
type sound = < sound : sound_power >

(* [main f] calls f with all the caps; a second call fails *)
(* all the caps, the boot's, the scheduler's *)
type all = < switch; device; user; frames; fs; screen; sound >

val main : (all -> 'a) -> 'a
