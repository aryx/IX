(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See KProcs.mli *)

(*****************************************************************************)
(* Processes *)
(*****************************************************************************)

type state = [%mli]

type proc = [%mli]

(* the processes, in the order the scheduler goes through them; how
 * many have ended *)
let procs = ref []
let next_pid = ref 1
let deaths = ref 0

type ending = [%mli]
let ended : ending list ref = ref []

(* /dev/ps: a line a process, in the scheduler's order; running is on a
 * core now (the reader itself, on core 0 for its call), the number
 * after the state, - for a process on none *)
let () =
  KFiles.ps_hook := (fun () ->
    String.concat "" (List.map (fun p ->
      let state = match p.state with
        | Ready when p.core <> None -> "running"
        | Ready -> "ready"
        | Waiting _ -> "waiting"
        | Stopped -> "stopped" in
      Printf.sprintf "%d %d %s %s %d %s\n" p.pid
        (match p.parent with Some pp -> pp | None -> 0) state
        (match p.core with Some k -> string_of_int k | None -> "-")
        (p.memory / 1024) p.cmd) !procs))

(* a register of its frame (r1..r15, the pc as 16), as kentry.s saved it *)
let reg (caps : < Kcap.trapframes; .. >) p k =
  KRaw.peek caps KRaw.trapframes_area (KMachine.frame p.slot + (4 * k))
let set_reg (caps : < Kcap.trapframes; .. >) p k v =
  KRaw.poke caps KRaw.trapframes_area (KMachine.frame p.slot + (4 * k)) v
(* q's frame p's (fork's); p's cleared (exec's) *)
let copy_frame (caps : < Kcap.trapframes; .. >) q p =
  KRaw.copy caps KRaw.trapframes_area (KMachine.frame q.slot)
    KRaw.trapframes_area (KMachine.frame p.slot) 68
let clear_frame (caps : < Kcap.trapframes; .. >) p =
  KRaw.zero caps KRaw.trapframes_area (KMachine.frame p.slot) 68

(* a user's address, n bytes long, as the kernel reaches it; Bad if it
 * leaves the partition *)
exception Bad
let user (caps : < Kcap.user; .. >) p va n =
  let a = KMemory.mem_address caps p.mem va n in
  if KMemory.found a then a else raise Bad

(* the same, n bytes the kernel writes for the user (a read's, a call's
 * result): Bad in its text too, read only with segments *)
let user_out caps p va n =
  if KMemory.mem_writable caps p.mem va n then user caps p va n else raise Bad

(* A user's buffer, n bytes at va, piece by piece: f a off k for each
 * piece, at the kernel's address a, off bytes into the buffer, k bytes
 * long; Bad if it leaves the process's memory. A partition gives one
 * piece; pages would give one a page, not together in the machine
 * (KMemory.mli) *)
let user_iter (caps : < Kcap.user; .. >) p va n f =
  match KMemory.mem_pieces caps p.mem va n with
  | Some l -> ignore (List.fold_left (fun off (a, k) -> f a off k; off + k) 0 l)
  | None -> raise Bad

(* a string of the kernel's written in the user's memory at va *)
let user_write caps p va s =
  if not (KMemory.mem_writable caps p.mem va (String.length s)) then raise Bad;
  user_iter caps p va (String.length s) (fun a off k ->
    KMemory.string_to_user caps s off a k)

(* a string of the user's, a path: 1024 bytes at most *)
let ustr caps p va =
  let b = Buffer.create 64 in
  let rec go i =
    if i >= 1024 then raise Bad
    else
      let c = KMemory.upeekb caps (user caps p (va + i) 1) in
      if c = 0 then Buffer.contents b
      else (Buffer.add_char b (Char.chr c); go (i + 1)) in
  go 0

(* a slot: none free now is No_room, as for a partition (with_room,
 * below, waits for one) *)
let free_slot () =
  let rec go s =
    if s >= KMachine.nslots then raise KMemory.No_room
    else if List.exists (fun p -> p.slot = s) !procs then go (s + 1)
    else s in
  go 0

(* a descriptor's file; the lowest free descriptor (64 a process: a
 * window system has four a window, five for a desktop's, and eight more
 * while it makes one; at 32, a third window was refused), given f *)
let fd p k =
  match List.assoc_opt k p.fds with Some f -> f | None -> raise Bad
let fdalloc p f =
  let rec go k =
    if k >= 64 then raise Bad
    else if List.exists (fun (j, _) -> j = k) p.fds then go (k + 1)
    else k in
  let k = go 0 in
  p.fds <- p.fds @ [ k, f ];
  k

(* a file's one more or one less descriptor (a pipe's ends count; a
 * connection's last one frees its images) *)
let share f =
  match f with
  | KFiles.Reader pi -> pi.readers <- pi.readers + 1
  | Writer pi -> pi.writers <- pi.writers + 1
  | Draw d -> d.refs <- d.refs + 1
  | Post b -> b.posters <- b.posters + 1
  | Link l -> l.holders <- l.holders + 1
  | Call c -> c.callers <- c.callers + 1
  | Trace t -> t.watchers <- t.watchers + 1
  | _ -> ()

let links = ref []
let next_link = ref 1

(* the machine's connections: KNetwork.ml's, at its address *)
let net = KNetwork.net_stack KNetwork.net_machine 1000

(* the process a trace is of, while it has not ended *)
let traced_proc (t : KFiles.trace) =
  match List.filter (fun q -> q.pid = t.tpid) !procs with
  | [ q ] -> Some q
  | _ -> None

(* the trace ended (its tracer's last descriptor closed, or the tracer
 * ended): the words under the breakpoints put back, the process run
 * again if it was stopped; one stopped before a call goes back to its
 * sys, to make the call (its registers are as they were) *)
let detach caps t =
  match traced_proc t with
  | Some q ->
      List.iter (fun (a, w) -> KMemory.mem_store caps q.mem a w) t.stops;
      if t.call <> None then set_reg caps q 16 (reg caps q 16 - 4);
      t.stops <- [];
      q.traced <- None;
      (match q.state with Stopped -> q.state <- Ready | _ -> ())
  | None -> ()

let drop caps (f : KFiles.file) =
  match f with
  | Trace t ->
      t.watchers <- t.watchers - 1; if t.watchers = 0 then detach caps t
  | Link l ->
      l.holders <- l.holders - 1;
      if l.holders = 0 then
        links := List.filter (fun (m : KFiles.link) -> m.lid <> l.lid) !links
  | Call c ->
      c.callers <- c.callers - 1; if c.callers = 0 then KNetwork.il_done c.il
  | Reader pi -> pi.readers <- pi.readers - 1
  | Writer pi -> pi.writers <- pi.writers - 1
  | Draw d ->
      d.refs <- d.refs - 1; if d.refs = 0 then KGraphics.disconnect d.conn
  | Post b -> b.posters <- b.posters - 1
  | _ -> ()
