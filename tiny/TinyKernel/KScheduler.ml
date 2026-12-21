(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See KScheduler.mli *)
open KProcs

(*****************************************************************************)
(* The scheduler: round robin, preemptive *)
(*****************************************************************************)

(* the interrupts' sources: the timer re-armed (its time is up) and
 * counted, the console's bytes taken, ^C (3) killing the foreground,
 * every process but the shell (the first: no background here), the
 * mouse's word read, the network's packets taken, each given to
 * KNetwork.ml (what it says to send back sent, an echo's answer
 * kept for the link that asked, a datagram for the link of its ports;
 * a connection's messages are in it, where its descriptor's read
 * finds them); whether the timer's *)
let net_news = ref false

(* whether a program has messages it has not read; the tick at which
 * the network's interrupt is taken again all the same *)
let net_behind () =
  List.exists (fun (c : KNetwork.il) ->
    match c.il_r.il_heard with [] -> false | _ -> true) net.ns_conns
let net_open = ref 0

(* the tick of the connections' next look at the time *)
let net_next = ref 0

let net_take caps =
  let n = KMachine.dev_get caps KMachine.net_dev 4 in
  if n > 0 then begin
    KIO.net_command caps n 2;
    let bytes = KRaw.row_string caps KRaw.net_area KMachine.net_buf n in
    (match KNetwork.net_input net !KDevices.ticks bytes with
     | back, answer ->
         List.iter (KIO.net_send caps) back;
         (match answer with
          | Some (from, id, _, data) ->
              List.iter (fun (l : KFiles.link) ->
                if l.port = 0 && l.lid = id && l.peer = from then
                  l.heard <- l.heard @ [ data ]) !links
          | None -> ()));
    List.iter (fun (d : KNetwork.udp) ->
      List.iter (fun (l : KFiles.link) ->
        if l.port = d.u_sport && l.peer = d.u_from
           && 16384 + (l.lid land 0x3fff) = d.u_dport then
          l.heard <- l.heard @ [ d.u_data ]) !links) net.ns_datagrams;
    net.ns_datagrams <- []
    (* (one packet a call: the interrupt stays while another waits, and
     * the timer's is seen between two, so a burst does not stop the
     * clock, nor the acknowledgements, which go at its ticks. old: a
     * loop here, 230 ms without a tick for seven packets of 1 KB) *);
    (* When a program has messages to read, the packets that wait are
     * left for a while (the timer's interrupt says when: one more is
     * taken every 20 ms): the network's interrupt is not taken until
     * then, and the programs run. A burst of 20 rows was taken before
     * its reader read one, 280 ms in which nothing was acknowledged,
     * and the other end asked where it was. *)
    if net_behind () then KMachine.k_ie caps 11
  end

(* the ticks since the last one counted, the timer set for the next *)
let count_ticks caps =
  let passed = (KMachine.k_clock () - !KDevices.counted) land 0x3fffffff in
  KDevices.ticks := !KDevices.ticks + (passed / KMachine.tick);
  KDevices.counted :=
    (!KDevices.counted + (passed / KMachine.tick * KMachine.tick)) land 0x3fffffff;
  KMachine.k_timer caps (KMachine.tick - (passed mod KMachine.tick))

(* what each core runs, but core 0 (the processes' core says it too);
 * [back], given a process's trap on another core, is the scheduler's
 * (below), its caps the scheduler's whole set: a ref holds one type *)
let on = Array.make KMachine.cores None
let back_hook =
  ref (fun (_ : Kcap.all) (_ : int) (_ : proc) (_ : KMachine.cause)
           (_ : int) -> ())

let interrupts caps sources =
  (* the cores' traps, each from the core that raised the interrupt *)
  if sources land 32 <> 0 then begin
    let from = KMachine.dev_get caps KMachine.ipi_dev 0 in
    for k = 1 to KMachine.cores - 1 do
      match on.(k) with
      | Some p when from land (1 lsl k) <> 0 ->
          on.(k) <- None;
          p.core <- None;
          let box = KMachine.mailbox k in
          let word o = KRaw.peek caps KRaw.mailbox_area (box + o) in
          !back_hook caps k p (KMachine.cause_of (word 16)) (word 20)
      | _ -> ()
    done
  end;
  if sources land 16 <> 0 then net_take caps;
  if sources land 8 <> 0 then begin
    (* the machine's word: x in 12 bits, y in the next 12, the buttons above *)
    let m = KMachine.dev_get caps KMachine.mouse_dev 0 in
    KDevices.mouse.last <-
      KFiles.word (m land 0xfff) ^ KFiles.word ((m lsr 12) land 0xfff)
      ^ KFiles.word (m lsr 24);
    KDevices.mouse.fresh <- true
  end;
  if sources land 2 <> 0 then begin
    let rec take () =
      let c = KMachine.dev_get caps KMachine.cons_in 0 in
      if c = -2 then KIO.typed_end := true
      else if c = 3 && not (KIO.raw_on ()) then
        (KIO.typed := "";
         List.iter (fun q ->
           if q.pid = !KIO.catcher then KIO.noted := true
           else if q.pid <> 1 then KCalls.kill caps q) !procs;
         KMachine.puts caps "\n";
         take ())
      else if c <> -1 then
        (KIO.typed := !KIO.typed ^ String.make 1 (Char.chr c); take ()) in
    take ()
  end;
  (* the ticks since the last one counted, by the machine's time: the
   * timer's interrupt waits while the kernel works, and a long call
   * is several ticks (a tick counted at each interrupt made a game's
   * second two under a window) *)
  if sources land 1 <> 0 then begin
    count_ticks caps;
    if !KDevices.ticks >= !net_open || not (net_behind ()) then
      (net_open := !KDevices.ticks + 8; KMachine.k_ie caps 27);
    (* the connections' time: what they send when nothing came, and one
     * that gave up is news for who waits on it *)
    (* (every fourth tick, 10 ms: a pass over the connections is 3,400
     * instructions with one of them, which at each tick was 4 ms of a
     * picture's row; IL's waits are 40 ticks and more) *)
    (match net.ns_conns with
     | [] -> ()
     | conns ->
         if !KDevices.ticks >= !net_next then begin
           net_next := !KDevices.ticks + 4;
           List.iter (KIO.net_send caps)
             (KNetwork.net_tick net !KDevices.ticks);
           if List.length net.ns_conns < List.length conns then
             net_news := true
         end);
    true
  end
  else false

(* the first process that can run and that [ok] takes: ready, or
 * waiting and its call now finished. A traced one whose call ended may
 * stop instead (waited), which its tracer reads: the processes looked at
 * again from the first, since the tracer may be before it, already
 * passed over *)
let rec runnable caps ok l =
  match l with
  | [] -> None
  | p :: rest ->
      (match p.state with
       | Ready -> if ok p then Some p else runnable caps ok rest
       | Waiting attempt ->
           if (match p.since with Some n -> n = !deaths | None -> false)
           then runnable caps ok rest
           else if attempt () then
             (p.state <- Ready;
              if KCalls.waited caps p then runnable caps ok !procs
              else if ok p then Some p
              else runnable caps ok rest)
           else (if p.since <> None then p.since <- Some !deaths;
                 runnable caps ok rest)
       | Stopped -> runnable caps ok rest)

(* what core 0 may run: a process on no core; what another may: one
 * not traced too (a tracer reads its frame, steps it: core 0's) *)
let core0 = Some 0
let anywhere p = p.core = None
let elsewhere p = p.core = None && not (KIO.traced p)

(* The other cores (kentry.s's slave). A process given to core k: its
 * frame, its window and a slice in k's mailbox, then k's interrupt.
 *
 * opti: the slice is 8 ticks, 20 ms of the machine's time, where core
 * 0's own is one tick. The end of another core's slice is a trap that
 * core 0 handles (back, then dispatch and give again, nearly always the
 * same process: with build -j 4 on four cores few processes wait), on
 * the one core that also serves every other core's system calls; with
 * one tick, these round trips were most of core 0's kernel work, and
 * make self-cores went from 7 min 47 s to 5 min 50 s with 8
 * (plan_tiny_self_speed.md). 20 ms is within what systems choose:
 * 4.3BSD's round robin was every 100 ms, Linux's O(1) scheduler gave
 * 100 ms, Windows gives a desktop's thread 2 clock ticks (20 to 30 ms).
 *
 * old: KMachine.tick, a slice of one tick. *)
let give caps k p =
  p.core <- Some k;
  on.(k) <- Some p;
  let m = KMachine.mailbox k in
  KMemory.mem_post caps p.mem (m + 4);
  KRaw.poke caps KRaw.mailbox_area (m + 12) (8 * KMachine.tick);
  KRaw.poke caps KRaw.mailbox_area m (KMachine.frame p.slot);
  KMachine.dev_set caps KMachine.ipi_dev 0 k

(* each free core given a process that can run *)
let dispatch caps =
  for k = 1 to KMachine.cores - 1 do
    if on.(k) = None then
      match runnable caps elsewhere !procs with
      | Some p -> give caps k p
      | None -> ()
  done

(* Last in the round, the others' order kept.
 *
 * opti: this runs at nearly every tick of the timer (a slice is a tick),
 * 2.4 million times in make self's first build, and the list made again
 * each time (a filter, its reversal, an append) was, with next's walk to
 * see that p is still there, about a quarter of the kernel's
 * instructions (plan_tiny_self_speed.md). In a build one process works
 * and the others wait, so p is nearly always last already: nothing to
 * do then, and otherwise one pass that leaves p out and puts it at the
 * end.
 *
 * old:
 *   let last p = procs := List.filter (fun q -> q.pid <> p.pid) !procs @ [ p ]
 *)
let last p =
  let rec at_end l =
    match l with [ q ] -> q.pid = p.pid | _ :: rest -> at_end rest | [] -> false in
  let rec moved l =
    match l with
    | [] -> [ p ]
    | q :: rest -> if q.pid = p.pid then moved rest else q :: moved rest in
  if not (at_end !procs) then procs := moved !procs

(* the loop: a process run until it traps, the trap handled; the same
 * process again unless its time is up or it cannot go on (then it goes
 * last); none to run, an interrupt waited for *)
let rec schedule caps =
  dispatch caps;
  match runnable caps anywhere !procs with
  | Some p -> run caps p
  | None -> idle caps

(* Every process waits. What they wait for changes only by a key, the
 * mouse, or a time one of them asked for (the alarm, which the calls
 * still waiting set again when retried): the clock's other ticks are
 * counted and nothing is retried: retrying every closure at each tick
 * took a quarter of the instructions of a machine where nothing
 * happened. *)
and idle caps =
  ignore (KMachine.k_run caps 0);
  let sources = KMachine.k_tval caps in
  ignore (interrupts caps sources);
  let alarm = !KDevices.alarm in
  if sources land 58 <> 0 || !net_news
     || (alarm > 0 && !KDevices.ticks >= alarm)
  then begin
    KDevices.alarm := 0; net_news := false;
    (* the ticks slept through counted, the timer at the next tick *)
    count_ticks caps;
    schedule caps
  end
  else (asleep caps alarm; idle caps)

(* Asleep until the alarm, a second at most, or anything else: the timer
 * set that far rather than at the next tick, when no connection needs
 * the ticks and no other core runs a process. The ticks are counted by
 * the clock when it rings, or by the wake.
 * opti: an idle machine took a trap at each tick, 400 a second of its
 * time, 583 instructions each, only to count it; under m-IX, each one
 * also left tiny-machine's JIT several times, and an idle t-IX in a
 * window took 60% of QEMU's processor. Linux's NO_HZ for its idle
 * cores, 2007.
 * old: idle caps again, the timer at the next tick *)
and asleep caps alarm =
  if net.ns_conns = []
     && List.for_all (fun c -> c = None) (Array.to_list on) then begin
    let ahead = if alarm > 0 then min 400 (alarm - !KDevices.ticks) else 400 in
    let passed = (KMachine.k_clock () - !KDevices.counted) land 0x3fffffff in
    (* (within the clock's 30 bits: its differences are taken there) *)
    if ahead > 1 then
      KMachine.k_timer caps (min 0x1fffffff ((ahead * KMachine.tick) - passed))
  end

(* (core 0's Some made once: run gives it at each trap) *)
and run caps p =
  match p.traced with
  | Some { call = Some n; _ } -> KCalls.call caps p n; next caps p false
  | Some t when t.step || t.over <> None -> step caps p t
  | _ ->
      p.core <- core0;
      KMemory.mem_window p.mem;
      let cause =
        KMachine.cause_of (KMachine.k_run caps (KMachine.frame p.slot)) in
      next caps p (trapped caps p cause (KMachine.k_tval caps))

(* A traced process run for one instruction: a step, or a breakpoint's
 * word run (its 0 written again after, the process going on). The
 * timer's interrupt ends it (or the instruction's trap), and the timer
 * is set again for the next tick; an interrupt that came before the
 * instruction ran is taken, and the process run again. A step that
 * makes a call that waits stops when the call ends (waited). *)
and step caps (p : proc) (t : KFiles.trace) =
  KMemory.mem_window p.mem;
  let cause =
    KMachine.cause_of (KMachine.k_step caps (KMachine.frame p.slot)) in
  let ran = cause <> Trap_intr || KMachine.k_tval caps land 1 <> 0 in
  let timer = trapped caps p cause (KMachine.k_tval caps) in
  if cause <> Trap_intr then count_ticks caps;
  if ran && not p.gone then begin
    (match t.over with
     | Some a when List.exists (fun (b, _) -> b = a) t.stops ->
         KMemory.mem_store caps p.mem a 0
     | _ -> ());
    t.over <- None;
    match p.state with Ready when t.step -> KIO.stop caps p "step" | _ -> ()
  end;
  next caps p timer

(* a trap handled, its cause and its value; whether it was the timer's *)
and trapped caps p (cause : KMachine.cause) tval =
  match cause with
  | Trap_sys -> KCalls.call caps p tval; false
  | Trap_intr -> interrupts caps tval
  | Trap_illegal when KIO.traced p ->
      KIO.stop caps p
        (if tval = 0 then "break" else Printf.sprintf "illegal %d" tval);
      false
  (* (a page not touched yet, or one a fork shares: pages) *)
  | Trap_fault when KMemory.mem_fault caps p.mem tval -> false
  | Trap_fault when KIO.traced p ->
      KIO.stop caps p (Printf.sprintf "fault %d" tval); false
  | Trap_illegal | Trap_fault ->
    KMachine.puts caps (Printf.sprintf "ml: %d: trap %d at %d, %d: killed\n"
      p.pid (KMachine.cause_code cause) (reg caps p 16) tval);
    KCalls.exit_proc caps p (-1);
    false

(* the same process again unless its time is up or it cannot go on
 * (the other cores given what can run first: what p's call made ready) *)
and next caps p timer =
  let alive = not p.gone in
  if alive && (not timer) && (match p.state with Ready -> true | _ -> false)
  then (dispatch caps; run caps p)
  else begin
    p.core <- None;
    if alive then last p;
    schedule caps
  end

(* A trap of p's on core k, handled here as core 0's (its interrupt is
 * the core's timer: its slice is up); p on k again unless its time is
 * up or it cannot go on, as [next]. Killed while it ran, it ends now. *)
let back caps k p cause tval =
  if p.doomed then KCalls.exit_proc caps p (-1)
  else begin
    let timer = cause = KMachine.Trap_intr || trapped caps p cause tval in
    let alive = not p.gone in
    if alive && (not timer) && elsewhere p
       && (match p.state with Ready -> true | _ -> false)
    then give caps k p
    else if alive then last p
  end;
  dispatch caps
let () = back_hook := back
