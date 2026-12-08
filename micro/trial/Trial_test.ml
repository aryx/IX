(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * Stage 1's trial, run on the host: the collector keeps what is
 * reachable and frees the rest, its mark stack overflowing; the disk's
 * cache reads a sector once and writes it back on sync; the commands
 * open, search and store a text. Prints a line per check; exits 1 if
 * one fails.
 *)

let failed : bool ref = ref false

let check (label : string) (ok : bool) : unit =
  print_string ((if ok then "ok    " else "FAIL  ") ^ label ^ "\n");
  if not ok then failed := true

(*****************************************************************************)
(* The collector *)
(*****************************************************************************)

(* The memory, for these tests: a root's slot, the mark stack (four
 * entries, so that it overflows), the heap, then the disk's buffers. *)
let root : int = 256
let heap_lo : int = 4096
let heap_hi : int = 32768
let heap_words : int = (heap_hi - heap_lo) / 4

let int_value (n : int) : int = (2 * n) + 1
let nil : int = int_value 0

(* cons hd tl, with garbage of three fields allocated before it, so that
 * the collector has something to free. *)
let cons (hd : int) (tl : int) : int =
  ignore (Heap.alloc 3 0);
  let v = Heap.alloc 2 0 in
  Mem.poke v (int_value hd);
  Mem.poke (v + 4) tl;
  v

let rec sum (l : int) : int =
  if l = nil then 0 else ((Mem.peek l - 1) / 2) + sum (Mem.peek (l + 4))

let test_heap () : unit =
  Heap.init heap_lo heap_hi 512 528 Mem.size;
  Heap.add_root root;
  Mem.poke root nil;
  (* a list of 300 cells, kept by the root while it is built *)
  for i = 1 to 300 do Mem.poke root (cons i (Mem.peek root)) done;
  Heap.collect ();
  check "the collector keeps a list of 300 cells that the root reaches"
    (sum (Mem.peek root) = 45150);
  check "the collector frees the garbage between the cells"
    (Heap.free_words () = heap_words - (300 * 3));
  (* ten lists of five cells in one block: ten pushes, four places *)
  let wide = Heap.alloc 10 0 in
  Mem.poke root wide;
  for i = 0 to 9 do
    let l = ref nil in
    for k = 1 to 5 do l := cons k !l done;
    Mem.poke (wide + (4 * i)) !l
  done;
  (* a string whose bytes look like the address of a block *)
  let s = Heap.alloc 1 Heap.no_scan in
  Mem.poke s (Heap.alloc 1 0);
  Heap.collect ();
  let total = ref 0 in
  for i = 0 to 9 do total := !total + sum (Mem.peek (wide + (4 * i))) done;
  check "the collector keeps all of a block wider than its mark stack"
    (!total = 150);
  check "the collector frees what only a string's bytes point to"
    (Heap.free_words () = heap_words - 11 - (50 * 3));
  Mem.poke root nil;
  Heap.collect ();
  check "the collector frees everything once the root is gone, one block"
    (Heap.free_words () = heap_words);
  check "an allocation bigger than the heap raises Heap.Full"
    (try ignore (Heap.alloc heap_words 0); false with Heap.Full -> true)

(*****************************************************************************)
(* The disk *)
(*****************************************************************************)

let test_disk () : unit =
  let (d, _) = Cap.boot () in
  Disk.init d 40960;
  let b = Bytes.make Device.sector_size ' ' in
  for s = 0 to 11 do
    for k = 0 to Device.sector_size - 1 do
      Bytes.set b k (Char.chr (65 + s))
    done;
    Disk.put d s b
  done;
  Disk.sync d;
  let ok = ref true in
  for s = 0 to 11 do
    Disk.get d s b;
    let c = Char.chr (65 + s) in
    if Bytes.get b 0 <> c || Bytes.get b 511 <> c
    then ok := false
  done;
  check "the disk gives back the twelve sectors written through its cache"
    !ok;
  let before = !Device.transfers in
  Disk.get d 11 b;
  Disk.get d 11 b;
  check "the disk reads a sector in its cache without the device"
    (!Device.transfers = before);
  check "the disk refuses a sector past its end"
    (try Disk.get d 64 b; false with Disk.Bad_sector 64 -> true)

(*****************************************************************************)
(* The commands *)
(*****************************************************************************)

let test_edit () : unit =
  let (disk, screen) = Cap.boot () in
  let env : Env.t = { disk; screen } in
  ignore (Files.store env.disk "notes" "hello world, hello u-IX");
  Edit.open_ env "notes";
  check "Edit.search finds a word from the caret"
    (Edit.search env "hello" = Some 0);
  check "Edit.search goes on after the last match"
    (Edit.search env "hello" = Some 13);
  check "Edit.search says None for a word not there"
    (Edit.search env "zzz" = None);
  check "Edit.store writes the text back" (Edit.store env = 23);
  check "Edit.open_ of a file not there raises Not_found"
    (try Edit.open_ env "none"; false with Not_found -> true)

let () =
  test_heap ();
  test_disk ();
  test_edit ();
  if !failed then exit 1
