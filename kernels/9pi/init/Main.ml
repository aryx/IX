(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Main.mli *)

open Types
open Errors

(* the first program and its arguments: 9pi's *)
let boot = [ "/boot/boot" ]

(*****************************************************************************)
(* The devices *)
(*****************************************************************************)

(* the clock: a tick every 10ms (HZ 100) *)
let tick_us = 10000
(* the timer's microseconds at the last tick counted (none yet: -1) *)
let counted = ref (-1)

let devices caps =
  let t = Machine.timer_pending () in
  if t then begin
    Machine.timer_arm tick_us;
    (* The ticks since the last look, by the timer's own count: one, or
     * more when the kernel was long without looking here (a system call
     * that draws a picture of a megabyte: with one tick a look, the
     * clock went three times too slowly under a game, bugs/ix.md).
     * old: incr Proc.ticks *)
    let now = Machine.timer_now () in
    let n = if !counted < 0 then 1 else max 1 (((now - !counted) land 0x3fffffff) / tick_us) in
    counted := if !counted < 0 then now else (!counted + (n * tick_us)) land 0x3fffffff;
    Proc.ticks := !Proc.ticks + n;
    Proc.wakeup_ticks ();
    (* each core's idle time, for /dev/sysstat *)
    Devcons.account ();
    (* swcursor_clock's, to the mouse *)
    Swcursor.clock (Devmouse.xy ());
    (* the network's frames in (Etherusb polled), TCP's retransmissions *)
    Devether.input ();
    (* the USB keyboard and mouse, when they are the kernel's own (Kusb) *)
    Kusb.clock caps;
    (* a web page's, when the machine's host is one (Kweb) *)
    Kweb.clock ();
    Tcp.tick ();
    (* the sound played since the last tick, silence again *)
    Devaudio.clock caps;
    (* the alarms due (alarmkproc's) *)
    Array.iter (fun o -> match o with
      | Some p when p.alarm <> 0 && !Proc.ticks >= p.alarm && p.state <> Zombie ->
          p.alarm <- 0; ignore (Proc.postnote p "alarm" Nuser)
      | _ -> ()) Proc.procs
  end;
  let rec uart () = let c = Machine.uart_getc () in if c >= 0 then begin Devcons.intr c; uart () end in
  uart ();
  t

(*****************************************************************************)
(* The traps *)
(*****************************************************************************)

(* an exception the kernel did not catch, a panic: what and where it
 * was raised, the addresses of the raise's frames up to here (the
 * runtime's guess: kernel.img.aout beside the image names them on the
 * host, mini-where; plan_debugger.md's stage 6) *)
let guard where f =
  try f ()
  with e ->
    (* (what, printed before where is asked: ocaml-light's native
     * runtime answers a null pointer for no backtrace, where None is
     * expected, and the Pi 2's kernel then faulted in Printexc with
     * nothing said of the exception: "kernel fault: in the kernel, data
     * abort, far 00000000" and four cores spinning, 2026-11-18) *)
    let what = "an exception in " ^ where ^ ": " ^ Printexc.to_string e in
    Machine.print (what ^ "\n");
    let at = Printexc.get_backtrace () in
    ignore (Machine.panic (what ^ (if at = "" then "" else "\nraised at:" ^ at)))

(* a system call (its notes delivered on its way back: Syscall) *)
(* from the user and back: what ran since the last count was the
 * user's, what runs here the kernel's (Proc.charge) *)
let timed where f =
  guard where (fun () ->
    let p = Proc.myproc () in
    Proc.charge_entry p;
    f ();
    Proc.charge p)

let trap caps () = timed "a system call" (fun () -> Syscall.syscall caps (Proc.myproc ()))

let irq caps () =
  timed "an interrupt" (fun () ->
    let p = Proc.myproc () in
    Machine.doing p.pid p.text "interrupt";
    Proc.account p Proc.a_interrupt;
    (* (the devices and the clock are the first core's; another core's
     * interrupt is its own timer's, for the slice) *)
    let tick =
      if Machine.core () = 0 then devices caps else Machine.core_tick () in
    if tick && Proc.preempt_due () then Proc.preempt ();
    Syscall.notify caps p 0x12)

(* a user's trap (runtime.c's user_fault: the class, the syndrome, the
 * pc, the address, each its 30 low bits): a page fault resolved
 * (Fault), or the note 9pi's trap posts, which kills it (trap.c,
 * faultarm).
 * old: the three as hex strings, C's "0x%016lx", read back by
 * let hex s = int_of_string ("0x" ^ its last 8 digits) land 0x3fffffff *)
let fault caps ec ((esr : int), (pc : int), (addr : int)) =
  timed "a fault" (fun () ->
    let p = Proc.myproc () in
    Machine.doing p.pid p.text "fault";
    Proc.account p Proc.a_fault;
    (* a breakpoint (5db's BKPT, E1200070: a prefetch abort, or an
     * undefined instruction to an emulator): the note sys: breakpoint,
     * which stops a traced process (Syscall.procctl) and kills another.
     * By bytes: the word does not fit the Pi1's 31-bit ints. Read only
     * where the page is there (a debugger wrote it): a page faulted in
     * here would make the fault below a fault of rights.
     * opti: not for a data abort (0x24), which a breakpoint is not: the
     * build's faults are mostly those, each was two walks of the
     * tables more *)
    let pc_ = pc in
    let pg = pc_ land lnot (Mmu.pgsize - 1) in
    let bkpt = ec <> 0x24 && Mmu.mapped p.pgdir pg
      && (match Mmu.lookup p.pgdir pg with
          | Some page ->
              Kphys.read caps Kphys.user_area (page.pa + (pc_ - pg)) 4
              = "\x70\x00\x20\xe1"
          | None -> false) in
    if bkpt then
      Syscall.trap caps p "sys: breakpoint" 0x17
    else
    (* an abort in a segment: its page given, the instruction restarted
     * (a note interrupting the page's read: restarted too, the note
     * delivered first) *)
    let typ = if ec = 0 then 0x1b else 0x17 in
    (* no page left to give it (Fault's Error, enovmem): the process is
     * ended by a note that says so, its pages given back, and the
     * system goes on. old: the exception went to guard, a panic: one
     * program asking too much stopped the machine (mini-page on a PDF
     * file under mini-rio, 2026-10-10: docs/plans/bugs/ix.md) *)
    let refused = ref "" in
    let resolved =
      (ec = 0x24 || ec = 0x20)
      && (try Fault.fault caps p addr with
          | Error e when e = Proc.eintr -> true
          | Error e -> refused := e; false) in
    if resolved then Syscall.notify caps p typ
    else if !refused <> "" then Syscall.trap caps p (Printf.sprintf "sys: trap: fault: %s va=0x%x" !refused addr) typ
    else
      Syscall.trap caps p (if ec = 0 then Printf.sprintf "undefined instruction: pc 0x%x\n" pc
                      else Printf.sprintf "sys: trap: fault %s va=0x%x"
                             (if ec = 0x24 && esr land 0x40 <> 0 then "write" else "read") addr) typ)

(* a new process's first run: the boot process's initcode, then user
 * mode *)
let process_start caps (_ : int) =
  guard "a process's start" (fun () ->
    let p = Proc.myproc () in
    p.since <- Machine.timer_now ();
    (* (a process of the kernel's own: its work, which does not end) *)
    (match List.assoc_opt p.slot !Proc.kernel_work with
     | Some work -> work (); while true do Proc.tsleep 100000 done
     | None -> ());
    if p.pid = 1 then begin
      (* initcode's startboot *)
      let cons m =
        let c = Kchan.namec p "#c/cons" in
        ignore (Kchan.fdalloc p (Kchan.kernel_open c (Kchan.mode_of_int m))) in
      cons 0; cons 1; cons 1;
      let bind n o f = Kchan.bind p.pgrp (Kchan.clone (Kchan.namec p n)) (Kchan.namec_nomount p o) f in
      bind "#c" "/dev" Kchan.mafter;
      bind "#ec" "/env" Kchan.mafter;
      bind "#e" "/env" (Kchan.mcreate lor Kchan.mafter);
      bind "#s" "/srv" (Kchan.mrepl lor Kchan.mcreate);
      let r = try Exec.exec caps p (List.hd boot) boot with Error e -> Machine.panic ("exec " ^ List.hd boot ^ ": " ^ e) in
      Exec.set_tos_pid p;
      Ureg.set Ureg.r0 r
    end;
    Machine.user_resume ())

(*****************************************************************************)
(* The boot *)
(*****************************************************************************)

(* the boot process's environment, as 9pi's userinit sets it (ksetenv):
 * terminal ("ARM" and its conf file's path, as 9pi's buffer cuts it:
 * the C kernel's value under QEMU), cputype, service, etherargs (QEMU's
 * MAC) *)
let boot_env =
  let v i name value = { ename = name; evalue = value; epath = i; evers = 0 } in
  [ v 1 "terminal" "ARM /home/pad/github/principia-softwarica/kernel/COMPIL"; v 2 "cputype" "arm";
    v 3 "service" "terminal"; v 4 "etherargs" "-a 525400123457" ]

(* The processor's caches (the Pi1's; lib_machine/pi1/machine.c says what
 * they ask of the kernel's memory). Without them a real board is some
 * thirty times slower than the emulators say; with them, nothing
 * changes under an emulator. On the author's Pi1 since 2026-10-08;
 * false is the kernel without them. *)
let caches = true
(* (both caches emptied at each change of process, 9pi's way: Machine.mli) *)
let careful = false

(* the boot, with all the caps (Kcap.main()): each device is given
 * those it reaches, the handlers the user's pages *)
let boot (caps : Kcap.all) =
  if caches then Machine.caches_on ();
  Machine.caches_careful careful;
  Callback.register "trap" (trap caps);
  Callback.register "irq" (irq caps);
  Callback.register "fault_ints" (fault caps);
  Callback.register "process_start" (process_start caps);
  Machine.gc_clock_start ();
  Dev.seconds := (fun () -> !Proc.ticks / 100);
  Devproc.read_image := Fault.read_image;
  Devproc.mem_read := Usermem.debug_read caps;
  Devproc.mem_write := Usermem.debug_write caps;
  Devusb.kernel := (fun () -> Kusb.start caps);
  (* the screen first, the console on it (9pi's screeninit, before its
   * first print) *)
  Swconsole.init caps;
  Devmouse.screen := Swconsole.rect ();
  if Swconsole.rect () <> None then Swcursor.init ();
  (* 9pi's banner: its machine's lines as the C kernel prints them under
   * QEMU (mini-9pi does not measure them); the Pi4's (no C 9pi there)
   * in their form, its board revision QEMU's raspi4b's. The
   * processor's speed is measured, as 9pi's: 0 under the emulators, a
   * board's own (700, or what its config.txt overclocks it to) *)
  (* (both revisions asked of the firmware: QEMU's and mini-qemu's say
   * 0x900021 and 346337, a board its own.
   * old: the two written here as the emulators' "board rev: 0x900021
   * firmware rev: 346337", on a board too) *)
  Devcons.print (Printf.sprintf "\nPlan 9 from Bell Labs\nboard rev: 0x%x firmware rev: %s\n" (Machine.board_rev ()) Devarch.firmware);
  (* the board's other cores (the Pi 2's three), started and idle: no
   * process runs on them yet (plan_multicore.md, stage 2). Said on
   * cpu0's line, not a line each as 9pi: the screens recorded for
   * the checks have the console's lines where one core put them *)
  (* (a core that did not come up: its number, and how far its start
   * went, Machine.cores_start's; nothing said when none left the
   * firmware, an emulator's one core) *)
  let started = Machine.cores_start () in
  let cores = started land 15 and stage = started lsr 4 in
  Devcons.print (Printf.sprintf "cpu0: %dMHz ARM %s%s\n" Devarch.mhz Devarch.cpu
                   (if stage > 0 then Printf.sprintf " (core %d stopped at %d)" cores stage
                    else if cores > 1 then Printf.sprintf " (%d cores)" cores else ""));
  (* on a board (a speed measured), the firmware's day for the boot's
   * script to say last (conf/boot.rc: the banner has left the screen
   * by then); not under an emulator, whose '#ec' stays empty as 9pi's
   * (the recorded consoles list it) *)
  if Devarch.mhz <> 0 then Devenv.conf_set "firmware" Devarch.firmware_date;
  Devcons.print "fp: 16 registers,  no simd\nfp: arm arch VFPv2; rev 5\n";
  (* the devices, in devtab's order (9pi's conf), each reset after its
   * line (chandevreset: a device's own messages after it) *)
  List.iteri (fun i (name, init) -> Devcons.print (Printf.sprintf "reset %d, %s\n" i name); init ())
    [ "root", (fun () -> Devroot.init caps);
      "cons", (fun () -> Devcons.init caps); "env", Devenv.init;
      "proc", Devproc.init; "sys", Devsys.init;
      "pipe", Devpipe.init; "dup", Devdup.init;
      "arch", Devarch.init; "mnt", Devmnt.init; "srv", Devsrv.init;
      "draw", Devdraw.init; "mouse", Devmouse.init; "kbin", Devkbin.init;
      "kbmap", Devstub.kbmap; "sd", (fun () -> Devsd.init caps);
      "ether", (fun () -> Devether.init caps);
      "ip", (fun () -> Icmp.init (); Udp.init (); Tcp.init (); Devip.init ());
      "uart", Devstub.uart; "usb", (fun () -> Devusb.init caps) ];
  (* ix's own, not 9pi's: no line of the boot's for it (the console is
   * compared with 9pi's) *)
  Kdos.init ();
  Kfs.init caps;
  Devaudio.init caps;
  (* confinit's summary, in 9pi's words with this kernel's numbers: the
   * memory up to the end of the pages given to processes (Arch.pages),
   * what is below them (the image and the kernel's own heap), them,
   * and no swap: there is none (docs/plans/plan_kernel_swap.md).
   * old: 9pi's own line, "448M memory: 91M kernel data, 357M user,
   * 1696M swap", said as it was for the consoles to compare equal:
   * a swap that is not there (the author, 2026-10-10: "let's fix the
   * wrong swap displayed"); the consoles are compared without the
   * numbers now (the Makefile's unwarned).
   * old: the memory was the ARM's alone, "448M memory: 96M kernel
   * data, 352M user, 0M swap"; now the board's, and what the firmware
   * keeps of it for the VideoCore, the framebuffer in it (the author,
   * 2026-10-10: "it's weird to see 448M when the Pi1 is advertised
   * with 512MB"), when the firmware says it (Machine.ram_all) *)
  (let lo, hi = Arch.pages in
   let mb = 1024 * 1024 in
   (* (the Pi 1's firmware did not say it, or not within 512 MB, where
    * the emulators do (the author, 2026-10-10: "it displays only 496MB
    * on the pi1"; why, not found): then the power of two above the
    * ARM's memory, when that was the firmware's word; a board's
    * memory is one) *)
   (* (in megabytes: a Pi 2's GB, 0x40000000, is one more than an
    * int of 31 bits holds, and the doubling never ended there) *)
   let all = Machine.ram_all () / mb and him = hi / mb in
   let rec above n = if n >= him then n else above (2 * n) in
   let all = if all <= him && Machine.ram_top () = hi then above 64 else all in
   let board = if all > him then Printf.sprintf "%dM memory: %dM video, " all (all - him) else Printf.sprintf "%dM memory: " him in
   Devcons.print (Printf.sprintf "%s%dM kernel data, %dM user, 0M swap\n" board (lo / mb) ((hi - lo) / mb)));
  (* (a board's monitor, whose size the screen then is (Swconsole); not
   * said for an emulator's 640 by 480, whose recorded consoles stay) *)
  (let d = !Swconsole.display in
   if d <> 0 && d <> (640 lsl 16) lor 480 then
     Devcons.print (Printf.sprintf "display: %d by %d, the screen %d by %d\n" (d lsr 16) (d land 0xffff) !Swconsole.wid !Swconsole.ht));
  (* (the lock given back during the wait: the scheduler's time before
   * it, the devices' after, /dev/lockstat) *)
  Proc.idle := (fun () ->
    Proc.sched_charge Proc.a_sched;
    Machine.wait_interrupt ();
    Proc.sched_start ();
    if Machine.core () = 0 then begin
      ignore (devices caps); Proc.sched_charge Proc.a_devices end);
  Machine.timer_arm tick_us;
  Machine.uart_rx_enable ();
  let slash = (Dev.find '/').Dev.attach "" in
  slash.cname <- "/";
  Machine.tf_init 0;
  Proc.procs.(0) <-
    Some { pid = 1; slot = 0; state = Runnable; parent = 0; nchild = 0; waitq = []; pgdir = 0; segs = [];
           fgrp = Kchan.fgrp_new (); pgrp = { mnt = []; noattach = false }; egrp = { vars = boot_env; last_path = List.length boot_env; version = 0 };
           slash = slash; dot = Kchan.clone slash; notify = 0; noteid = 1;
           errstr = ""; text = "*init*"; start = 0; psstate = ""; args = ""; setargs = false;
           notes = []; notepending = false; notified = false; ureg = 0; lastnote = ("", Nuser); alarm = 0; procctl = Pc_none; hang = false; traptype = 0;
           rgrp = { rend = [] }; rendtag = 0; rendval = 0;
      since = Machine.timer_now (); utime = 0; uus = 0; stime = 0; sus = 0; cutime = 0; cstime = 0 };
  Proc.nextpid := 2;
  (* (the generator started now: its first words, thrown away, are long gone at the first read) *)
  Rng.start caps;
  Proc.kproc "kgenrandom";
  Proc.kproc "alarm";
  Machine.proc_context 0;
  (match Proc.procs.(0) with Some p -> Proc.ready p | None -> ());
  (* the other cores to their scheduler: on a board; under an emulator
   * (no speed measured) only when the kernel was built to (SMP=1),
   * the recorded sessions being one core's *)
  if stage = 0 && cores > 1 && (Devarch.mhz <> 0 || Machine.cores_test ()) then begin
    Callback.register "scheduler" Proc.scheduler;
    Devcons.cores := min 4 cores;
    Machine.cores_run cores
  end;
  Proc.scheduler ()

let () = Kcap.main boot
