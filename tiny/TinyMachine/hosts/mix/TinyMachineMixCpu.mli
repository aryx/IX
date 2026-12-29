(* tiny-machine's processor run by mini-qemu (/dev/tinycpu,
 * plan_nested_emulators_speed.md): under mini-qemu -tinycpu, mini-9pi
 * gives a segment of class "tinycpu", the control page of mini-qemu's
 * device then 256 MB (machine/raspberry/accel/Tinycpu.mli). The machine's memory
 * is then that segment (TinyMachineCPU.made), and the JIT's hook
 * (TinyMachineDevices.jit) a run of the device: the registers and the
 * stretch's window written in the control page, a store to its run
 * word, mini-qemu running the instructions natively inside that store,
 * then how many ran and the registers read back.
 *
 *     tiny-machine                         mini-qemu
 *     TinyMachineDevices.ticks
 *       jit mc lo hi off top k
 *         registers, pc, window, k  -->    control page
 *         store 0 to run word        -->   TinyMachineCPU.step_in, k
 *                                          at most, natively
 *         ran, registers, pc        <--    the store returns
 *
 * Under QEMU or on a Pi, segattach refuses the class, and tiny-machine
 * runs its processor itself, by its JIT or its interpreter. *)

(* the segment attached and the hooks set; false when there is none *)
val use : unit -> bool
