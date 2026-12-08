(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Disk.mli
 *)

exception Bad_sector of int

let slots : int = 8

(* For each slot: its sector (-1: none), whether it was written since it
 * was read, and when it was last used (by the clock below). *)
let sector_of : int array = Array.make slots (-1)
let dirty : bool array = Array.make slots false
let used : int array = Array.make slots 0

let clock : int ref = ref 0

(* The address of slot 0's buffer; slot i's follows at i sectors. *)
let buffers : int ref = ref 0

let init (_ : Cap.disk) (area : int) : unit = buffers := area

let buffer (i : int) : int = !buffers + (i * Device.sector_size)

let sectors (_ : Cap.disk) : int = Device.io Device.disk Device.sectors 0 0

let transfer (op : int) (s : int) (i : int) : unit =
  if Device.io Device.disk op s (buffer i) <> 0 then raise (Bad_sector s)

let flush (i : int) : unit =
  if dirty.(i) then begin
    transfer Device.write sector_of.(i) i;
    dirty.(i) <- false
  end

let rec find (s : int) (i : int) : int =
  if i = slots then -1 else if sector_of.(i) = s then i else find s (i + 1)

let rec oldest (i : int) (best : int) : int =
  if i = slots then best
  else oldest (i + 1) (if used.(i) < used.(best) then i else best)

(* The slot that holds the sector s, read into the least recently used
 * slot if no slot holds it. *)
let slot (s : int) : int =
  let i = find s 0 in
  let i =
    if i >= 0 then i
    else begin
      let j = oldest 1 0 in
      flush j;
      sector_of.(j) <- -1;
      transfer Device.read s j;
      sector_of.(j) <- s;
      j
    end
  in
  incr clock;
  used.(i) <- !clock;
  i

let get (_ : Cap.disk) (s : int) (into : bytes) : unit =
  let b = buffer (slot s) in
  for k = 0 to Device.sector_size - 1 do
    Bytes.set into k (Char.chr (Mem.peek_byte (b + k)))
  done

let put (_ : Cap.disk) (s : int) (from : bytes) : unit =
  let i = slot s in
  let b = buffer i in
  for k = 0 to Device.sector_size - 1 do
    Mem.poke_byte (b + k) (Char.code (Bytes.get from k))
  done;
  dirty.(i) <- true

let sync (_ : Cap.disk) : unit =
  for i = 0 to slots - 1 do flush i done
