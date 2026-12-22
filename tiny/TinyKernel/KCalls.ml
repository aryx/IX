(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See KCalls.mli *)
open KProcs

(*****************************************************************************)
(* The system calls *)
(*****************************************************************************)

(* a call that may wait: tried now, and until it finishes by the
 * scheduler, the process Waiting meanwhile *)
let block p attempt =
  if not (attempt ()) then (p.state <- Waiting attempt; p.since <- None)

let result caps p v = set_reg caps p 1 v

(* A buffer in one piece is given to the device as it is: the user's
 * memory, at the kernel's address (every buffer, with partitions; asked
 * by mem_address, which allocates nothing: mem_pieces's list at each
 * read and write slowed the kernel enough to reorder the check's last
 * lines, an echo in the background before rc's prompt). One
 * in several pieces goes through the kernel's own, the bounce (640 KB
 * at 0xb60000, TinyKernel.mli's layout), which a device sees as one:
 * a write's bytes copied in before, a read's copied back after, at
 * each try (a call that waits is tried again, and the bounce is
 * another's meanwhile). At most the bounce's size, so a read or a
 * write may do less than asked, as Unix lets them. Linux and xv6 copy
 * every call's buffer that way (copy_from_user, copyin) *)
let bounce = KRaw.bounce_at
let bounce_size = 0xa0000

let sys_rw (caps : < Kcap.user; .. >) p rw reading =
  let f = fd p (reg caps p 1) and va = reg caps p 2 and n = reg caps p 3 in
  if reading && not (KMemory.mem_writable caps p.mem va n) then raise Bad;
  let finish = function Some k -> result caps p k; true | None -> false in
  let a = KMemory.mem_address caps p.mem va n in
  if KMemory.found a then
    block p (fun () ->
      finish (rw f KRaw.user_area (KMemory.device_address caps a) n))
  else begin
    let n = min n bounce_size in
    (* (the user's buffer checked before the call, not only when bytes
     * come back: an empty file's read gave 0 for any address) *)
    if KMemory.mem_pieces caps p.mem va n = None then raise Bad;
    block p (fun () ->
      if not reading then
        user_iter caps p va n (fun a off k ->
          KMemory.copy_from_user caps KRaw.bounce_area (bounce + off) a k);
      let r = rw f KRaw.bounce_area bounce n in
      (match r with
       | Some k when reading && k > 0 ->
           user_iter caps p va k (fun a off k ->
             KMemory.copy_to_user caps a KRaw.bounce_area (bounce + off) k)
       | _ -> ());
      finish r)
  end

(* its descriptors closed, its children orphans (the records of those
 * that ended dropped), the processes it traces let go, its end said to
 * its tracer; its slot and its memory free, its status a record for
 * its parent's wait (Procs.ended). The first process's end is the
 * machine's *)
let rec exit_proc caps p status =
  incr deaths;
  List.iter (fun (_, f) -> drop caps f) p.fds;
  p.fds <- [];
  List.iter (fun q ->
    match q.traced with
    | Some t when t.tracer = p.pid -> detach caps t
    | _ -> ()) !procs;
  (match p.traced with
   | Some t -> t.said <- t.said @ [ Printf.sprintf "exited %d\n" status ]
   | None -> ());
  List.iter (fun q -> if q.parent = Some p.pid then q.parent <- None) !procs;
  ended := List.filter (fun e -> e.end_parent <> p.pid) !ended;
  if p.pid = 1 then KMachine.halt caps status;
  (match p.parent with
   | Some pp ->
     ended :=
       !ended @ [ { end_parent = pp; end_pid = p.pid; end_status = status } ]
   | None -> ());
  release caps p

and release caps q =
  KMemory.mem_release caps q.mem;
  q.gone <- true;
  procs := List.filter (fun r -> r.pid <> q.pid) !procs

(* fork: a new slot and a partition of the parent's size, the partition
 * and the frame copied (the child's r1 0), the descriptors shared; the
 * child has none of its parent's breakpoints, their words put back in
 * its copy. It is traced by its parent's tracer when the parent's
 * children are (f), stopping at its calls if the parent does: the
 * tracer's trace(pid) gives the descriptor, its stops kept till then *)
(* A call that needs a slot or a partition: done now or, when there is none,
 * waited for while another process can run (and end, freeing one):
 * what a build of several recipes at once runs into (tiny-build -j 6:
 * six compilers of 32 MB). When none can, -1. It is tried again when a
 * process has ended, as a wait, not at each round: with a build's forks
 * waiting, a walk of the slots made a round longer than a tick, and no
 * process ran an instruction *)
let with_room caps p f =
  try f () with KMemory.No_room ->
    block p (fun () ->
      try f (); true with
      | KMemory.No_room ->
          if List.exists (fun q ->
               q.pid <> p.pid && (match q.state with Ready -> true | _ -> false))
               !procs
          then false
          else (result caps p (-1); true)
      | Bad -> result caps p (-1); true);
    match p.state with Waiting _ -> p.since <- Some !deaths | _ -> ()

(* a child of p's, in slot s: its descriptors and directory p's; traced
 * when p's children are; its pid the next *)
let child p s = {
  slot = s; mem = KMemory.mem_empty (); pid = !next_pid; state = Ready;
  parent = Some p.pid; fds = p.fds; cwd = p.cwd; since = None; traced = None;
  core = None; doomed = false; cmd = p.cmd; memory = p.memory; gone = false;
}

(* the child made a process: its trace if p's children are traced, its
 * descriptors shared, its place at the end of the round, its pid p's
 * answer *)
let adopt caps p q =
  incr next_pid;
  (match p.traced with
   | Some t when t.follow ->
       q.traced <- Some { t with tpid = q.pid; stops = []; said = [];
                                 watchers = 0; call = None; ret = None;
                                 step = false; over = None }
   | _ -> ());
  List.iter (fun (_, f) -> share f) q.fds;
  procs := !procs @ [ q ];
  result caps p q.pid

let sys_fork (caps : < Kcap.user; .. >) p = with_room caps p (fun () ->
  let q = child p (free_slot ()) in
  KMemory.mem_copy caps q.mem p.mem;
  copy_frame caps q p;
  (match p.traced with
   | Some t -> List.iter (fun (a, w) -> KMemory.mem_store caps q.mem a w) t.stops
   | None -> ());
  set_reg caps q 1 0;
  adopt caps p q)

(* A program's file is either a raw image, run in 1 MB (tiny-lk -raw),
 * or a texe (tiny's executable): a header of four words (a magic
 * number, the image's size, the memory the program asks for, the
 * text's size), the image, then its labels, for debug, not loaded. This
 * returns where the image starts in the file, its size, the memory, and
 * the text's size (0: none). *)
let texe_magic = 0x7a0ce6
let header bytes =
  let word i =
    String.get_uint16_le bytes i
    + (String.get_uint16_le bytes (i + 2) lsl 16) in
  if String.length bytes >= 16 && word 0 = texe_magic then
    Some (16, word 4, word 8, word 12)
  else None

(* a file's first n bytes, or fewer; "" for a directory or no file *)
let file_head (caps : < Kcap.user; .. >) (node : KFiles.node option) n =
  match node with
  | Some (Data d) -> Bytes.sub_string d.dbytes 0 (min n d.dsize)
  | Some (Rom (at, size)) -> KFiles.rom_string caps at (min n size)
  | Some (Disk (fs, r, i)) when not (KFS.fs_is_dir caps fs r i) ->
      let _, size, _ = KFS.fs_kind caps fs r i in
      KFS.fs_read_string caps fs r i 0 (min n size)
  | _ -> ""

(* a file of the disk as a program's, to share its text (KMemory's
 * key; its stamp is its date and size) *)
let disk_key fs r i =
  Printf.sprintf "disk %d %d %d" (KFS.fs_disk fs) r i

(* Loads a file's program into p, in a partition of the size it asks for
 * (rounded up to whole megabytes), from address 0. Its arguments are put
 * as tiny-cpu leaves them (the strings at the top, then argc, argv and
 * argv's pointers: start.s's); every register is 0 but sp. Bad if it is
 * no program, or one that leaves no room for a stack, or if there is no
 * room for its partition; in that case p is left as it was. *)
let load_prog (caps : < Kcap.user; .. >) p (node : KFiles.node option) argv =
  (* (an image's file never changes; a file of memory is not shared) *)
  let key, date =
    match node with
    | Some (Rom (at, _)) -> Printf.sprintf "rom %d" at, ""
    | Some (Disk (fs, r, i)) ->
        disk_key fs r i, string_of_int (KFS.fs_date caps fs r i)
    | _ -> "", "" in
  let n =
    match node with
    | Some (Data d) -> d.dsize
    | Some (Rom (_, n)) -> n
    | Some (Disk (fs, r, i)) when not (KFS.fs_is_dir caps fs r i) ->
        let _, size, _ = KFS.fs_kind caps fs r i in
        size
    | _ -> raise Bad in
  let first = file_head caps node 16 in
  let skip, size, memory, tsize = match header first with
    | Some (h, size, memory, tsize)
      when size <= n - h && tsize <= size && tsize land 4095 = 0 ->
        h, size, (memory + KMemory.part - 1) / KMemory.part * KMemory.part, tsize
    | _ -> 0, n, KMemory.part, 0 in
  if size > memory - 0x10000 || memory > KMemory.mem_high - KMemory.mem_low
  then raise Bad;
  (* the text written only when it is not shared already *)
  let stamp = if date = "" then "" else Printf.sprintf "%s %d" date n in
  let from =
    match KMemory.mem_load caps p.mem key stamp tsize size memory with
    | Text_new -> 0
    | Text_shared -> tsize in
  (* Only the image is written, its statics in it (tiny-lk writes a
   * .space as zeros); the rest of the
   * partition, the stack and the heap, is left as the last process to
   * have it left it, as no program reads a word it has not written
   * (the ML runtime's stack of values and heap, libc's heap a static
   * array). It is the same at each run, but it shows the bytes of
   * another process to this one: to revisit for security, as Plan 9
   * and Linux give a page zeroed at its first touch (they have pages;
   * tiny-machine a window). Zeroing the whole partition, 32 MB for ml,
   * cost 35 million instructions an exec *)
  (match node with
   | Some (Data d) ->
       KMemory.mem_write caps p.mem from
         (Bytes.sub_string d.dbytes (skip + from) (size - from))
   | Some (Rom (at, _)) ->
       KMemory.mem_blit caps p.mem from KRaw.image_area (at + skip + from)
         (size - from)
   (* a disk's file read where it goes, a piece of the process's memory
    * at a time: reading it whole into a string first cost 60 million
    * instructions for utils, 300 KB, at each exec *)
   | Some (Disk (fs, r, i)) ->
       let pieces =
         match KMemory.mem_pieces caps p.mem from (size - from) with
         | Some l -> l
         | None -> [] in
       ignore (List.fold_left (fun off (a, k) ->
           ignore (KFS.fs_read_at caps fs r i (skip + from + off)
                     KRaw.user_area (KMemory.device_address caps a) k);
           off + k) 0 pieces)
   | _ -> ());
  let top = ref memory and ptrs = ref [] in
  List.iter (fun s ->
    top := (!top - String.length s - 1) land lnot 3;
    KMemory.mem_write caps p.mem !top s;
    (* (its end, a 0: old, the zeros of the partition, zeroed whole) *)
    KMemory.mem_store_byte caps p.mem (!top + String.length s) 0;
    ptrs := !ptrs @ [ !top ]) argv;
  let sp = (!top - ((List.length argv + 3) * 4)) land lnot 7 in
  KMemory.mem_store caps p.mem sp (List.length argv);
  KMemory.mem_store caps p.mem (sp + 4) (sp + 8);
  ignore
    (List.fold_left (fun at a -> KMemory.mem_store caps p.mem at a; at + 4) (sp + 8)
       !ptrs);
  clear_frame caps p;
  set_reg caps p 14 sp;
  p.cmd <- String.concat " " argv;
  p.memory <- memory

(* exec's and spawn's (path, argv): the program's file, its arguments
 * (64 at most: a linker's line names its objects; old: 16). A script
 * whose first line is "#!interpreter arg..." is its interpreter's
 * program, with the arguments interpreter, arg..., the script's path,
 * then the caller's but its argv[0]: "#!/bin/rc" runs it by rc, as
 * Plan 9's exec and Unix's since 4.2BSD do. One level: the interpreter
 * is not a script itself. *)
let program (caps : < Kcap.user; .. >) p =
  let walk path = KFiles.walk caps !KFiles.top (KFiles.names p.cwd path) in
  let path = ustr caps p (reg caps p 1) in
  let node = walk path in
  let rec args i acc =
    if i >= 64 then raise Bad
    else
      let a = KMemory.upeek caps (user caps p (reg caps p 2 + (4 * i)) 4) in
      if a = 0 then List.rev acc else args (i + 1) (ustr caps p a :: acc) in
  let argv = args 0 [] in
  let head = file_head caps node 128 in
  if String.length head > 2 && String.sub head 0 2 = "#!" then begin
    let line =
      match String.split_on_char '\n' head with l :: _ -> l | [] -> head in
    let words =
      List.filter (fun w -> w <> "")
        (String.split_on_char ' ' (String.sub line 2 (String.length line - 2)))
    in
    match words with
    | interp :: _ ->
        walk interp, words @ (path :: (match argv with _ :: l -> l | [] -> []))
    | [] -> raise Bad
  end
  else node, argv

(* exec(path, argv): the program and its arguments are all read before
 * the partition is changed, so a failed exec returns. A traced process
 * stops at its new program's first instruction, its breakpoints gone
 * with the old one *)
let sys_exec (caps : < Kcap.user; .. >) p =
  let node, argv = program caps p in
  with_room caps p (fun () ->
    load_prog caps p node argv;
    match p.traced with
    | Some t -> t.stops <- []; KIO.stop caps p "exec"
    | None -> ())

(* spawn(path, argv, hidden): a fork and an exec in one, a child that
 * starts in the program; its pid, or -1. Nothing of the parent is
 * copied: a fork copies the parent's whole partition (16 MB for
 * tiny-build, at each recipe) for the exec to throw it away a moment
 * later. What a child does between the two (a dup, a close) the parent
 * does around the spawn: the child has the parent's descriptors at the
 * spawn, but those whose bit is set in hidden (descriptor k, bit k),
 * the ones a program's library opened for itself and that its exec
 * would close (TinyLibSystem's private_fds: Unix's close-on-exec,
 * posix_spawn's file actions). *)
let sys_spawn (caps : < Kcap.user; .. >) p =
  let node, argv = program caps p in
  let hidden = reg caps p 3 in
  with_room caps p (fun () ->
    let q = child p (free_slot ()) in
    q.fds <- List.filter (fun (k, _) -> k > 30 || (hidden lsr k) land 1 = 0) q.fds;
    load_prog caps q node argv;
    adopt caps p q)

(* wait(&status): a child's end, its record taken (the child itself
 * was freed when it ended); -1 without children, ended or not *)
let sys_wait (caps : < Kcap.user; .. >) p =
  let a = reg caps p 1 in
  if a <> 0 then ignore (user_out caps p a 4);
  block p (fun () ->
    match List.filter (fun e -> e.end_parent = p.pid) !ended with
    | e :: _ ->
        if a <> 0 then
          KMemory.upoke caps (user_out caps p a 4) e.end_status;
        ended := List.filter (fun e' -> e'.end_pid <> e.end_pid) !ended;
        result caps p e.end_pid;
        true
    | [] ->
        if List.exists (fun q -> q.parent = Some p.pid) !procs then false
        else (result caps p (-1); true));
  (* (a shell waits most of its life: its call is retried when a process
   * ended, not at each turn) *)
  (match p.state with Waiting _ -> p.since <- Some !deaths | _ -> ())

let o_create = 0x200
let o_trunc = 0x400

let sys_open caps p =
  let ns = KFiles.names p.cwd (ustr caps p (reg caps p 1))
  and mode = reg caps p 2 in
  let writes = mode land 3 <> 0 in
  let node =
    match KFiles.walk caps !KFiles.top ns, KFiles.dir_of caps ns with
    | Some n, _ -> n
    | None, Some (Dir d, last)
      when mode land o_create <> 0 && String.length last <= 64 ->
        let n = KFiles.Data { (KFiles.data "") with dtime = KDevices.date caps } in
        d := !d @ [ last, n ];
        n
    | None, Some (Disk (fs, 0, i), last)
      when mode land o_create <> 0 && String.length last <= 64 ->
        Disk (fs, 0, KFS.fs_create caps fs i last Fs_file)
    | _ -> raise Bad in
  (* (a file of the image opened to be written is in memory from now on;
   * or a file of the disk, when its directory is there too: /bin's) *)
  let node : KFiles.node =
    match node, KFiles.dir_of caps ns with
    | Rom (at, n), Some (Disk (fs, 0, i), last) when writes ->
        let j = KFS.fs_create caps fs i last Fs_file in
        if mode land o_trunc = 0 then
          KFS.fs_write_at caps fs j 0 KRaw.image_area at n;
        Disk (fs, 0, j)
    | Rom (at, n), Some (Dir d, last) when writes ->
        let kept =
          if mode land o_trunc <> 0 then "" else KFiles.rom_string caps at n in
        let made =
          KFiles.Data { (KFiles.data kept) with dtime = KDevices.date caps } in
        d := List.map (fun (name, old) ->
          if name = last then name, made else name, old) !d;
        made
    | _ -> node in
  (* (a file of the disk written: no exec shares the text it had) *)
  (match node with
   | Disk (fs, r, i) when writes -> KMemory.mem_forget (disk_key fs r i)
   | _ -> ());
  (* (a snapshot is read only) *)
  (match node with
   | Dir _ when writes -> raise Bad
   | Disk (fs, r, i) when writes && (r <> 0 || KFS.fs_is_dir caps fs r i) ->
       raise Bad
   | Data d when mode land o_trunc <> 0 ->
       d.dbytes <- Bytes.make 0 ' '; d.dsize <- 0; d.dtime <- KDevices.date caps
   | Disk (fs, _, i) when writes && mode land o_trunc <> 0 ->
       KFS.fs_truncate caps fs i
   | _ -> ());
  result caps p (fdalloc p (match node with
    | Tty -> Console
    | Screen ->
        Draw
          { conn = KGraphics.connect KDevices.screen (KDevices.font ());
            refs = 1 }
    | Pointer -> Peek KDevices.mouse
    | Speaker ->
        Voice { ahead = (KDevices.played caps + KDevices.lead) land 0x3fffffff }
    | _ -> Open { node = node; off = 0; writes = writes; listing = None }))

let sys_close (caps : < Kcap.user; .. >) p =
  let k = reg caps p 1 in
  drop caps (fd p k);
  p.fds <- List.filter (fun (j, _) -> j <> k) p.fds;
  result caps p 0

(* pipe(fds) and box(fds): the two ends, a descriptor each, put in fds *)
let ends (caps : < Kcap.user; .. >) p (r : KFiles.file) (w : KFiles.file) =
  let a = user_out caps p (reg caps p 1) 4
  and b = user_out caps p (reg caps p 1 + 4) 4 in
  let r = fdalloc p r in
  let w = fdalloc p w in
  KMemory.upoke caps a r;
  KMemory.upoke caps b w;
  result caps p 0

let sys_pipe (caps : < Kcap.user; .. >) p =
  let pi : KFiles.pipe = { buf = ""; readers = 1; writers = 1 } in
  ends caps p (Reader pi) (Writer pi)

(* a box, its reading end and its writing end *)
let sys_box (caps : < Kcap.user; .. >) p =
  let b : KFiles.box = { last = ""; fresh = false; posters = 1 } in
  ends caps p (Peek b) (Post b)

(* dial(address, port): a descriptor on a connection to the program
 * that listens on that port of the machine at that address
 * ("10.0.0.1"), when it has agreed; -1 when nothing does or nothing
 * answers. Port 0 is the echo, and an address "udp!10.0.0.1" UDP:
 * both a link, made at once *)
let sys_dial caps p =
  let text = ustr caps p (reg caps p 1) in
  let udp = String.length text > 4 && String.sub text 0 4 = "udp!" in
  let to_ =
    KNetwork.net_address
      (if udp then String.sub text 4 (String.length text - 4) else text)
  and port = reg caps p 2 in
  if to_ = "" || port < 0 || port > 0xffff || (udp && port = 0)
     || KMachine.dev_get caps KMachine.net_dev 12 = 0 then
    raise Bad;
  if port = 0 || udp then begin
    let l : KFiles.link =
      { peer = to_; port = port; lid = !next_link; asked = 0; heard = [];
        holders = 1 } in
    incr next_link;
    links := l :: !links;
    result caps p (fdalloc p (Link l))
  end
  else begin
    let c, sync = KNetwork.net_dial net to_ port !KDevices.ticks in
    KIO.net_send caps sync;
    block p (fun () ->
      match c.il_at with
      | Il_established ->
          (try result caps p (fdalloc p (Call { il = c; callers = 1 }))
           with Bad -> KNetwork.il_done c; result caps p (-1));
          true
      | Il_closed -> result caps p (-1); true
      | _ -> false)
  end

(* listen(port): a descriptor on the next connection another machine
 * makes to that port of this one, which is listened on from the first
 * call (and stays so: a server is this call in a loop) *)
let sys_listen caps p =
  let port = reg caps p 1 in
  if port <= 0 || port > 0xffff || KMachine.dev_get caps KMachine.net_dev 12 = 0
  then raise Bad;
  if not (List.mem port net.ns_ports) then
    net.ns_ports <- port :: net.ns_ports;
  block p (fun () ->
    let asking (c : KNetwork.il) = c.il_lport = port in
    match List.filter asking net.ns_fresh with
    | c :: _ ->
        net.ns_fresh <-
          List.filter (fun (d : KNetwork.il) ->
            d.il_lport <> port || d.il_rport <> c.il_rport
            || d.il_peer <> c.il_peer) net.ns_fresh;
        (try result caps p (fdalloc p (Call { il = c; callers = 1 }))
         with Bad -> KNetwork.il_done c; result caps p (-1));
        true
    | [] -> false)

let sys_dup caps p =
  let f = fd p (reg caps p 1) in share f; result caps p (fdalloc p f)

(* A new name (mkdir's, link's) is looked for where it goes, the union's
 * first directory, not in the whole union: so the disk's /bin, removed,
 * is made again though the image's shows through, and a utility's link
 * too (build install's rm -f /bin/ls; ln /bin/utils /bin/ls) *)
let fresh caps dir last =
  String.length last <= 64 && KFiles.walk caps dir [ last ] = None

let sys_mkdir (caps : < Kcap.user; .. >) p =
  let ns = KFiles.names p.cwd (ustr caps p (reg caps p 1)) in
  match KFiles.dir_of caps ns with
  | Some ((Dir d as dir), last) when fresh caps dir last ->
      d := !d @ [ last, KFiles.Dir (ref []) ]; result caps p 0
  | Some ((Disk (fs, 0, i) as dir), last) when fresh caps dir last ->
      ignore (KFS.fs_create caps fs i last Fs_dir); result caps p 0
  | _ -> raise Bad

(* a name removed; a directory only if empty *)
let sys_unlink (caps : < Kcap.user; .. >) p =
  let ns = KFiles.names p.cwd (ustr caps p (reg caps p 1)) in
  match KFiles.dir_of caps ns with
  | Some (Dir d, last) ->
      (match List.assoc_opt last !d with
       | Some (Dir e) when !e <> [] -> raise Bad
       | Some (Disk _) -> raise Bad
       | Some _ ->
           d := List.filter (fun (n, _) -> n <> last) !d; result caps p 0
       | None -> raise Bad)
  | Some (Disk (fs, 0, i), last) ->
      (match KFS.fs_lookup caps fs 0 i last with
       | None -> raise Bad
       | Some j
         when KFS.fs_is_dir caps fs 0 j && KFS.fs_entries caps fs 0 j <> [] ->
           raise Bad
       | _ -> KFS.fs_unlink caps fs i last; result caps p 0)
  | _ -> raise Bad

(* link(old, new): a second name for a file, in the directory new is in:
 * the same node, so a write by either name is seen by the other (a file
 * of the image, Rom, is copied when it is first written, under the name
 * it is written by: then the names part). Not for a directory, as on
 * Unix: a directory with two parents would make the tree a graph *)
let sys_link (caps : < Kcap.user; .. >) p =
  let old =
    KFiles.walk caps !KFiles.top
      (KFiles.names p.cwd (ustr caps p (reg caps p 1)))
  and ns = KFiles.names p.cwd (ustr caps p (reg caps p 2)) in
  match old, KFiles.dir_of caps ns with
  | Some n, _ when KFiles.is_dir caps n -> raise Bad
  | Some (Disk (fs, 0, j)), Some ((Disk (dfs, 0, i) as dir), last)
    when KFS.fs_disk fs = KFS.fs_disk dfs && fresh caps dir last ->
      KFS.fs_link caps fs i last j; result caps p 0
  | Some (Disk _), _ -> raise Bad
  | Some node, Some ((Dir d as dir), last) when fresh caps dir last ->
      d := !d @ [ last, node ]; result caps p 0
  | _ -> raise Bad

(* getcwd(buf, n): the current directory's path, ended by a 0, in the n
 * bytes at buf; its length, -1 when it does not fit *)
let sys_getcwd (caps : < Kcap.user; .. >) p =
  let path =
    if p.cwd = [] then "/"
    else List.fold_left (fun acc n -> acc ^ "/" ^ n) "" p.cwd in
  let n = String.length path in
  if n + 1 > reg caps p 2 then raise Bad;
  user_write caps p (reg caps p 1) (path ^ "\000");
  result caps p n

(* rawcons(on): the console raw for this process, while it lives (on
 * 1), or not (on 0). An editor's C-x C-c: ^C a key like the others.
 * Plan 9's rawon, written to /dev/consctl (which also stops the echo
 * and the line editing: tiny-kernel's console has neither) *)
let sys_rawcons caps p =
  KIO.raw := (if reg caps p 1 <> 0 then p.pid else 0); result caps p 0

(* interrupted(): ^C at the console now tells this process, which it
 * kills no more (one process: tiny-shell at its prompt), and whether one
 * was typed since the last call. Plan 9's notify, as a question asked
 * rather than a handler called.
 *
 * Why one call for ^C, not signals nor notes. ^C is the killer case of
 * both: a person stopping what runs, and the shell that started it
 * living on. A real signal or note runs a handler wherever the program
 * is: the kernel saves its registers, pushes a frame, jumps to the
 * handler, and a call of its own (Plan 9's noted, Unix's sigreturn)
 * resumes it; the trap path, tiny-machine's user state and both
 * runtimes would change. And tiny-ml could not run the handler there
 * anyway: in the middle of an allocation or a collection it would break
 * the heap. OCaml's own runtime only notes a signal and runs its
 * handler at the next allocation or poll: a question asked, as here.
 * The other cases need no more: kill ends a process, a fault ends its
 * own, ready()'s until is the alarm, a write on a closed pipe is an
 * error, and wait says a child's end. When a second case comes (an
 * alarm, a window's hangup), Plan 9's notes without handlers are the
 * next step, 10 to 15 lines: a process's queue of strings, notes() to
 * take them, a write to a file of the process to post one. *)
let sys_interrupted caps p =
  KIO.catcher := p.pid;
  let r = !KIO.noted in
  KIO.noted := false; result caps p (if r then 1 else 0)

(* microcpu(regs, mem, n): micro-cpu run by the machine on the n bytes
 * at mem, one piece of the process's memory (with pages it may not be:
 * -1, and micro-machine interprets them itself), from the five words at
 * regs, which get where it stopped and the count run (runtime/c/user.h).
 * The machine's device does it all, as a disk's command, and its time
 * moves by the instructions run, so the timer's interrupt comes after
 * the call as after as many of the process's own *)
let sys_microcpu caps p =
  let d = KMachine.micro_dev in
  if KMachine.dev_get caps d 28 = 0 then raise Bad;
  let regs = reg caps p 1 and n = reg caps p 3 in
  let at i = user_out caps p (regs + (4 * i)) 4 in
  let mem = user_out caps p (reg caps p 2) n in
  let set i v = KMachine.dev_set caps d (4 * i) v in
  List.iter (fun i -> set i (KMemory.upeek caps (at i))) [ 0; 1; 2; 3 ];
  set 4 (KMemory.device_address caps mem);
  set 5 n;
  set 6 (KMemory.upeek caps (at 4));
  set 7 1;
  let get i = KMachine.dev_get caps d (4 * i) in
  List.iter (fun i -> KMemory.upoke caps (at i) (get i)) [ 0; 1; 2 ];
  KMemory.upoke caps (at 4) (get 6);
  result caps p 0

(* kill(pid): its process ended as a fault ends one, its status -1; on
 * another core, at its next trap, which the cores' interrupt makes
 * now (its partition is not another's before) *)
let kill caps q =
  match q.core with
  | Some k when k > 0 ->
      q.doomed <- true; KMachine.dev_set caps KMachine.ipi_dev 0 k
  | _ -> exit_proc caps q (-1)
let sys_kill caps p =
  match List.filter (fun q -> q.pid = reg caps p 1) !procs with
  | [ q ] -> kill caps q; result caps p 0
  | _ -> raise Bad

(* trace(pid): a descriptor on a process, for its tracer (debug): what is
 * written to it a command, what is read the answers and the process's
 * stops (command, stop). trace(0): the caller traced by its parent from
 * now on, so that it stops at its next exec, the way a debugger starts
 * a program; the parent's trace(pid) gives the descriptor, before or
 * after. Not for the first process, the caller itself, or a process
 * another one traces *)
let sys_trace caps p =
  let make q tracer =
    let t : KFiles.trace =
      { tpid = q.pid; tracer = tracer; stops = []; said = []; watchers = 0;
        calls = false; call = None; ret = None; step = false; over = None;
        follow = false } in
    q.traced <- Some t;
    t in
  if reg caps p 1 = 0 then begin
    (match p.traced with
     | Some t -> if Some t.tracer <> p.parent then raise Bad
     | None ->
       match p.parent with
       | Some pp -> ignore (make p pp)
       | None -> raise Bad);
    result caps p 0
  end
  else
    match List.filter (fun q ->
      q.pid = reg caps p 1 && q.pid <> p.pid && q.pid <> 1) !procs with
    | [ q ] ->
        let t =
          match q.traced with
          | Some t when t.tracer = p.pid -> t
          | None -> make q p.pid
          | _ -> raise Bad in
        let given () =
          let k = fdalloc p (Trace t) in
          t.watchers <- t.watchers + 1;
          result caps p k in
        (* on another core: called back (a traced process stays on core
         * 0), the descriptor given when it is back, its frame then its
         * registers. The match is in parentheses, or the last case below
         * would be its own, and a process gone (a child of trace -f's
         * that already exited) would raise Match_failure in the kernel
         * instead of Bad: tiny-ml does not check that a match is
         * exhaustive, and OCaml does not compile this file. *)
        (match q.core with
         | Some k when k > 0 ->
           KMachine.dev_set caps KMachine.ipi_dev 0 k;
           block p (fun () ->
             match q.core with
             | Some k when k > 0 -> false
             | _ -> given (); true)
         | _ -> given ())
    | _ -> raise Bad

(* seek(fd, n, whence): a file's offset at n from its start (0), from
 * where it is (1) or from its end (2), as Plan 9's; the new offset *)
let sys_seek caps p =
  match fd p (reg caps p 1) with
  | Open o ->
      let size =
        match o.node with
        | Rom (_, n) -> n
        | Data d -> d.dsize
        | Disk (fs, r, i) -> let _, n, _ = KFS.fs_kind caps fs r i in n
        | n -> String.length (KFiles.contents caps n) in
      let off =
        reg caps p 2
        + (match reg caps p 3 with
           | 0 -> 0
           | 1 -> o.off
           | 2 -> size
           | _ -> raise Bad) in
      if off < 0 then raise Bad;
      o.off <- off;
      result caps p off
  | _ -> raise Bad

(* stat(path, buf): the path's entry, as its directory has it (80 bytes,
 * user.h's dirent), at buf: 0, or -1 when it is not there *)
let sys_stat (caps : < Kcap.user; .. >) p =
  let ns = KFiles.names p.cwd (ustr caps p (reg caps p 1)) in
  match KFiles.walk caps !KFiles.top ns with
  | Some node ->
      let name = match List.rev ns with n :: _ -> n | [] -> "/" in
      let e = KFiles.entry caps name node in
      user_write caps p (reg caps p 2) e;
      result caps p 0
  | None -> raise Bad

let sys_chdir (caps : < Kcap.user; .. >) p =
  let ns = KFiles.names p.cwd (ustr caps p (reg caps p 1)) in
  match KFiles.walk caps !KFiles.top ns with
  | Some n when KFiles.is_dir caps n -> p.cwd <- ns; result caps p 0
  | _ -> raise Bad

(* ready(fds, n, until): the first of n descriptors (32 at most) that a
 * read would not wait on; -1 when the clock reaches until (0: no
 * limit; with no descriptor, a sleep). What a program with a mouse, a
 * keyboard and a picture to move waits on: one closure, as any wait *)
let sys_ready (caps : < Kcap.user; .. >) p =
  let n = reg caps p 2 and until = reg caps p 3 in
  if n < 0 || n > 32 then raise Bad;
  let rec list i =
    if i >= n then []
    else
      (let k = KMemory.upeek caps (user caps p (reg caps p 1 + (4 * i)) 4) in
       k, fd p k)
      :: list (i + 1) in
  let l = list 0 in
  block p (fun () ->
    match List.filter (fun (_, f) -> KIO.readable f) l with
    | (k, _) :: _ -> result caps p k; true
    | [] ->
        if until > 0 && !KDevices.ticks >= until then (result caps p (-1); true)
        else
          (if until > 0 && (!KDevices.alarm = 0 || until < !KDevices.alarm)
           then KDevices.alarm := until;
           false))

(* by their numbers, the machine's sys n: exit, write and read first,
 * tiny-cpu's own (libc's). A call that changed the disk is committed
 * when it ends, but a write: a file's writes are committed by the next
 * call that is not one, its close at the latest (KFS.mli) *)
let syscall caps p n =
  (try
    match n with
    | 0 -> exit_proc caps p (reg caps p 1)
    | 1 -> sys_rw caps p (KIO.write caps) false
    | 2 -> sys_rw caps p (KIO.read caps) true
    | 3 -> sys_fork caps p
    | 4 -> sys_exec caps p
    | 5 -> sys_wait caps p
    | 6 -> result caps p p.pid
    | 7 -> sys_open caps p
    | 8 -> sys_close caps p
    | 9 -> sys_pipe caps p
    | 10 -> sys_dup caps p
    | 11 -> sys_mkdir caps p
    | 12 -> sys_unlink caps p
    | 13 -> sys_chdir caps p
    | 14 -> sys_kill caps p
    | 15 -> sys_ready caps p
    | 16 -> result caps p !KDevices.ticks
    | 17 -> sys_box caps p
    | 18 -> sys_dial caps p
    | 19 -> sys_listen caps p
    | 20 -> sys_getcwd caps p
    | 21 -> sys_link caps p
    | 22 -> sys_rawcons caps p
    | 23 -> sys_trace caps p
    | 24 -> sys_seek caps p
    | 25 -> result caps p (KDevices.date caps)
    | 26 -> sys_stat caps p
    (* the seed: the machine's, or the clock when it has none, so that a
     * game is another each time *)
    | 27 ->
        let seed = KMachine.dev_get caps KMachine.seed_dev 0 in
        result caps p (if seed = 0 then !KDevices.ticks else seed)
    | 28 -> sys_spawn caps p
    | 29 -> sys_interrupted caps p
    | 30 -> sys_microcpu caps p
    | _ -> result caps p (-1)
  with Bad | KMemory.No_room | KFS.Disk_full -> result caps p (-1));
  if n <> 1 then KFS.fs_sync caps

(* A traced process that stops at its calls (trace) stops before each,
 * its tracer told the call's number and its first three registers,
 * and after it, told its result: at once, or when it ends if it waits
 * (runnable). An exit has no after (its end is said), and an exec's is
 * its stop at its new program's first instruction. *)
let returned caps p n =
  KIO.pause p (Printf.sprintf "ret %d %d" n (reg caps p 1))
let called caps p n =
  syscall caps p n;
  match p.traced, p.state with
  | _ when p.gone -> ()
  | Some t, Ready when t.calls -> returned caps p n
  | Some t, Ready when t.step -> KIO.stop caps p "step"
  | Some t, Waiting _ when t.calls -> t.ret <- Some n
  | _ -> ()
let call caps p n =
  match p.traced with
  | Some t when t.call <> None -> t.call <- None; called caps p n
  | Some t when t.calls ->
      t.call <- Some n;
      KIO.pause p
        (Printf.sprintf "call %d %d %d %d" n (reg caps p 1) (reg caps p 2)
           (reg caps p 3))
  | _ -> syscall caps p n

(* a traced process whose wait ended, stopped if its tracer asked for
 * the call's end or a step *)
let waited caps p =
  match p.traced with
  | Some ({ ret = Some n; _ } as t) -> t.ret <- None; returned caps p n; true
  | Some t when t.step -> KIO.stop caps p "step"; true
  | _ -> false
