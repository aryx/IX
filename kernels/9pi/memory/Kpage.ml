(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Kpage.mli *)

type 'c owner = unit
let fs : < Kcap.fs; .. > owner = ()
let sound : < Kcap.sound; .. > owner = ()

type t = { pa : int; mutable live : bool }

let alloc (_ : 'c) (_ : 'c owner) : t option =
  match Mmu.kalloc () with
  | Some pa -> Some { pa; live = true }
  | None -> None

(* a page freed is no right any more: it may be another's now *)
let free (p : t) = p.live <- false; Mmu.kfree p.pa

let pa (p : t) = p.pa

let check (p : t) off n =
  if not p.live || off < 0 || n < 0 || off > Mmu.pgsize || n > Mmu.pgsize - off
  then
    raise (Errors.Error (Printf.sprintf "page 0x%x: %d bytes at %d" p.pa n off))

let read (p : t) off n = check p off n; Machine.Phys.read (p.pa + off) n
let write (p : t) off s =
  check p off (String.length s); Machine.Phys.write (p.pa + off) s
let write_sub (p : t) off s from n =
  check p off n; Machine.Phys.write_sub (p.pa + off) s from n
let set32 (p : t) off v = check p off 4; Machine.Phys.set32 (p.pa + off) v
