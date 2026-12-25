(* tiny-machine on m-IX: a Plan 9 program for mini-9pi, built by
 * mini-mk O=5 OS=plan9, where it is tiny-machine
 * (plan_tiny_under_mini.md, step 2). The folder is named for the system
 * that hosts the machine, as micro/machine/hosts/tix/ is u-IX's machine on
 * t-IX: it needs mini-9pi's 1 GB of addresses a process (the machine's
 * memory out of the heap) and m-IX's lib_core and lib_graphics. It runs
 * the same machine as TinyMachineMain.ml, TinyMachineCPU and
 * TinyMachineDevices, with a console and disks, and with -window its
 * screen in a window of mini-rio's (TinyMachineMixWindow, step 4),
 * and with -net dir the wire's other end, its documents dir's files
 * (TinyMachinePeer, TinyMachineFiles), but no -net-out, since the
 * helper that fetches a page is a Unix program. The speaker plays to
 * /dev/audio when it opens: on a Pi 1, not under QEMU.
 *
 * Plan 9 has no select, so the console cannot be asked whether a key
 * waits. A reader process waits for the keys instead and writes them to
 * a pipe; the machine looks at the pipe's length, which on Plan 9 is
 * the bytes waiting in it, and reads only when it is not 0. This is
 * Plan 9's way: a process waits for you (lib_core's Source does the
 * same for programs of threads; tiny-machine's loop never waits, so it
 * looks instead).
 *
 *     console --read--> reader process --write--> pipe
 *                                                   |
 *                 machine: fstat, then read <-------+
 *
 * Input that is not a console (a file, a here document) is read whole
 * before the machine starts, as TinyMachineMain.ml does. With -window there
 * is no reader: the window's keys are the console's.
 *
 * Only mini-mk builds it, not dune: its window is over lib_graphics,
 * which stands on m-IX's lib_core, and dune's tiny programs on
 * tiny_lib_core, the two defining the same modules (Exit...).
 *
 * others:
 * Plan 9's own programs that wait on several things at once use
 * processes or libthread's procs and channels (rio, acme). Unix's
 * select (4.2BSD, 1983) asks the kernel which descriptors are ready. *)

(* [run caps disks cores window keys net image]: the machine until it
 * halts, its code; with [window], its screen, mouse and keys are the
 * window's, [keys] a file where the keys given and read are reported
 * (-keys), and [net] the peer's directory (-net) *)
val run :
  < Cap.stdin; Cap.stdout; Cap.stderr; Cap.open_in; Cap.open_out;
    Cap.readdir; Cap.signal; Cap.fork; Cap.pipe; Cap.kill; Cap.clock;
    Cap.exit; Cap.draw; Cap.mouse; Cap.keyboard; .. > ->
  Fpath.t list -> int -> bool -> string option -> Fpath.t option ->
  string -> int

val main :
  < Cap.stdin; Cap.stdout; Cap.stderr; Cap.open_in; Cap.open_out;
    Cap.readdir; Cap.signal; Cap.fork; Cap.pipe; Cap.kill; Cap.clock;
    Cap.exit; Cap.draw; Cap.mouse; Cap.keyboard; .. > ->
  string array -> Exit.t
