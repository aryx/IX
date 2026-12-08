(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Kphys.mli *)

external usb_buffer : unit -> int = "usb_buffer"
external usb_buffer1 : unit -> int = "usb_buffer1"

(* an area's name, for the error, and its ranges [lo, hi): None for a
 * kind of memory at any address, the ranges asked for at the first
 * access (the buffers' addresses are lib_machine's, fixed once known) *)
type 'c area = {
  name : string;
  find : (unit -> (int * int) list) option;
  mutable ranges : (int * int) list option;
}

let any name = { name; find = None; ranges = None }
let at name f = { name; find = Some f; ranges = None }

let user_area : < Kcap.user; .. > area = any "user"
let image_area : < Kcap.image; .. > area = any "image"
(* the two DMA pages, a control block's and the sector's *)
let disk_area : < Kcap.disk; .. > area =
  at "disk" (fun () -> let p = Machine.dma_pages () in [ p, p + 8192 ])
(* the two pages of the transfers (usb.c's buffer and buffer1) *)
let usb_area : < Kcap.usb; .. > area =
  at "usb" (fun () ->
    let b = usb_buffer () and b1 = usb_buffer1 () in
    [ b, b + 4096; b1, b1 + 4096 ])
(* the framebuffer, said by Kdraw (screen()) *)
let screen_area : < Kcap.screen; .. > area = at "screen" (fun () -> [])

let screen (_ : < Kcap.screen; .. >) pa n =
  screen_area.ranges <- Some [ pa, pa + n ]

let check (a : 'c area) pa n =
  let ranges =
    match a.ranges, a.find with
    | Some r, _ -> Some r
    | None, None -> None
    | None, Some f -> let r = f () in a.ranges <- Some r; Some r in
  match ranges with
  | None -> ()
  | Some r ->
      (* (n <= hi - pa, not pa + n <= hi: a sum past 2^30 is negative) *)
      if not (List.exists (fun (lo, hi) -> pa >= lo && pa < hi && n <= hi - pa) r)
      then
        raise (Errors.Error
          (Printf.sprintf "%s: %d bytes at 0x%x not its" a.name n pa))

let read (_ : 'c) (a : 'c area) pa n = check a pa n; Machine.Phys.read pa n
let write (_ : 'c) (a : 'c area) pa s =
  check a pa (String.length s); Machine.Phys.write pa s
let write_sub (_ : 'c) (a : 'c area) pa s off n =
  check a pa n; Machine.Phys.write_sub pa s off n
let copy (_ : 'c) (a : 'c area) dst src n =
  check a dst n; check a src n; Machine.Phys.copy dst src n
let set16 (_ : 'c) (a : 'c area) pa v = check a pa 2; Machine.Phys.set16 pa v
let set32 (_ : 'c) (a : 'c area) pa v = check a pa 4; Machine.Phys.set32 pa v
let sync (_ : 'c) (a : 'c area) pa n = check a pa n; Machine.Phys.sync pa n
