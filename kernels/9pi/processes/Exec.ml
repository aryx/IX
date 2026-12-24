(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Exec.mli *)

open Types
open Errors

let pgsize = Mmu.pgsize
let round n a = (n + a - 1) land lnot (a - 1)

let utzero = 0x1000
(* The stack's top, under 1 GB: the user's page tables map the
 * addresses below it (TTBR0, lib_machine/pi1's Arch), and this kernel's
 * ints have 31 bits, 2^30 a negative one. A program's addresses are
 * free until a page is touched, so a mini-ml program's two halves (384
 * MB of its bss) leave room for its large blocks, tiny-machine's
 * memory of 256 MB among them (plan_tiny_under_mini.md).
 * old: 0x20000000, 512 MB *)
let ustktop = 0x3ff00000
let ustksize = 8 * 1024 * 1024
let tos_size = 72
let hdr_size = 32
let aout_magic = 0x647

(* the most the arguments may take (TSTKSIZ's pages) *)
let stack_pages = 64
let maxargs = stack_pages * pgsize

(* the Pi1's clock, as 9pi's Tos says it (cpu->cpuhz) *)
let cyclefreq = 700000000

let be32 s o =
  (Char.code s.[o] lsl 24) lor (Char.code s.[o + 1] lsl 16) lor (Char.code s.[o + 2] lsl 8) lor Char.code s.[o + 3]

(*****************************************************************************)
(* The file *)
(*****************************************************************************)

(* a "#!" line's words (shargs): the interpreter and its arguments *)
let shargs s =
  let s = String.sub s 2 (String.length s - 2) in
  let s = try String.sub s 0 (String.index s '\n') with Not_found -> raise (Error ebadexec) in
  List.filter (fun w -> w <> "") (String.split_on_char ' ' (String.map (fun c -> if c = '\t' then ' ' else c) s))

(* the program: its channel (opened), its header, the arguments (a
 * script's: the "#!" line's words, argv[0] the script's name, then its
 * path, then the caller's arguments but argv[0]) *)
let rec resolve p path args indir =
  let c = Kchan.namec p path in
  let c =
    Kchan.named path (fun () -> Kchan.kernel_open c (Kchan.mode_of_int 3)) in
  let hdr = (Dev.find c.dev).Dev.read c hdr_size 0 in
  if String.length hdr < 2 then raise (Error ebadexec)
  else if String.length hdr = hdr_size && be32 hdr 0 = aout_magic then c, hdr, args
  else if indir || hdr.[0] <> '#' || hdr.[1] <> '!' then raise (Error ebadexec)
  else begin
    Kchan.close c;
    match shargs hdr with
    | [] -> raise (Error ebadexec)
    | interp :: rest ->
        let args = match args with [] -> [] | _ :: tl -> tl in
        resolve p interp (Kchan.basename path :: rest @ (path :: args)) true
  end

(*****************************************************************************)
(* The stack *)
(*****************************************************************************)

(* [ssize] and the bytes of [USTKTOP-ssize-4, USTKTOP): argc, argv, the
 * strings, the Tos *)
let stack_image args pid =
  let nargs = List.length args in
  let nbytes = tos_size + List.fold_left (fun n a -> n + String.length a + 1) 0 args in
  let ssize = (4 * (nargs + 1)) + round nbytes 4 in
  let ssize = if (ssize + 4) land 7 <> 0 then ssize + 4 else ssize in
  let base = ustktop - ssize - 4 in
  let img = Bytes.make (ssize + 4) '\000' in
  let put addr s = Bytes.blit_string s 0 img (addr - base) (String.length s) in
  put base (Machine.le32 nargs);
  let rec strings i charp args =
    match args with
    | [] -> ()
    | a :: rest ->
        put (ustktop - ssize + (4 * i)) (Machine.le32 charp);
        put charp a;
        strings (i + 1) (charp + String.length a + 1) rest in
  strings 0 (ustktop - nbytes) args;
  (* the Tos: cyclefreq (a uvlong at 24), pid (52) *)
  let tos = ustktop - tos_size in
  put (tos + 24) (Machine.le32 cyclefreq);
  put (tos + 52) (Machine.le32 pid);
  ssize, Bytes.unsafe_to_string img

let set_tos_pid p = ignore (Mmu.write p.pgdir (ustktop - tos_size + 52) (Machine.le32 p.pid))

(*****************************************************************************)
(* Exec *)
(*****************************************************************************)

let exec (caps : < Kcap.user; .. >) p path args =
  let c, hdr, args = resolve p path args false in
  let text = be32 hdr 4 and data = be32 hdr 8 and bss = be32 hdr 12 and entry = be32 hdr 20 in
  if text >= ustktop - utzero || entry < utzero + hdr_size || entry >= utzero + hdr_size + text then begin
    Kchan.close c; raise (Error ebadexec)
  end;
  let t = round (utzero + hdr_size + text) pgsize in
  let d = round (t + data) pgsize and b = round (t + data + bss) pgsize in
  let ssize, stack = stack_image args p.pid in
  if ssize > maxargs then begin Kchan.close c; raise (Error enovmem) end;
  (* the new space: only the stack's pages the arguments are on; the
   * rest at their first touch (Fault) *)
  let pgdir = match Mmu.create () with Some d -> d | None -> Kchan.close c; raise (Error enovmem) in
  Kchan.incref c;
  let segs = [ Fault.text pgdir utzero t c (hdr_size + text);
               Fault.create Data t d (Some c) (hdr_size + text) data;
               Fault.create Bss d b None 0 0;
               Fault.create Stack (ustktop - ustksize) ustktop None 0 0 ] in
  let stk = List.nth segs 3 in
  (try
    let lo = ustktop - String.length stack in
    let rec pages va = if va < ustktop then begin Fault.page caps pgdir stk va; pages (va + pgsize) end in
    pages (lo land lnot (pgsize - 1));
    ignore (Mmu.write pgdir lo stack)
  with e -> Fault.release pgdir segs; raise e);
  (* committed: the old memory released, the close-on-exec files closed;
   * text and data read from the file (c, held by both) *)
  let old = p.pgdir and oldsegs = p.segs in
  p.pgdir <- pgdir;
  p.segs <- segs;
  p.text <- Kchan.basename path;
  (* hung (ctl's hang): stopped on its way back to user mode, before
   * the program's first instruction, for its debugger (Syscall.notify) *)
  if p.hang then begin p.hang <- false; p.procctl <- Pc_stop end;
  (* no handler, no note pending (sysexec's) *)
  p.notify <- 0;
  p.notified <- false;
  p.notes <- [];
  p.ureg <- 0;
  (* the arguments' first 128 bytes, NUL-separated (/proc/n/args) *)
  (* (only the arguments the 128 bytes need, by List.iter: List.map
   * over all of them, a frame each on the kernel's 16 KB stack, was a
   * kernel fault for an ls of 1,024 names, 2026-12-24)
   * old: let a = String.concat "" (List.map (fun a -> a ^ "\000") args) *)
  let b = Buffer.create 128 in
  List.iter (fun a ->
    if Buffer.length b < 128 then begin
      Buffer.add_string b a; Buffer.add_char b '\000' end) args;
  let a = Buffer.contents b in
  p.args <- (if String.length a > 128 then String.sub a 0 128 else a);
  p.setargs <- false;
  Array.iteri (fun fd o -> match o with
    | Some c when (match c.opened with Some m -> m.cexec | None -> false) -> p.fgrp.fds.(fd) <- None; Kchan.close c
    | _ -> ()) p.fgrp.fds;
  Machine.mmu_switch pgdir;
  Fault.release old oldsegs;
  Ureg.set Ureg.pc entry;
  Ureg.set Ureg.sp (ustktop - ssize - 4);
  ustktop - tos_size
