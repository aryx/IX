(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Usermem.mli *)

open Types
open Errors

let errmax = 128
let maxpath = 1024

(* a process's bytes at an address validaddr made (Fault.uaddr#) *)
let read_at (p : proc) (a : Fault.uaddr) n =
  match Mmu.read p.pgdir (Fault.address a) n with
  | Some s -> s
  | None -> raise (Error ebadarg)
let write_at (p : proc) (a : Fault.uaddr) s =
  if not (Mmu.copyout p.pgdir (Fault.address a) s) then raise (Error ebadarg)

let user_read (caps : < Kcap.user; .. >) (p : proc) addr n =
  read_at p (Fault.validaddr caps p addr n) n

(* a page at a time, each faulted in when reached: max may be the
 * stack's 256 KB (exec's arguments), and only the pages up to the NUL
 * are touched
 * old: Fault.validaddr p addr max;
 *      match Mmu.read_string p.pgdir addr max with
 *      | Some s -> s | None -> raise (Error ebadarg) *)
(* opti: pieces of 128 bytes first, twice as long each time no NUL is
 * found, up to the page's end: a path of 40 bytes read the page's rest,
 * up to 4 KB copied and allocated at each open and stat (memmove and
 * the collector, 10% of the kernel's instructions in a walk,
 * plan_9pi_self_speed.md, 2026-12-24).
 * old: go a left with k = min left (the page's rest) *)
let user_string (caps : < Kcap.user; .. >) (p : proc) addr max =
  let b = Buffer.create 64 in
  let rec go a left piece =
    if left <= 0 then raise (Error ebadarg);
    let k = min piece (min left (Mmu.pgsize - (a land (Mmu.pgsize - 1)))) in
    let s = user_read caps p a k in
    try Buffer.add_string b (String.sub s 0 (String.index s '\000')); Buffer.contents b
    with Not_found -> Buffer.add_string b s; go (a + k) (left - k) (2 * piece) in
  go addr max 128

(* (a text refused: its pages are read only, and copyout writes only a
 * page the user may write) *)
let user_write (caps : < Kcap.user; .. >) (p : proc) addr s =
  write_at p (Fault.validaddr caps p addr (String.length s)) s

(* [user_room]: how many of [n] bytes at [addr] the process can be given
 * with no fault (a fault may give the kernel's lock up, Fault's fill
 * from the card), as Mmu.room() *)
let user_room (_ : < Kcap.user; .. >) (p : proc) addr n =
  Mmu.room p.pgdir addr n
let user_copy_phys (_ : < Kcap.user; .. >) (p : proc) addr pa n =
  if not (Mmu.copyout_phys p.pgdir addr pa n) then raise (Error ebadarg)

(* another process's memory, for its debugger (/proc/n/mem): its pages
 * made where they are not yet, read and written by their physical
 * addresses, so the text too (a breakpoint; the instructions' cache
 * kept right), the process's own copy first (Fault.own_text()) *)
let debug_page caps (p : proc) a =
  match Fault.segment p a with
  | None -> raise (Error ebadarg)
  | Some s ->
      let pg = a land lnot (Mmu.pgsize - 1) in
      if not (Mmu.mapped p.pgdir pg) then Fault.page caps p.pgdir s a;
      (match Mmu.lookup p.pgdir pg with Some page -> page.pa + (a - pg) | None -> raise (Error ebadarg))

let rec debug_read (caps : < Kcap.user; .. >) (p : proc) a n =
  if n <= 0 then ""
  else begin
    let m = min n (Mmu.pgsize - (a land (Mmu.pgsize - 1))) in
    let s = Kphys.read caps Kphys.user_area (debug_page caps p a) m in
    s ^ debug_read caps p (a + m) (n - m)
  end

let rec debug_write (caps : < Kcap.user; .. >) (p : proc) a s =
  let n = String.length s in
  if n > 0 then begin
    let m = min n (Mmu.pgsize - (a land (Mmu.pgsize - 1))) in
    Fault.own_text caps p a;
    let pa = debug_page caps p a in
    Kphys.write caps Kphys.user_area pa (String.sub s 0 m);
    Kphys.sync caps Kphys.user_area pa m;
    debug_write caps p (a + m) (String.sub s m (n - m))
  end

let user_snprint (caps : < Kcap.user; .. >) (p : proc) addr n s =
  let s = if String.length s >= n then String.sub s 0 (max 0 (n - 1)) else s in
  if n > 0 then user_write caps p addr (s ^ "\000");
  String.length s

let offset lo hi =
  if lo = -1 && hi = -1 then None
  else if hi < 0 then raise (Error enegoff)
  else if hi > 0 || lo < 0 then raise (Error ebadarg)
  else Some lo
