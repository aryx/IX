(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Plan9.mli *)

(*****************************************************************************)
(* The a.out *)
(*****************************************************************************)

open Common

type aout = { text : int; data : int; bss : int; entry : int }

(* _MAGIC(0, 20): (4*20+0)*20+7, arm's *)
let magic = 0x647
let hdrsz = 32
let utzero = 0x1000
let page = 4096

let parse s =
  let be32 o = Bits.of_int32 (String.get_int32_be s o) in
  if String.length s >= hdrsz && be32 0 = magic then
    Some { text = be32 4; data = be32 8; bss = be32 12; entry = be32 20 }
  else None

let round n = (n + page - 1) / page * page

(*****************************************************************************)
(* The process *)
(*****************************************************************************)

(* a file the emulator is: the namespace's few synthesized files *)
type virt =
  | Pid                            (* #c/pid, /dev/pid *)
  | Bintime                        (* /dev/bintime: nanoseconds, big-endian *)
  | Env of string                  (* /env/NAME *)
  | Note of int                    (* /proc/PID/note: writing posts a note *)
  | Text                           (* /proc/PID/text: the a.out (its runtime reads its tables) *)
  | Other of int * string          (* another process's mem, regs, ctl, status, text, note: Proc9 *)
  | Ctl                            (* /proc/PID/ctl, its own: hang (stopped at its next exec) *)

type file = {
  path : string;                   (* absolute, for fd2path and directory reads *)
  virt : virt option;
  mutable content : string;        (* a virtual file's bytes *)
  mutable offset : int;            (* a virtual file's or a directory's *)
  rclose : bool;                   (* ORCLOSE: removed on close *)
}

(* a note being handled: where its Ureg is, to restore it *)
type handling = { ureg : int; note : string }

type proc = {
  host : Host_calls.t;
  mem : Memory.t;
  name : string;
  image : string;                            (* the a.out, as loaded *)
  image_path : string;                       (* its file (text's stat: the same qid, as acid checks) *)
  heap_base : int;                           (* the page after the bss *)
  bss_end : int;                             (* libc's end: brk's least *)
  files : (int, file) Hashtbl.t;
  mutable errstr : string;
  mutable handler : int;
  mutable handling : handling list;
  notes : string Queue.t;
  children : (int, int) Hashtbl.t;           (* pid: the read end of its exit string's pipe *)
  dir_pending : (int, Host_calls.dirent) Hashtbl.t;
}

(* what survives an exec (the same host process, a new program): the
 * environment (Plan 9 keeps it in /env, not in the program's memory),
 * and the pipe the parent reads this process's exit string from *)
let env : (string, string) Hashtbl.t = Hashtbl.create 32
let env_loaded = ref false
let exit_pipe : int option ref = ref None

let stack_top = Bits.mask32 (1 lsl 31)
let stack_size = 1024 * 1024
let tos_size = 64

(* the segments attached (segattach, below), none after an exec *)
let attached : (int * int) list ref = ref []

let load host mem (a : aout) file argv envp =
  attached := [];
  if not !env_loaded then begin
    List.iter (function
      | [%s name ^ "=" ^ value] -> Hashtbl.replace env name value
      | _ -> ()) envp;
    env_loaded := true
  end;
  (* the text with its header from utzero, the data on the next page,
   * the bss after it; the heap from the page after the bss *)
  let text_end = round (utzero + hdrsz + a.text) in
  Memory.map mem ~base:utzero ~size:(text_end - utzero) "text";
  Memory.write_string mem utzero (String.sub file 0 (hdrsz + a.text));
  let data_end = round (text_end + a.data + a.bss) in
  Memory.map mem ~base:text_end ~size:(data_end - text_end) "data";
  Memory.write_string mem text_end (String.sub file (hdrsz + a.text) a.data);
  Memory.map mem ~base:data_end ~size:0 "heap";
  Memory.map mem ~base:(stack_top - stack_size) ~size:stack_size "stack";
  (* as 5i's initstk: the Tos at the top (r0 points at it; the pid in
   * it), then argc (argv[0] included), argv, nil; the strings above *)
  let tos = stack_top - tos_size in
  Memory.store32 mem (tos + 48) (host.Host_calls.getpid ());
  (* a debugger's request comes by a signal (Proc9); a process hung
   * (ctl's hang) stops here, at its exec, before its first instruction *)
  host.signal Proc9.signal Host_calls.Catch;
  if !Proc9.hung then (Proc9.hung := false; Proc9.stopped := true; Linux.signal_waiting := true);
  let strings = List.fold_left (fun acc s -> acc + String.length s + 1) 0 argv in
  let sp = (tos - strings - (4 * (List.length argv + 2))) land lnot 7 in
  Memory.store32 mem sp (List.length argv);
  let ap = ref (sp + (4 * (List.length argv + 2))) in
  List.iteri (fun i s ->
    Memory.store32 mem (sp + 4 + (4 * i)) !ap;
    Memory.write_string mem !ap (s ^ "\000");
    ap := !ap + String.length s + 1) argv;
  Memory.store32 mem (sp + 4 + (4 * List.length argv)) 0;
  let name = Filename.basename (match argv with a :: _ -> a | [] -> "a.out") in
  let image_path = match argv with
    | a :: _ when a <> "" && a.[0] = '/' -> a
    | a :: _ -> host.Host_calls.getcwd () ^ "/" ^ a
    | [] -> "" in
  let p = { host; mem; name; image = file; image_path; heap_base = data_end; bss_end = text_end + a.data + a.bss; files = Hashtbl.create 8; errstr = ""; handler = 0; handling = [];
            notes = Queue.create (); children = Hashtbl.create 4; dir_pending = Hashtbl.create 4 } in
  p, a.entry, sp, tos

(*****************************************************************************)
(* Errors *)
(*****************************************************************************)

exception Error of string

(* the host's errno, as Plan 9's kernel words it *)
let error_of = function
  | 2 -> "file does not exist"
  | 13 | 1 -> "permission denied"
  | 17 -> "file already exists"
  | 20 -> "not a directory"
  | 21 -> "is a directory"
  | 39 -> "directory not empty"
  | 9 -> "fd out of range or not open"
  | 10 -> "no living children"
  | 36 -> "file name too long"
  | 28 -> "file system full"
  | 32 -> "write on closed pipe"
  | e -> Printf.sprintf "i/o error (errno %d)" e

let ok = function Ok v -> v | Error e -> raise (Error (error_of e))

(*****************************************************************************)
(* The namespace *)
(*****************************************************************************)

let absolute p path =
  let path = if Filename.is_relative path then Filename.concat (p.host.getcwd ()) path else path in
  (* ".", "..", "//" folded: fd2path's answer *)
  let parts = List.fold_left (fun acc c -> match c with
    | "" | "." -> acc
    | ".." -> (match acc with _ :: r -> r | [] -> [])
    | c -> c :: acc) [] (String.split_on_char '/' path) in
  "/" ^ String.concat "/" (List.rev parts)

let virt_of p path =
  match String.split_on_char '/' path with
  | [ "#c"; "pid" ] | [ ""; "dev"; "pid" ] -> Some Pid
  | [ ""; "dev"; "bintime" ] -> Some Bintime
  | [ ""; "env"; name ] when name <> "" -> Some (Env name)
  | [ ""; "proc"; pid; "note" ] when int_of_string_opt pid = Some (p.host.getpid ()) -> Some (Note (p.host.getpid ()))
  | [ ""; "proc"; pid; "text" ] when int_of_string_opt pid = Some (p.host.getpid ()) -> Some Text
  | [ ""; "proc"; pid; "ctl" ] when int_of_string_opt pid = Some (p.host.getpid ()) -> Some Ctl
  | [ ""; "proc"; pid; ("mem" | "regs" | "ctl" | "status" | "text" | "note" | "segment" as f) ] ->
      (match int_of_string_opt pid with Some n when n <> p.host.getpid () -> Some (Other (n, f)) | _ -> None)
  | _ -> None

let be64 v = String.init 8 (fun i -> Char.chr (Int64.to_int (Int64.logand (Int64.shift_right_logical v (8 * (7 - i))) 0xffL)))

(* a virtual file's bytes, when opened *)
let content p = function
  | Pid -> Printf.sprintf "%11d " (p.host.getpid ())
  | Bintime -> ""
  | Env name -> Hashtbl.find_opt env name ||| ""
  | Note _ -> ""
  | Text -> p.image
  | Other _ | Ctl -> ""

(* a host descriptor reserved for a virtual file: its number is then
 * the host's, never clashing *)
let reserve p = ok (p.host.openat None "/dev/null" 0 0)

let add p fd path virt ~rclose =
  let f = { path; virt; content = (match virt with Some v -> content p v | None -> ""); offset = 0; rclose } in
  Hashtbl.replace p.files fd f; fd

(* Plan 9's open modes, as Linux's flags: OREAD 0, OWRITE 1, ORDWR 2,
 * OEXEC 3 (read); OTRUNC 16, OCEXEC 32, ORCLOSE 64, OEXCL 0x1000 *)
let linux_flags mode =
  let acc = match mode land 3 with 1 -> 1 | 2 -> 2 | _ -> 0 in
  acc lor (if mode land 16 <> 0 then 0o1000 else 0) lor (if mode land 32 <> 0 then 0o2000000 else 0)
  lor (if mode land 0x1000 <> 0 then 0o200 else 0)

(* a name: "#c/pid" is a device's, not relative to the directory *)
let resolve p name = if String.length name > 0 && name.[0] = '#' then name, virt_of p name else let path = absolute p name in path, virt_of p path

(* /fd/N (#d/N, Plan 9's dup device): a new descriptor of the open file
 * N, as acid opens its standard input (Bopen("/fd/0")) *)
let fd_file name =
  match String.split_on_char '/' name with
  | [ ""; "fd"; n ] | [ "#d"; n ] -> int_of_string_opt n
  | _ -> None

let sys_open p name mode =
  let path, v = resolve p name in
  match fd_file name, v with
  | Some n, _ -> add p (ok (p.host.dup n)) path (match Hashtbl.find_opt p.files n with Some f -> f.virt | None -> None) ~rclose:false
  | None, v ->
  match v with
  | Some (Env n) when not (Hashtbl.mem env n) -> raise (Error "file does not exist")
  | Some v -> add p (reserve p) path (Some v) ~rclose:false
  | None ->
      let fd = ok (p.host.openat None path (linux_flags mode) 0) in
      add p fd path None ~rclose:(mode land 64 <> 0)

let dmdir = 1 lsl 31

let sys_create p name mode perm =
  let path = absolute p name in
  match virt_of p path with
  | Some (Env n) -> Hashtbl.replace env n ""; add p (reserve p) path (Some (Env n)) ~rclose:false
  | Some _ -> raise (Error "permission denied")
  | None ->
      if Bits.mask32 perm land dmdir <> 0 then begin
        ok (p.host.mkdir path (perm land 0o777));
        add p (ok (p.host.openat None path 0 0)) path None ~rclose:false
      end
      else
        let fd = ok (p.host.openat None path (linux_flags mode lor 0o100 lor 0o1000) (perm land 0o777)) in
        add p fd path None ~rclose:(mode land 64 <> 0)

let file p fd = match Hashtbl.find_opt p.files fd with Some f -> Some f | None -> None

let remove_path p path =
  match virt_of p path with
  | Some (Env n) -> Hashtbl.remove env n
  | Some _ -> raise (Error "permission denied")
  | None ->
      let st : Host_calls.stat = ok (p.host.stat path) in
      if st.kind = Dir then ok (p.host.rmdir path) else ok (p.host.unlink path)

let sys_close p fd =
  (match file p fd with
   | Some f ->
       Hashtbl.remove p.files fd;
       Hashtbl.remove p.dir_pending fd;
       if f.rclose then (try remove_path p f.path with Error _ -> ())
   | None -> ());
  ok (p.host.close fd)

(*****************************************************************************)
(* Stat records (9P's machine-independent form) *)
(*****************************************************************************)

let user () = Hashtbl.find_opt env "user" ||| (Hashtbl.find_opt env "USER" ||| "none")

(* size[2] type[2] dev[4] qid[13] mode[4] atime[4] mtime[4] length[8]
 * name[s] uid[s] gid[s] muid[s], little-endian *)
let stat_record name (st : Host_calls.stat) =
  let b = Buffer.create 64 in
  let u8 v = Buffer.add_char b (Char.chr (v land 0xff)) in
  let u16 v = u8 v; u8 (v lsr 8) in
  let u32 v = u16 (v land 0xffff); u16 ((v lsr 16) land 0xffff) in
  (* the high word: none under js_of_ocaml's 32-bit ints *)
  let u64 v = u32 (Bits.mask32 v); u32 (if Bits.native then Bits.mask32 (v asr 32) else 0) in
  let str s = u16 (String.length s); Buffer.add_string b s in
  let dir = st.kind = Dir in
  let user = user () in
  u16 0; u16 (Char.code 'M'); u32 st.dev;
  u8 (if dir then 0x80 else 0); u32 (int_of_float st.mtime); u64 st.ino;
  u32 ((if dir then dmdir else 0) lor st.perm);
  u32 (int_of_float st.atime); u32 (int_of_float st.mtime);
  u64 (if dir then 0 else st.size);
  str name; str user; str user; str user;
  let r = Buffer.to_bytes b in
  Bytes.set_uint16_le r 0 (Bytes.length r - 2);
  Bytes.to_string r

(* the processes this one stopped, as their debugger: no signal for
 * them, they wait for the next request (Proc9) *)
let debugging : (int, unit) Hashtbl.t = Hashtbl.create 4

let asked p pid request =
  match Proc9.ask p.host pid ~stopped:(Hashtbl.mem debugging pid) request with
  | Ok s -> s
  | Error e -> Hashtbl.remove debugging pid; raise (Error e)

(* the trap a stopped process shows its debugger (the Ureg's type, 5db's
 * armexcep: 0x17 a breakpoint's prefetch abort, 0x12 an interrupt:
 * stopped between two instructions) *)
let trap = ref 0x12

let rec virt_stat p v =
  let now = p.host.now () in
  let text path = match p.host.stat path with
    | Ok st -> Some (stat_record "text" st)
    | Error _ -> None in
  match v with
  | Text -> (match text p.image_path with Some r -> r | None -> virt_stat_of p v now)
  | Other (pid, "text") -> (match text (asked p pid "textpath") with Some r -> r | None -> virt_stat_of p v now)
  | _ -> virt_stat_of p v now

and virt_stat_of p v now =
  let name = match v with Pid -> "pid" | Bintime -> "bintime" | Env n -> n | Note _ -> "note" | Text -> "text" | Other (_, f) -> f | Ctl -> "ctl" in
  stat_record name { dev = 0; ino = 0; kind = Reg; perm = 0o644; nlink = 1; uid = 0; gid = 0; rdev = 0;
                     size = String.length (content p v); atime = now; mtime = now; ctime = now }

(* a record in [n] bytes at [buf]: all of it, or, too small, its size
 * alone (the caller retries: libc's dirfstat) *)
let put_record p buf n r =
  if String.length r <= n then (Memory.write_string p.mem buf r; String.length r)
  else if n >= 2 then (Memory.write_string p.mem buf (String.sub r 0 2); 2)
  else raise (Error "stat buffer too small")

(* the fields a wstat changes (~0: unchanged): the mode, the length,
 * the name *)
let wstat p ~path ~fd r =
  let u16 o = Char.code r.[o] lor (Char.code r.[o + 1] lsl 8) in
  let u32 o = u16 o lor (u16 (o + 2) lsl 16) in
  let mode = u32 21 and len_lo = u32 33 and len_hi = u32 37 in
  let name_len = u16 41 in
  let name = String.sub r 43 name_len in
  let with_fd f = match fd with
    | Some fd -> f fd
    | None -> let fd = ok (p.host.openat None path 0 0) in Fun.protect ~finally:(fun () -> ignore (p.host.close fd)) (fun () -> f fd) in
  let ones = Bits.mask32 (-1) in
  if mode <> ones then with_fd (fun fd -> ok (p.host.fchmod fd (mode land 0o777)));
  if not (len_lo = ones && len_hi = ones) then
    with_fd (fun fd -> ok (p.host.ftruncate fd (len_lo lor (len_hi lsl 32))));
  if name <> "" && name <> Filename.basename path then
    ok (p.host.rename path (Filename.concat (Filename.dirname path) name))

(*****************************************************************************)
(* Reading and writing *)
(*****************************************************************************)

(* a directory read: whole stat records, as many as fit *)
let read_dir p fd (f : file) n =
  let b = Buffer.create n in
  let rec fill () =
    let e : Host_calls.dirent option = match Hashtbl.find_opt p.dir_pending fd with
      | Some e -> Hashtbl.remove p.dir_pending fd; Some e
      | None -> ok (p.host.readdir fd) in
    match e with
    | None -> ()
    | Some { d_name = "." | ".."; _ } -> fill ()
    | Some e ->
        (match p.host.stat (Filename.concat f.path e.d_name) with
         | Error _ -> fill ()
         | Ok st ->
             let r = stat_record e.d_name st in
             if Buffer.length b + String.length r > n then Hashtbl.replace p.dir_pending fd e
             else (Buffer.add_string b r; fill ())) in
  fill ();
  if Buffer.length b = 0 && Hashtbl.mem p.dir_pending fd then raise (Error "buffer too small for a directory entry");
  Buffer.contents b

let is_dir p fd = match p.host.fstat fd with Ok st -> st.kind = Dir | Error _ -> false

(* at [off], or at the file's offset when -1 *)
let slice s at n = if at >= String.length s then "" else String.sub s at (min n (String.length s - at))

let sys_pread p fd buf n off =
  let data =
    match file p fd with
    | Some ({ virt = Some (Other (pid, f)); _ } as fl) ->
        let at = if off = -1 then fl.offset else off in
        let s = match f with
          | "mem" | "text" -> asked p pid (Printf.sprintf "%s %d %d" f at n)
          | "regs" | "status" | "segment" -> slice (asked p pid f) at n
          | "note" -> slice (asked p pid "rnote") 0 n     (* its first note, taken *)
          | _ -> raise (Error "permission denied") in
        if off = -1 then fl.offset <- at + String.length s;
        s
    | Some { virt = Some Bintime; _ } -> be64 (Int64.of_float (p.host.now () *. 1e9))
    | Some ({ virt = Some _; _ } as f) ->
        let at = if off = -1 then f.offset else off in
        let s = if at >= String.length f.content then "" else String.sub f.content at (min n (String.length f.content - at)) in
        if off = -1 then f.offset <- f.offset + String.length s;
        s
    | Some f when is_dir p fd -> read_dir p fd f n
    | _ ->
        if off = -1 then ok (p.host.read fd n)
        else begin
          let cur = ok (p.host.lseek fd 0 1) in
          ignore (ok (p.host.lseek fd off 0));
          let s = ok (p.host.read fd n) in
          ignore (ok (p.host.lseek fd cur 0));
          s
        end in
  let data = if String.length data > n then String.sub data 0 n else data in
  Memory.write_string p.mem buf data;
  String.length data

let sys_pwrite p fd s off =
  match file p fd with
  | Some ({ virt = Some (Env name); _ } as f) ->
      let at = if off = -1 then f.offset else off in
      let c = f.content in
      let c = if at > String.length c then c ^ String.make (at - String.length c) '\000' else c in
      let after = if at + String.length s < String.length c then String.sub c (at + String.length s) (String.length c - at - String.length s) else "" in
      f.content <- String.sub c 0 at ^ s ^ after;
      if off = -1 then f.offset <- at + String.length s;
      Hashtbl.replace env name f.content;
      String.length s
  | Some { virt = Some (Note _); _ } -> Queue.add s p.notes; Linux.signal_waiting := true; String.length s
  | Some { virt = Some Ctl; _ } ->
      if String.trim s = "hang" then (Proc9.hung := true; String.length s) else raise (Error "bad process control message")
  | Some ({ virt = Some (Other (pid, f)); _ } as fl) ->
      let at = if off = -1 then fl.offset else off in
      (match f with
       | "mem" | "regs" -> ignore (asked p pid (Printf.sprintf "w%s %d\n%s" f at s))
       | "note" -> ignore (asked p pid ("note\n" ^ s))
       | "ctl" ->
           let msg = String.trim s in
           (* startstop: started, then waited for (waitstop: no
            * signal; the target opens its pipe once it is stopped) *)
           if msg = "waitstop" then ignore (Proc9.ask p.host pid ~stopped:true "ctl waitstop")
           else ignore (asked p pid ("ctl " ^ msg));
           if msg = "startstop" then ignore (Proc9.ask p.host pid ~stopped:true "ctl waitstop");
           if msg = "stop" || msg = "startstop" || msg = "waitstop" then Hashtbl.replace debugging pid ()
           else if msg = "start" then Hashtbl.remove debugging pid
           else if msg = "kill" then (Hashtbl.remove debugging pid; Proc9.forget p.host pid)
       | _ -> raise (Error "permission denied"));
      if off = -1 then fl.offset <- at + String.length s;
      String.length s
  | Some { virt = Some _; _ } -> raise (Error "permission denied")
  | _ ->
      if off = -1 then ok (p.host.write fd s)
      else begin
        let cur = ok (p.host.lseek fd 0 1) in
        ignore (ok (p.host.lseek fd off 0));
        let n = ok (p.host.write fd s) in
        ignore (ok (p.host.lseek fd cur 0));
        n
      end

let sys_seek p fd off whence =
  match file p fd with
  | Some ({ virt = Some _; _ } as f) ->
      let o = match whence with 0 -> off | 1 -> f.offset + off | _ -> String.length f.content + off in
      if o < 0 then raise (Error "negative offset");
      f.offset <- o; o
  | _ -> ok (p.host.lseek fd off whence)

(*****************************************************************************)
(* Processes *)
(*****************************************************************************)

(* the exit string's host status: 0 for none, a number's own (rc's
 * exit 3, and mini-ml's runtime's: its digits), 1 for any other *)
let exits p msg =
  (match !exit_pipe with
   | Some fd -> ignore (p.host.write fd msg); ignore (p.host.close fd); exit_pipe := None
   | None -> ());
  (* the pipes a debugger made for this process, if one did *)
  Proc9.forget p.host (p.host.getpid ());
  raise (Linux.Exit (if msg = "" then 0 else match int_of_string_opt msg with Some n when n > 0 && n < 256 -> n | _ -> 1))

let rfproc = 16 and rfmem = 32

let sys_rfork p flags =
  if flags land rfproc = 0 then 0
  else if flags land rfmem <> 0 then raise (Error "rfork: shared memory not supported")
  else begin
    let r, w = ok (p.host.pipe ()) in
    match ok (p.host.fork ()) with
    | 0 ->
        ignore (p.host.close r);
        (match !exit_pipe with Some fd -> ignore (p.host.close fd) | None -> ());
        Hashtbl.iter (fun _ fd -> ignore (p.host.close fd)) p.children;
        Hashtbl.reset p.children;
        exit_pipe := Some w;
        0
    | pid -> ignore (p.host.close w); Hashtbl.replace p.children pid r; pid
  end

(* Plan 9's quoting (%q): '' for the empty string, quotes doubled *)
let quote s =
  if s <> "" && not (String.exists (fun c -> c = ' ' || c = '\'' || c = '\t' || c = '\n') s) then s
  else "'" ^ String.concat "''" (String.split_on_char '\'' s) ^ "'"

(* "pid utime stime real msg", msg the child's exit string as the kernel
 * words it: "name pid: string" *)
let sys_await p =
  let pid, status = ok (p.host.wait4 (-1) 0) in
  let msg = match Hashtbl.find_opt p.children pid with
    | Some fd ->
        Hashtbl.remove p.children pid;
        let rec all acc = match p.host.read fd 256 with Ok "" | Error _ -> acc | Ok s -> all (acc ^ s) in
        let m = all "" in
        ignore (p.host.close fd); m
    | None -> if status = 0 then "" else "killed" in
  let msg = if msg = "" then "" else Printf.sprintf "%s %d: %s" p.name pid msg in
  Printf.sprintf "%d 0 0 0 %s" pid (quote msg)

(*****************************************************************************)
(* Notes *)
(*****************************************************************************)

let note_of_signal = function 14 -> Some "alarm" | 1 -> Some "hangup" | 2 -> Some "interrupt" | 15 -> Some "kill" | _ -> None

(* arm's Ureg: r0-r12, sp, lr, type, psr, pc *)
let ureg_words = 18
let errmax = 128

let psr (st : Arm32_isa.state) =
  (if st.n then 1 lsl 31 else 0) lor (if st.z then 1 lsl 30 else 0) lor (if st.c then 1 lsl 29 else 0)
  lor (if st.v then 1 lsl 28 else 0) lor 0x10

(* a debugger's request (Proc9), answered between two instructions:
 * the memory, the registers as Plan 9's Ureg (r0-r12, sp, lr, type,
 * psr, pc: the next instruction's), the status, the text; ctl's stop,
 * start, kill; a note. The data, and what is done after the answer *)
let field w s = let s = if String.length s > w - 1 then String.sub s 0 (w - 1) else s in s ^ String.make (w - String.length s) ' '
let num v = Printf.sprintf "%11d " v

let status p =
  field 28 p.name ^ field 28 (user ()) ^ field 12 (if !Proc9.stopped then "Stopped" else "Running")
  ^ String.concat "" (List.map num [ 0; 0; 0; 0; 0; 0; 0; 0; 0 ])

(* /proc/PID/segment, as devproc's: the stack first (libmach's
 * stacktop reads its top there: acid's map of the stack), then the
 * text, the data, the bss and the heap above it *)
let segments p =
  let line name ro base top = Printf.sprintf "%-6s %c  %08x %08x %4d\n" name (if ro then 'R' else ' ') base top 1 in
  let text_end = Memory.segment_end p.mem "text" in
  line "Stack" false (stack_top - stack_size) stack_top
  ^ line "Text" true utzero text_end
  ^ line "Data" false text_end p.heap_base
  ^ line "Bss" false p.heap_base (Memory.segment_end p.mem "heap")

let answer p (st : Arm32_isa.state) r =
  let line, data = match String.index_opt r '\n' with
    | Some i -> String.sub r 0 i, String.sub r (i + 1) (String.length r - i - 1)
    | None -> r, "" in
  let words () = Array.append (Array.sub st.r 0 15) [| !trap; psr st; st.next |] in
  let ureg () = String.concat "" (Array.to_list (Array.map (fun w ->
    let b = Bytes.create 4 in Bytes.set_int32_le b 0 (Int32.of_int w); Bytes.to_string b) (words ()))) in
  let fault f = try f () with Memory.Fault _ -> failwith "fault" in
  let none = ("", ignore) in
  match String.split_on_char ' ' line with
  | [ "mem"; a; n ] -> (fault (fun () -> Memory.read_string p.mem (int_of_string a) (int_of_string n)), ignore)
  | [ "wmem"; a ] -> fault (fun () -> Memory.write_string p.mem (int_of_string a) data); Memory.code_written := true; none
  | [ "regs" ] -> (ureg (), ignore)
  | [ "wregs"; off ] ->
      let u = Bytes.of_string (ureg ()) and off = int_of_string off in
      if off < 0 || off + String.length data > Bytes.length u then failwith "bad offset";
      Bytes.blit_string data 0 u off (String.length data);
      let w i = Bits.mask32 (Int32.to_int (Bytes.get_int32_le u (4 * i))) in
      for i = 0 to 14 do st.r.(i) <- w i done;
      let f = w 16 in
      st.n <- f land (1 lsl 31) <> 0; st.z <- f land (1 lsl 30) <> 0;
      st.c <- f land (1 lsl 29) <> 0; st.v <- f land (1 lsl 28) <> 0;
      st.next <- w 17;
      none
  | [ "status" ] -> (status p, ignore)
  | [ "text"; a; n ] -> (slice p.image (int_of_string a) (int_of_string n), ignore)
  | [ "textpath" ] -> (p.image_path, ignore)
  | [ "segment" ] -> (segments p, ignore)
  | [ "ctl"; "stop" ] -> Proc9.stopped := true; none
  | [ "ctl"; "start" ] -> Proc9.stopped := false; trap := 0x12; none
  | [ "ctl"; "startstop" ] -> Proc9.stopped := false; Proc9.traced := true; trap := 0x12; none
  | [ "ctl"; "waitstop" ] -> none
  | [ "ctl"; "hang" ] -> Proc9.hung := true; none
  | [ "rnote" ] -> ((if Queue.is_empty p.notes then "" else Queue.pop p.notes), ignore)
  | [ "ctl"; "kill" ] -> Proc9.stopped := false; ("", fun () -> exits p "sys: killed")
  | [ "note" ] -> Queue.add data p.notes; none
  | [ "ctl"; _ ] -> failwith "bad process control message"
  | _ -> failwith "bad request"

(* arm's breakpoint (principia's 5db: BKPT, E1200070): the note "sys:
 * breakpoint", the pc left at it; a traced process stops there (its
 * debugger reads the note, puts the instruction back), another dies of
 * it, as on Plan 9 *)
let breakpoint_instruction = 0xe1200070

let breakpoint p (st : Arm32_isa.state) ~pc =
  Queue.add "sys: breakpoint" p.notes;
  trap := 0x17;
  st.next <- pc;
  Linux.signal_waiting := true

(* between two instructions: the pending notes (the host's signals among
 * them), the first delivered to the handler notify() named, as
 * principia's kernel does: a Ureg and the note's text on the stack, the
 * handler called with them; a process without one dies of it *)
let deliver p (st : Arm32_isa.state) ~pc =
  Linux.signal_waiting := false;
  let sigs = Linux.take_signals () in
  List.iter (fun sg -> Option.iter (fun n -> Queue.add n p.notes) (note_of_signal sg)) sigs;
  (* traced (startstop): a note stops it, before it is delivered *)
  if !Proc9.traced && not (Queue.is_empty p.notes) then (Proc9.traced := false; Proc9.stopped := true);
  if List.mem Proc9.signal sigs || !Proc9.stopped then begin
    Proc9.serve p.host ~pid:(p.host.getpid ()) (answer p st);
    (* (a debugger's signals meanwhile: one request a signal, served) *)
    List.iter (fun sg -> if sg <> Proc9.signal then Linux.raise_signal sg) (Linux.take_signals ())
  end;
  if p.handling = [] && not (Queue.is_empty p.notes) then begin
    let note = Queue.pop p.notes in
    if p.handler = 0 then exits p note
    else begin
      let m = p.mem and r = st.r in
      let ureg = Bits.mask32 (r.(13) - (4 * ureg_words)) in
      for i = 0 to 14 do Memory.store32 m (ureg + (4 * i)) r.(i) done;
      Memory.store32 m (ureg + 60) 0;
      Memory.store32 m (ureg + 64) (psr st);
      Memory.store32 m (ureg + 68) pc;
      let msg = ureg - errmax in
      let text = if String.length note >= errmax then String.sub note 0 (errmax - 1) else note in
      Memory.write_string m msg (text ^ "\000");
      let sp = msg - 12 in
      Memory.store32 m sp 0; Memory.store32 m (sp + 4) ureg; Memory.store32 m (sp + 8) msg;
      r.(0) <- ureg; r.(13) <- sp; r.(14) <- 0;
      p.handling <- { ureg; note } :: p.handling;
      st.next <- p.handler
    end
  end;
  if p.handling = [] && not (Queue.is_empty p.notes) then Linux.signal_waiting := true

(* noted(NCONT): the Ureg put back, the handler's changes included;
 * anything else: the default action, death *)
let sys_noted p (st : Arm32_isa.state) v =
  match p.handling with
  | [] -> raise (Error "noted: no note being handled")
  | h :: rest ->
      if v <> 0 then exits p h.note
      else begin
        let m = p.mem and r = st.r in
        for i = 0 to 14 do r.(i) <- Memory.load32 m (h.ureg + (4 * i)) done;
        let f = Memory.load32 m (h.ureg + 64) in
        st.n <- f land (1 lsl 31) <> 0; st.z <- f land (1 lsl 30) <> 0;
        st.c <- f land (1 lsl 29) <> 0; st.v <- f land (1 lsl 28) <> 0;
        st.next <- Memory.load32 m (h.ureg + 68);
        p.handling <- rest;
        if not (Queue.is_empty p.notes) then Linux.signal_waiting := true
      end

(*****************************************************************************)
(* The system calls *)
(*****************************************************************************)

(* The segments a program attaches (segattach), [base, base + size):
 * zeros, a class's ("memory" or "shared": the same here, one process
 * per host process), placed where asked or, va 0, below the stack and
 * those attached before, as principia's segattach looks for a hole.
 * segflush tells the processor its decoded instructions may be stale
 * (code written there: a JIT's), as Memory.code_written does for a
 * debugger. The attributes are kept but not enforced (Memory has no
 * rights: see its worse-is-better:), and an exec drops them all. *)
let sys_segattach p (_attr : int) (cls : string) (va : int) (len : int) : int =
  if cls <> "memory" && cls <> "shared" then raise (Error "bad segment class");
  let len = round len in
  if len = 0 then raise (Error "bad segment length");
  let overlaps b = List.exists (fun (a, n) -> b < a + n && a < b + len) !attached
                   || b < Memory.segment_end p.mem "heap" || b + len > stack_top - stack_size in
  let va =
    if va <> 0 then (if va land (page - 1) <> 0 || overlaps va then raise (Error "segments overlap"); va)
    else
      (* (below 1 GB: a program of mini-ml's, its ints of 31 bits, holds
       * the address; mini-9pi's stack is at 512 MB) *)
      let low = List.fold_left (fun m (a, _) -> min m a) (min (stack_top - stack_size) 0x40000000) !attached in
      let va = low - page - len in
      if overlaps va then raise (Error "no room for the segment") else va in
  Memory.map p.mem ~base:va ~size:len (Printf.sprintf "seg%x" va);
  attached := (va, len) :: !attached;
  va

let segment_at (va : int) : int * int =
  match List.find_opt (fun (a, n) -> va >= a && va < a + n) !attached with
  | Some s -> s
  | None -> raise (Error "not in a segment attached")

let sys_segdetach p (va : int) : int =
  let a, _ = segment_at va in
  Memory.unmap p.mem ~base:a;
  attached := List.filter (fun (b, _) -> b <> a) !attached;
  0

(* the pages wholly inside [va, va + len) zeros again (principia frees
 * them, a page of zeros at the next touch) *)
(* (the program's own data too, as mini-9pi's since mini-ml's runtime
 * gives back the half its collector emptied: the range itself, a MB
 * of zeros at a time.
 * old: let a, n = segment_at va, a segment attached only; one string
 * of the range's size) *)
let sys_segfree p (va : int) (len : int) : int =
  let last = match List.find_opt (fun (a, n) -> va >= a && va < a + n) !attached with
    | Some (a, n) -> a + n
    | None -> va + len in
  let lo = round va and hi = min last ((va + len) / page * page) in
  let zeros = String.make 1048576 '\000' in
  let rec go at =
    if at < hi then begin
      let n = min 1048576 (hi - at) in
      Memory.write_string p.mem at (if n = 1048576 then zeros else String.make n '\000');
      go (at + n)
    end in
  go lo;
  0

let sys_segflush () : int =
  Memory.code_written := true;
  Linux.signal_waiting := true;
  0

let names = [|
  "nop"; "rfork"; "exec"; "exits"; "await"; "brk"; "open"; "close"; "dup"; "fd2path"; "pread"; "pwrite"; "seek";
  "create"; "remove"; "chdir"; "stat"; "fstat"; "wstat"; "fwstat"; "bind"; "mount"; "unmount"; "sleep"; "alarm";
  "notify"; "noted"; "pipe"; "segattach"; "segdetach"; "segfree"; "segflush"; "segbrk"; "rendezvous";
  "semacquire"; "semrelease"; "tsemacquire"; "fversion"; "fauth"; "errstr"; "segidle" |]

let log_calls = ref false

(* arm: the number in r0, the arguments on the stack from sp+4, the
 * result in r0; an error: -1, its text in the process's errstr *)
let syscall p (st : Arm32_isa.state) =
  let m = p.mem and h = p.host in
  let nr = st.r.(0) in
  let arg k = Memory.load32 m (Bits.mask32 (st.r.(13) + 4 + (4 * k))) in
  let sarg k = Bits.signed32 (arg k) in
  let vlong k = Int64.to_int (Int64.logor (Int64.of_int (arg k)) (Int64.shift_left (Int64.of_int (arg (k + 1))) 32)) in
  let str k = Memory.read_cstring m (arg k) in
  let strings a =
    let rec go a acc = match Memory.load32 m a with 0 -> List.rev acc | q -> go (Bits.mask32 (a + 4)) (Memory.read_cstring m q :: acc) in
    go a [] in
  let noted = ref false in
  let result =
    try
      match nr with
      | 0 -> 0
      | 1 -> sys_rfork p (arg 0)
      | 2 ->
          let env_list = Hashtbl.fold (fun k v acc -> (k ^ "=" ^ v) :: acc) env [] in
          raise (Linux.Exec (str 0, strings (arg 1), env_list))
      | 3 -> exits p (if arg 0 = 0 then "" else str 0)
      | 4 ->
          let s = sys_await p in
          let s = if String.length s > sarg 1 then String.sub s 0 (sarg 1) else s in
          Memory.write_string m (arg 0) s; String.length s
      | 5 ->                                                         (* brk *)
          (* from libc's end, inside the bss's last page: the heap
           * segment begins on the next *)
          let a = arg 0 in
          if Bits.ult32 a p.bss_end then raise (Error "brk below the bss");
          Memory.resize m "heap" ~size:(max 0 (round a - p.heap_base)); 0
      | 6 -> sys_open p (str 0) (arg 1)
      | 7 -> sys_close p (sarg 0); 0
      | 8 -> if sarg 1 < 0 then ok (h.dup (sarg 0)) else ok (h.dup2 (sarg 0) (sarg 1))
      | 9 ->                                                         (* fd2path *)
          let path = match file p (sarg 0) with Some f -> f.path | None -> raise (Error "fd out of range or not open") in
          if String.length path + 1 > sarg 2 then raise (Error "buffer too small");
          Memory.write_string m (arg 1) (path ^ "\000"); 0
      | 10 -> sys_pread p (sarg 0) (arg 1) (sarg 2) (vlong 3)
      | 11 -> sys_pwrite p (sarg 0) (Memory.read_string m (arg 1) (sarg 2)) (vlong 3)
      | 12 ->                                                        (* seek(ret*, fd, off, whence) *)
          let o = sys_seek p (sarg 1) (vlong 2) (sarg 4) in
          Memory.store32 m (arg 0) (Bits.mask32 o); Memory.store32 m (Bits.mask32 (arg 0 + 4)) (Bits.mask32 (o asr 32)); 0
      | 13 -> sys_create p (str 0) (arg 1) (arg 2)
      | 14 -> remove_path p (absolute p (str 0)); 0
      | 15 -> ok (h.chdir (str 0)); 0
      | 16 ->                                                        (* stat(name, buf, n) *)
          let path = absolute p (str 0) in
          let r = match virt_of p path with
            | Some v -> virt_stat p v
            | None -> stat_record (if path = "/" then "/" else Filename.basename path) (ok (h.stat path)) in
          put_record p (arg 1) (sarg 2) r
      | 17 ->                                                        (* fstat(fd, buf, n) *)
          let fd = sarg 0 in
          let r = match file p fd with
            | Some { virt = Some v; _ } -> virt_stat p v
            | Some f -> stat_record (if f.path = "/" then "/" else Filename.basename f.path) (ok (h.fstat fd))
            | None -> stat_record "" (ok (h.fstat fd)) in
          put_record p (arg 1) (sarg 2) r
      | 18 -> wstat p ~path:(absolute p (str 0)) ~fd:None (Memory.read_string m (arg 1) (sarg 2)); 0
      | 19 ->
          let fd = sarg 0 in
          let path = match file p fd with Some f -> f.path | None -> "" in
          wstat p ~path ~fd:(Some fd) (Memory.read_string m (arg 1) (sarg 2)); 0
      | 23 -> h.sleep (Float.of_int (sarg 0) /. 1000.); 0
      | 24 ->                                                        (* alarm(ms): the old one's remaining ms *)
          h.signal 14 Catch;
          let _, old = h.setitimer 0. (Float.of_int (sarg 0) /. 1000.) in
          int_of_float (Float.round (old *. 1000.))
      | 25 -> p.handler <- arg 0; 0
      | 26 -> noted := true; sys_noted p st (sarg 0); 0
      | 27 ->
          let a, b = ok (h.pipe ()) in
          ignore (add p a "#|/data" None ~rclose:false); ignore (add p b "#|/data1" None ~rclose:false);
          Memory.store32 m (arg 0) a; Memory.store32 m (Bits.mask32 (arg 0 + 4)) b; 0
      | 28 -> sys_segattach p (arg 0) (str 1) (arg 2) (arg 3)       (* segattach(attr, class, va, len) *)
      | 29 -> sys_segdetach p (arg 0)
      | 30 -> sys_segfree p (arg 0) (arg 1)
      | 31 -> sys_segflush ()                                        (* segflush(va, len) *)
      | 40 -> 0         (* segidle(va, len, on): the pages kept as they are *)
      | 39 ->                                                        (* errstr(buf, n): exchanged *)
          let n = sarg 1 in
          let mine = Memory.read_cstring m (arg 0) in
          let old = if String.length p.errstr >= n then String.sub p.errstr 0 (max 0 (n - 1)) else p.errstr in
          Memory.write_string m (arg 0) (old ^ "\000");
          p.errstr <- mine; 0
      | n ->
          raise (Error (Printf.sprintf "system call %s not implemented" (if n < Array.length names then names.(n) else string_of_int n)))
    with Error e -> p.errstr <- e; -1 in
  if not !noted then st.r.(0) <- Bits.mask32 result;
  if !log_calls then
    prerr_endline (Printf.sprintf "[%d] %s(%s, %s, %s) = %d%s" (h.getpid ()) (if nr < Array.length names then names.(nr) else string_of_int nr)
                     (Bits.to_hex32 (arg 0)) (Bits.to_hex32 (arg 1)) (Bits.to_hex32 (arg 2)) result
                     (if result = -1 then " (" ^ p.errstr ^ ")" else ""))
