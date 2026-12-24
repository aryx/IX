(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Sysfile.mli *)

open Types
open Errors
open Usermem

let bit16sz = 2

let sysopen (p : proc) name m =
  let mode = Kchan.mode_of_int m in
  let c = Kchan.namec p name in
  let c = Kchan.named name (fun () -> Kchan.open_ (Kchan.permitted c mode)) in
  try Kchan.fdalloc p c with e -> Kchan.close c; raise e

let syscreate (p : proc) name m perm =
  let c = Kchan.create p name (Kchan.mode_of_int (m land lnot 0x1000)) perm in
  try Kchan.fdalloc p c with e -> Kchan.close c; raise e

let sysclose (p : proc) fd =
  let c = Kchan.fdtochan p fd None in
  p.fgrp.fds.(fd) <- None;
  Kchan.close c;
  0

(* a read's or a write's account by its device (/dev/lockstat: "Pread
 * M"), made at its first use *)
let dev_accounts = Array.make 512 (-1)
let by_dev (p : proc) w (c : chan) =
  let i = (w * 256) + Char.code c.dev in
  if dev_accounts.(i) < 0 then
    dev_accounts.(i) <- Proc.named_account ((if w = 0 then "Pread " else "Pwrite ") ^ String.make 1 c.dev);
  Proc.reaccount p dev_accounts.(i)

let syspread (caps : < Kcap.user; .. >) (p : proc) fd buf n off =
  if n < 0 then raise (Error ebadarg);
  let c = Kchan.fdtochan p fd (Some Oread) in
  by_dev p 0 c;
  if c.qid.typ = Qt_dir then begin
    (match off with Some o when o <> c.offset -> raise (Error edirseek) | _ -> ());
    (* a directory is read in several reads, by position. #p's entries
     * are taken once, at the first, and kept until the end: asked again
     * at each read they shifted when a process started in an earlier
     * slot in between, and ps listed a process twice (bugs/ix.md). The
     * others' are asked at each read, as before: a mounted directory's
     * are 9P messages, and how many there are shows (plumber's two
     * processes take turns, tests/session-d).
     * opti: Kfs's (#x, no union) kept as #p's: its directories were
     * listed again for the read that finds the end, 47,405 directories
     * each twice in make self; the directories' reads were 503 s of
     * Pread x's 722 (plan_9pi_self_speed.md, 2026-11-28).
     * old: let s, k = Dev.dirread (Kchan.dirs c) c.dri n in;
     * then if c.dri = 0 || c.dev <> 'p' *)
    let kept = c.dev = 'p' || (c.dev = 'x' && c.umh = []) in
    if c.dri = 0 || not kept then c.snap <- Kchan.dirs c;
    let s, k = Dev.dirread c.snap c.dri n in
    if k = 0 then c.snap <- [];
    user_write caps p buf s;
    c.dri <- c.dri + k;
    c.offset <- c.offset + String.length s;
    String.length s
  end else begin
    let d = Dev.find c.dev in
    let at = match off with Some o -> o | None -> c.offset in
    (* opti: a file's bytes Kfs keeps copied from its pages into the
     * process's memory, no string between (read_to), when the pages
     * the process gives are there (no fault). In make self, a string of
     * each read made then copied: the kernel's collector 109 s
     * (plan_9pi_self_speed.md, 2026-12-24).
     * old: the read below only *)
    let room = user_room caps p buf n in
    let copy k pa m = user_copy_phys caps p (buf + k) pa m in
    let k = match d.Dev.read_to c n at room copy with
      | Some k -> k
      | None ->
          let s = d.Dev.read c n at in
          user_write caps p buf s;
          String.length s in
    if off = None then c.offset <- c.offset + k;
    k
  end

let syspwrite (caps : < Kcap.user; .. >) (p : proc) fd buf n off =
  if n < 0 then raise (Error ebadarg);
  let s = user_read caps p buf n in
  let c = Kchan.fdtochan p fd (Some Owrite) in
  by_dev p 1 c;
  if c.qid.typ = Qt_dir then raise (Error eisdir);
  (* The bytes' place taken before the write, what was not written given
   * back after (Plan 9's sysfile.c: c->offset += n under the chan's
   * lock): a write may sleep (Kfs under the storage qlock, its card's
   * transfers without the kernel's lock), and another write on the same
   * channel (mk and its recipes into one log) took the offset not yet
   * moved, the two at one place: a line of the build's log lost.
   * A write that fails keeps its place taken (Plan 9 gives it back, in
   * its waserror; here a handler would re-raise, and mini-ml's trace of
   * the exception would then start at it, not where it was raised:
   * tests/panic.sh).
   * old: write at c.offset, then c.offset <- c.offset + m *)
  match off with
  | Some o -> (Dev.find c.dev).Dev.write c s o
  | None ->
      let o = c.offset in
      c.offset <- o + String.length s;
      let m = (Dev.find c.dev).Dev.write c s o in
      c.offset <- c.offset - (String.length s - m);
      m

let sysseek (caps : < Kcap.user; .. >) (p : proc) ret fd lo hi typ =
  let c = Kchan.fdtochan p fd None in
  if c.dev = '|' then raise (Error eisstream);
  let o = if hi = -1 && lo < 0 then lo else match offset lo hi with Some o -> o | None -> -1 in
  let off =
    match typ with
    | 0 -> if c.qid.typ = Qt_dir && o <> 0 then raise (Error eisdir); o
    | 1 -> if c.qid.typ = Qt_dir then raise (Error eisdir); c.offset + o
    | 2 -> if c.qid.typ = Qt_dir then raise (Error eisdir); ((Dev.find c.dev).Dev.stat c).d_length + o
    | _ -> raise (Error ebadarg) in
  if off < 0 then raise (Error enegoff);
  c.offset <- off;
  c.dri <- 0;
  user_write caps p ret (Machine.le32 off ^ Machine.le32 0);
  0

let sysdup (p : proc) fd nfd =
  let c = Kchan.fdtochan p fd None in
  Kchan.incref c;
  if nfd = -1 then (try Kchan.fdalloc p c with e -> Kchan.close c; raise e)
  else begin Kchan.fdalloc_at p nfd c; nfd end

(* one attach (a new pipe), its two ends walked from it *)
let syspipe (caps : < Kcap.user; .. >) (p : proc) addr =
  let d = Kchan.namec p "#|" in
  let dev = Dev.find d.dev in
  let end_ name = let c = Kchan.clone d in c.qid <- dev.Dev.walk d c name; c.cname <- "#|/" ^ name; c in
  let c0 = Kchan.kernel_open (end_ "data") (Kchan.mode_of_int 2) in
  let c1 = Kchan.kernel_open (end_ "data1") (Kchan.mode_of_int 2) in
  let fd0 = Kchan.fdalloc p c0 in
  let fd1 = try Kchan.fdalloc p c1 with e -> p.fgrp.fds.(fd0) <- None; Kchan.close c0; Kchan.close c1; raise e in
  user_write caps p addr (Machine.le32 fd0 ^ Machine.le32 fd1);
  0

let sysfd2path (caps : < Kcap.user; .. >) (p : proc) fd buf n =
  ignore (user_snprint caps p buf n (Kchan.fdtochan p fd None).cname); 0

(* a stat's entry named by the path's last element (dirsetname), into
 * the user's buffer: all of it, or its size alone when it does not fit *)
let stat_out caps (p : proc) (c : chan) buf n =
  if n < bit16sz then raise (Error eshortstat);
  let d = (Dev.find c.dev).Dev.stat c in
  let name = if c.cname = "/" then "/" else Kchan.basename c.cname in
  let e = Dev.encode { d with d_name = name } in
  if String.length e > n then begin user_write caps p buf (String.sub e 0 bit16sz); bit16sz end
  else begin user_write caps p buf e; String.length e end

let sysstat (caps : < Kcap.user; .. >) (p : proc) name buf n =
  let ch = Kchan.namec p name in
  let r = try stat_out caps p ch buf n with e -> Kchan.clunk ch; raise e in
  Kchan.clunk ch;
  r

let sysfstat (caps : < Kcap.user; .. >) (p : proc) fd buf n =
  stat_out caps p (Kchan.fdtochan p fd None) buf n

let wstat caps (p : proc) (c : chan) buf n =
  let d = Dev.decode (user_read caps p buf n) in
  (Dev.find c.dev).Dev.wstat c d;
  n

let syswstat (caps : < Kcap.user; .. >) (p : proc) name buf n =
  wstat caps p (Kchan.namec_nomount p name) buf n
let sysfwstat (caps : < Kcap.user; .. >) (p : proc) fd buf n =
  wstat caps p (Kchan.fdtochan p fd None) buf n

let sysremove (p : proc) name =
  let c = Kchan.namec_nomount p name in
  (Dev.find c.dev).Dev.remove c;
  0

let syschdir (p : proc) name =
  let c = Kchan.namec p name in
  if c.qid.typ <> Qt_dir then raise (Error enotdir);
  p.dot <- c;
  0

(*****************************************************************************)
(* The namespace *)
(*****************************************************************************)

let sysbind (p : proc) newname oldname flag =
  if flag land lnot 7 <> 0 || flag land 3 = 3 then raise (Error ebadarg);
  let newc = Kchan.namec p newname in
  let old = Kchan.namec_nomount p oldname in
  Kchan.bind p.pgrp newc old flag;
  0

(* mount (bindmount): the server on fd attached (devmnt), its root bound
 * at old; MCACHE (0x10) accepted, no cache here *)
let sysmount (p : proc) fd oldname flag aname =
  if flag land lnot 0x17 <> 0 || flag land 3 = 3 then raise (Error ebadarg);
  if p.pgrp.noattach then raise (Error enoattach);
  let c = Kchan.fdtochan p fd (Some Ordwr) in
  let root = Devmnt.attach c aname in
  let old = Kchan.namec_nomount p oldname in
  root.cname <- old.cname;
  Kchan.bind p.pgrp root old (flag land 7);
  root.devno

let sysunmount (caps : < Kcap.user; .. >) (p : proc) newaddr oldname =
  let old = Kchan.namec_nomount p oldname in
  let newc = if newaddr = 0 then None else Some (Kchan.namec p (user_string caps p newaddr maxpath)) in
  Kchan.unmount p.pgrp newc old;
  0
