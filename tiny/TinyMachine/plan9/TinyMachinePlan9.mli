(* tiny-machine on Plan 9: mini-9pi's, built by mini-mk O=5 OS=plan9,
 * where it is tiny-machine (plan_tiny_under_mini.md, step 2). It runs
 * the same machine as TinyMachineMain.ml, TinyMachineCPU and
 * TinyMachineDevices, with a console and disks, and with -window its
 * screen in a window of mini-rio's (TinyMachinePlan9Window, step 4):
 * no speaker and no network yet.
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

(* [run caps disks cores window image]: the machine until it halts, its
 * code; with [window], its screen, mouse and keys are the window's *)
val run :
  < Cap.stdin; Cap.stdout; Cap.stderr; Cap.open_in; Cap.open_out;
    Cap.readdir; Cap.signal; Cap.fork; Cap.pipe; Cap.kill; Cap.clock;
    Cap.exit; Cap.draw; Cap.mouse; Cap.keyboard; .. > ->
  Fpath.t list -> int -> bool -> string -> int

val main :
  < Cap.stdin; Cap.stdout; Cap.stderr; Cap.open_in; Cap.open_out;
    Cap.readdir; Cap.signal; Cap.fork; Cap.pipe; Cap.kill; Cap.clock;
    Cap.exit; Cap.draw; Cap.mouse; Cap.keyboard; .. > ->
  string array -> Exit.t
