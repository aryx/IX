(* micro-cpu, u-IX's machine, run by tiny-machine: the device behind
 * tiny-kernel's microcpu call (plan_nested_emulators_speed.md, step 3).
 *
 * micro-machine, a t-IX program, interprets u-IX's instructions, some
 * 290 of tiny-cpu's for each. With this, it hands its registers and its
 * memory (a string of its process) to tiny-kernel, which hands them to
 * tiny-machine's device (TinyMachineDevices.microcpu), which runs them
 * here, by micro-machine's own code, micro/machine/Machine.ml, compiled
 * for this host with MachineWord.ml over tiny-machine's memory. It stops
 * before an instruction it leaves to micro-machine, which runs that one
 * by its own Machine.step and comes back (Machine.run_by):
 *
 *     micro-machine (t-IX)     tiny-kernel         tiny-machine (host)
 *     regs, u-IX's memory ---> microcpu: the -----> MicroCPU.run:
 *                              memory's address,    Machine.step until
 *                              the device's words   a device's call
 *     Machine.step, it    <-- the registers, <---- the registers, the
 *                              the count            count run
 *
 * So u-IX runs at the host's speed for micro-cpu, as a guest of KVM
 * runs at the processor's: KVM_RUN returns at an access to a device,
 * which the user-space emulator (QEMU) does, as micro-machine does the
 * call. The same instructions are run either way, so a run is the same
 * with and without it (micro/tests/tiny_long.sh's phrase and window).
 *
 * An instruction that faults (a bad address, a division by zero, the
 * stack's overflow) is left to micro-machine too, which says it: its
 * registers are put back, and what it stored before the fault, a FILL
 * stopped half way, is stored again the same way.
 *)

(* [run mem words]: the device's eight words (pc, sp, fp, the stack's
 * limit, the memory's address in mem and its size, the most
 * instructions to run), u-IX's machine run on them; the first three
 * and the count (words.(6)) set where it stopped. *)
val run : TinyMachineCPU.memory -> int array -> unit
(* Linked, the unit sets the device's hook (TinyMachineDevices.microcpu)
 * itself, as TinyMachineJitArm sets its own: nothing names it, so a
 * tiny-machine built without this folder has no micro-cpu, and
 * micro-machine on t-IX interprets u-IX alone. *)
