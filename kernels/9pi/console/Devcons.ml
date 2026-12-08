(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Devcons.mli *)

open Types
open Errors

(* consdir's qids, in its order *)
let files = [ "cons", 0o660; "consctl", 0o220; "bintime", 0o664; "cputime", 0o444; "null", 0o666;
              "pgrpid", 0o444; "pid", 0o444; "ppid", 0o444; "random", 0o444; "swap", 0o664;
              "sysstat", 0o444;
              "time", 0o664; "user", 0o666; "zero", 0o444; "kmesg", 0o440; "kprint", 0o440;
              (* (not 9pi's: 9front's, the keys as they go down and up: below) *)
              "kbd", 0o440;
              (* (9pi's is its version's number; here the kernel's stamp) *)
              "osversion", 0o444;
              (* (not 9pi's: what the machine waited on, Proc's, and
               * what held the kernel's lock) *)
              "waits", 0o444; "lockstat", 0o444 ]

let qdir = 0
let numsize = 12
let vlnumsize = 22

let qid_of name =
  let rec go i l = match l with
    | [] -> raise Not_found
    | (n, _) :: r -> if n = name then i else go (i + 1) r in
  go 1 files

let lengths = [ "bintime", 24; "cputime", 6 * numsize; "pgrpid", numsize; "pid", numsize; "ppid", numsize;
                "time", numsize + (3 * vlnumsize) ]

let entries path =
  if path <> qdir then raise (Error enotdir)
  else List.map (fun (name, perm) ->
    { Dev.dname = name; Dev.dqid = { path = qid_of name; vers = 0; typ = Qt_file };
      Dev.dlength = (try List.assoc name lengths with Not_found -> 0); Dev.dperm = perm }) files

let name_of path = fst (List.nth files (path - 1))

(*****************************************************************************)
(* Output *)
(*****************************************************************************)

let kmesg = Buffer.create 1024

let print s =
  for i = 0 to String.length s - 1 do
    if s.[i] = '\n' then Machine.uart_putc 13;
    Machine.putc s.[i]
  done

(*****************************************************************************)
(* Input *)
(*****************************************************************************)

(* raw (consctl's rawon): no echo, no editing *)
let raw = ref false
(* how many times consctl is open *)
let ctls = ref 0

(* the line being typed; the lines typed, not read yet (an empty one:
 * ^D alone, the end of file) *)
let line = Buffer.create 128
let lines = ref []

let send () =
  lines := !lines @ [ Buffer.contents line ];
  Buffer.clear line;
  Proc.wakeup Console_input

(* the note group of the last process that read the console: its shell
 * and what the shell runs, the ones a key interrupts *)
let reader = ref 0

(* Delete: the reader's note group interrupted, the line forgotten. And
 * Control-C, as in a window (Window's key; the author, 2026-10-12, of
 * play on the console with no window system: "does not seem to respond
 * to Ctrl-C"). Not principia's devcons.c, which has no such key: there
 * the window system is who sends the note, and a console without one
 * has nothing to stop a program with. A server started from the
 * console leaves the group first (rfork's RFNOTEG: Dossrv, Usbd). *)
(* the table's processes, by init's cap (an interrupt comes from the
 * keyboard's and the UART's, which hold none) *)
let table : (unit -> proc list) ref = ref (fun () -> [])

let interrupt () =
  Buffer.clear line;
  List.iter (fun p ->
    if p.state <> Zombie && p.noteid = !reader then
      ignore (Proc.postnote p "interrupt" Nuser)) (!table ())

(* a byte of input: echoed as it is (echo()), then kbd's editing *)
let input c =
  let ch = Char.chr c in
  if !raw then begin Buffer.add_char line ch; send () end
  else if c = 0x7f || c = 3 then interrupt ()
  else begin
    print (String.make 1 ch);
    if c = 8 then begin
      let n = Buffer.length line in
      if n > 0 then begin
        let s = Buffer.contents line in
        Buffer.clear line;
        Buffer.add_string line (String.sub s 0 (n - 1))
      end
    end
    else if c = 0x15 then Buffer.clear line
    else if c = 4 then send ()
    else begin Buffer.add_char line ch; if ch = '\n' then send () end
  end

(* a character from the serial line (kbdcr2nl: CR as LF) *)
(* (not a NUL: on a board with nothing on the serial pins the line says
 * one by itself as it is turned on, a break read as a character. It
 * sat in the console's line before the first command typed, where it
 * shows as nothing and ends the name the kernel is given: "ls" was
 * run as /boot/ and answered "ls: '/boot/' file is a directory", once
 * a boot, on the author's Pi 1 and Pi 2 and under no emulator.
 * old: let intr c = input (if c = 13 then 10 else c)) *)
let intr c = if c <> 0 then input (if c = 13 then 10 else c)

(* a character from the keyboard (kbdputc: a rune, its UTF-8 bytes) *)
(* (nor a NUL from there: a key that has no character) *)
let kbdputc r = if r <> 0 then (let s = Dev.utf8 r in for i = 0 to String.length s - 1 do input (Char.code s.[i]) done)

(* The keys held, #c/kbd: Kbd.mli says what it is and why the console
 * is not enough. Kbd makes the messages; they wait here for a reader,
 * the last 64 of them, and are dropped when the file is opened (what
 * was typed before a program started is not its own). *)
let kbd_messages = ref []

let kbd_message m =
  let l = !kbd_messages @ [ m ] in
  kbd_messages := (if List.length l > 64 then List.tl l else l);
  Proc.wakeup Kbd_input

let rec read_kbd n =
  match !kbd_messages with
  | [] -> Proc.sleep Kbd_input; read_kbd n
  | m :: rest -> kbd_messages := rest; String.sub m 0 (min n (String.length m))

let rec read_cons n =
  reader := (Proc.myproc ()).noteid;
  match !lines with
  | [] -> Proc.sleep Console_input; read_cons n
  | l :: rest ->
      let k = min n (String.length l) in
      lines := (if k = String.length l then rest else String.sub l k (String.length l - k) :: rest);
      String.sub l 0 k

(*****************************************************************************)
(* The files *)
(*****************************************************************************)

(* readstr: [off, off+n) of a string *)
let readstr off n s = if off >= String.length s then "" else String.sub s off (min n (String.length s - off))

(* readnum: the number right-aligned in [size]-1 columns, a space *)
let pad size s = if String.length s >= size - 1 then s ^ " " else String.make (size - 1 - String.length s) ' ' ^ s ^ " "
let readnum off n v size = readstr off n (pad size (string_of_int v))

(* Seconds since 1970 are past a Pi1's int (31 bits: the top one is its
 * sign). In decimal: a negative one is its low 30 bits and 2^30, said
 * by its tens and its units. *)
let unsigned secs =
  if secs >= 0 then string_of_int secs
  else begin
    let low = secs land max_int in
    string_of_int ((low / 10) + 107374182 + (((low mod 10) + 4) / 10)) ^ string_of_int (((low mod 10) + 4) mod 10)
  end

(* a number as 8 bytes, the high one first *)
let be64 v = let r = Bytes.make 8 '\000' in for k = 4 to 7 do Bytes.set r k (Char.chr ((v lsr (8 * (7 - k))) land 0xff)) done; Bytes.unsafe_to_string r
(* seconds as nanoseconds, and [more] of them (less than a second's), as
 * 8 bytes: the seconds' 4 bytes multiplied by 1000 three times, a byte
 * at a time (no 64 bits in a Pi1's int) *)
let nanoseconds secs more =
  let d = Array.make 8 0 in
  for k = 0 to 3 do d.(k) <- (secs lsr (8 * k)) land 0xff done;
  let times m add = let c = ref add in for k = 0 to 7 do let v = (d.(k) * m) + !c in d.(k) <- v land 0xff; c := v lsr 8 done in
  times 1000 0; times 1000 0; times 1000 more;
  let r = Bytes.make 8 '\000' in for k = 0 to 7 do Bytes.set r k (Char.chr d.(7 - k)) done; Bytes.unsafe_to_string r

(* /dev/sysstat: a line for each core, ten numbers as 9pi's (its
 * number, the processes it switched to, then interrupts, system
 * calls, page faults, TLB faults and purges, the load, the percent of
 * its time idle, and in interrupts). This kernel counts the first two
 * and the idle one, the others say 0. The percent is of the last
 * fifth of a second (9pi: an average that decays over a second): the
 * microseconds each core waited (Machine.core_idle), read here every
 * twenty ticks. What mini-stats draws (the author, 2026-10-12: "so we
 * can see the 4 cores activity, whether they are idle or not") *)
let cores = ref 1
let idle_pct = Array.make 4 100
let idle_last = Array.make 4 0
let idle_ticks = ref 0

let account () =
  let elapsed = !Proc.ticks - !idle_ticks in
  if elapsed >= 20 then begin
    idle_ticks := !Proc.ticks;
    for c = 0 to !cores - 1 do
      let now = Machine.core_idle c in
      (* (a tick is 10,000 microseconds, a percent of it 100) *)
      (* (a wait that goes on is counted with the lock's wait at its end,
       * taken back after: a difference just below 0 is 0) *)
      let d = (now - idle_last.(c)) land 0x3fffffff in
      idle_pct.(c) <- (if d > 0x20000000 then 0 else min 100 (d / (elapsed * 100)));
      idle_last.(c) <- now
    done
  end

let sysstat () =
  let line c = String.concat "" (List.map (fun v -> pad numsize (string_of_int v))
                                    [ c; Proc.switches.(c); 0; 0; 0; 0; 0; 0; idle_pct.(c); 0 ]) ^ "\n" in
  String.concat "" (List.init !cores line)

let read caps (c : chan) n off =
  let p = Proc.myproc () in
  match name_of c.qid.path with
  | "cons" -> read_cons n
  | "kbd" -> read_kbd n
  | "null" | "kprint" -> ""
  | "zero" -> String.make n '\000'
  | "pid" -> readnum off n p.pid numsize
  | "ppid" -> readnum off n p.parent numsize
  | "pgrpid" -> readnum off n 1 numsize
  | "user" -> readstr off n !Dev.eve
  (* which kernel this is: the checksum of its objects (Machine.stamp),
   * for one who built a kernel and wants to know that it is the one
   * running (tests/self.sh says it with the build's time) *)
  | "osversion" -> readstr off n (Machine.stamp () ^ "\n")
  | "kmesg" -> readstr off n (Buffer.contents kmesg)
  (* the clock (Dev.epoch): the seconds, the nanoseconds, the ticks and how many a second *)
  | "time" ->
      let secs = unsigned (!Dev.epoch + (!Proc.ticks / 100)) in
      readstr off n (pad numsize secs ^ pad vlnumsize (secs ^ "000000000")
                     ^ pad vlnumsize (string_of_int !Proc.ticks) ^ pad vlnumsize "100")
  | "sysstat" -> readstr off n (sysstat ())
  (* ms in all since the boot: each core's waits for the kernel's lock,
   * processes ready that no core ran yet, processes waiting for a page *)
  | "waits" ->
      readstr off n (Printf.sprintf "lock %s\nready %d\npage %d\n"
                       (String.concat " " (List.init !cores (fun c -> string_of_int (Machine.klock_wait c))))
                       !Proc.ready_waited !Proc.page_waited)
  (* what held the kernel's lock, since the boot (Proc's accounts):
   * each account entered, its name, how many times and its ms; first
   * the parts of their time timed apart, "in" and the same (the
   * kernel's collections, gc; the card's transfers); last, "out", an
   * account's name and its ms out of the lock, not held (Proc.add_out) *)
  | "lockstat" ->
      let b = Buffer.create 1024 in
      Buffer.add_string b (Printf.sprintf "in gc %d %d\n" (Machine.gc_count ()) (Machine.gc_held ()));
      for i = 0 to !Proc.nparts_used - 1 do
        Buffer.add_string b (Printf.sprintf "in %s %d %d\n" Proc.part_names.(i) Proc.part_n.(i) Proc.part_ms.(i))
      done;
      for a = 0 to Proc.naccounts - 1 do
        if Proc.held_n.(a) > 0 || Proc.held_ms.(a) > 0 then
          Buffer.add_string b (Printf.sprintf "%s %d %d\n" Proc.account_names.(a) Proc.held_n.(a) Proc.held_ms.(a))
      done;
      for a = 0 to Proc.naccounts - 1 do
        if Proc.out_ms.(a) > 0 then
          Buffer.add_string b
            (Printf.sprintf "out %s %d\n" Proc.account_names.(a) Proc.out_ms.(a))
      done;
      readstr off n (Buffer.contents b)
  | "cputime" ->
      let ms = (!Proc.ticks - p.start) * 10 in
      readstr off n (String.concat "" (List.map (fun v -> pad numsize (string_of_int v)) [ p.utime; p.stime; ms; p.cutime; p.cstime ]))
  (* the board's generator (Rng).
   * old: let r = Bytes.make n '\000' in for i = 0 to n - 1 do Bytes.set r i (Char.chr (Random.int 256)) done; ...,
   * numbers anyone computes again: no secret of TLS's could be read here *)
  | "random" ->
      (match Rng.bytes caps n with
       | Some r -> r
       | None -> raise (Error "no random number generator"))
  (* old: 9pi's numbers of one boot, as a string; now this kernel's: the
   * memory, the pages below the processes', theirs taken and in all,
   * and no swap; the images' memory (Machine.Imag: 9pi's imagmem,
   * its "kernel draw"; old: 0/0) *)
  | "swap" ->
      let lo, hi = Arch.pages in
      let all = (hi - lo) / 4096 in
      readstr off n (Printf.sprintf "%d memory\n4096 pagesize\n%d kernel\n%d/%d user\n0/0 swap\n%d/%d kernel malloc\n%d/%d kernel draw\n" hi (lo / 4096) (all - Mmu.nfree ()) all (Machine.heap_top ()) (Machine.heap_limit ()) (Machine.Imag.used ()) (Machine.Imag.size ()))
  (* the same three, 8 bytes each, the high one first *)
  | "bintime" ->
      let all = nanoseconds (!Dev.epoch + (!Proc.ticks / 100)) ((!Proc.ticks mod 100) * 10000000) ^ be64 !Proc.ticks ^ be64 100 in
      String.sub all 0 (min n 24)
  | _ -> raise (Error egreg)

(* the swap's pager started (its kernel process: a pid) *)
let kpager = ref false

let write (c : chan) s _ =
  (match name_of c.qid.path with
   | "cons" -> print s
   | "consctl" ->
       if s = "rawon" then raw := true
       else if s = "rawoff" then begin raw := false; if Buffer.length line > 0 then send () end
       else if s = "holdon" || s = "holdoff" then ()
       else raise (Error ebadctl)
   (* (and "draw N": which of the pixels' copies give the kernel's lock
    * back, Machine.Imag.switch: 0 none, 7 all, to compare on a board:
    * echo draw 0 > /dev/swap) *)
   | "swap" when String.length s > 5 && String.sub s 0 5 = "draw " ->
       Machine.Imag.switch (try int_of_string (String.trim (String.sub s 5 (String.length s - 5))) with Failure _ -> raise (Error ebadarg))
   | "swap" -> if s = "start" && not !kpager then begin kpager := true; Proc.kproc "kpager" end
   (* the clock set: the seconds since 1970 now, in decimal *)
   | "time" ->
       let secs = try int_of_string (String.trim s) with Failure _ -> raise (Error ebadarg) in
       Dev.epoch := secs - (!Proc.ticks / 100)
   | "null" | "bintime" -> ()
   | _ -> raise (Error eperm));
  String.length s

let init (caps : < Kcap.random; Kcap.procs; .. >) =
  table := (fun () -> Proc.all caps);
  let root = { path = qdir; vers = 0; typ = Qt_dir } in
  let d = Dev.default 'c' "cons" in
  Dev.register { d with
    Dev.attach = (fun _ -> Dev.attach 'c' 0 root);
    Dev.walk = Dev.tab_walk entries (fun _ -> root);
    Dev.stat = Dev.tab_stat "#c" entries (fun _ -> root);
    (* (kbd is walked to, not listed: a listing of #c is in the sessions
     * recorded from the C 9pi, the twin's, which has no such file) *)
    Dev.dirs = Dev.tab_dirs (fun path -> List.filter (fun (e : Dev.dirtab) -> e.Dev.dname <> "kbd") (entries path));
    Dev.open_ = (fun c m ->
      if c.qid.path <> qdir && name_of c.qid.path = "kbd" then kbd_messages := [];
      let c = Dev.tab_open c m in
      if c.qid.path <> qdir && name_of c.qid.path = "consctl" then incr ctls;
      c);
    (* consctl's last close: the console is not raw any more (Plan 9's
     * rule: a program that asked for rawon and ended, or was killed,
     * leaves a console that echoes; a game quit left the shell's
     * without) *)
    Dev.close = (fun c ->
      if c.qid.path <> qdir && name_of c.qid.path = "consctl" then begin
        decr ctls;
        if !ctls = 0 && !raw then begin raw := false; if Buffer.length line > 0 then send () end
      end);
    Dev.read = read caps;
    Dev.write = write;
  }
