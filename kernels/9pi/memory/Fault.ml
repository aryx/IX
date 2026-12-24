(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Fault.mli *)

open Types
open Errors

let pgsize = Mmu.pgsize

let create kind base top image fstart flen =
  { kind = kind; base = base; top = top; image = image; fstart = fstart; flen = flen;
    pages = Hashtbl.create 16; sref = 1 }

let segment (p : proc) va = try Some (List.find (fun s -> va >= s.base && va < s.top) p.segs) with Not_found -> None

(* all of [n] bytes at [off] (fewer: the file's end) *)
let read_image c off n =
  let d = Dev.find c.dev in
  let b = Buffer.create n in
  let rec go () =
    if Buffer.length b < n then begin
      let s = d.Dev.read c (n - Buffer.length b) (off + Buffer.length b) in
      if s <> "" then begin Buffer.add_string b s; go () end
    end in
  go ();
  Buffer.contents b

(* opti: a program's text kept after its last process, for the next
 * exec of the same file (Plan 9's cached images, its imagereclaim's
 * other half). The segment itself is kept, by one more reference, and
 * an exec that finds it maps all its pages at once: none is read from
 * the file again, and none faults. m-IX built on the card runs ml 700
 * times, each one's text 400 pages read, copied and faulted in, a
 * third of the build's page faults; and under QEMU a page that held
 * code is slow to write again, and its code is translated again
 * (plan_9pi_self_speed.md).
 * By the file: its device's number, its qid's path and version (Kfs
 * counts a file's changes), the text's length. Kfs's files, and the
 * kernel's own in /boot (Devroot: rc, echo and bind, which never
 * change, were most of the texts' pages still read); not a
 * server's, which may give no version. All are let go when their pages are
 * more than text_max, 64 MB, and when no page is left (Mmu.on_empty).
 * A text's pages are mapped to be read only, and a debugger's
 * breakpoint goes to its process's own copy (own_text), so a kept
 * text stays the file's.
 * old: exec's Fault.create Text ..., a new segment each time *)
let texts : (string, segment) Hashtbl.t = Hashtbl.create 61
let text_max = 16384

let text_key (s : segment) =
  match s.kind, s.image with
  | Text, Some c when c.dev = 'x' || c.dev = '/' -> Printf.sprintf "%c %d %d %d %d" c.dev c.devno c.qid.path c.qid.vers s.flen
  | _ -> ""
let kept s = let k = text_key s in k <> "" && (try Hashtbl.find texts k == s with Not_found -> false)

let map pgdir pg pa = if not (Mmu.map pgdir pg pa) then raise (Error enovmem)

(* (1021 buckets, not a power of two: a key is a page's address, a multiple
 * of 4096, and hashes to itself, so with 1024 all were in bucket 0 until
 * the table grew at 2,048. Hashtbl.remove goes down a bucket by a call per
 * binding: about 1,000 shared pages took a process's kernel stack, and the
 * next one's, whose return then jumped anywhere: docs/plans/bugs/ix.md.
 * old: Hashtbl.create 1024) *)
let holders : (int, int) Hashtbl.t = Hashtbl.create 1021
let held pa = try Hashtbl.find holders pa with Not_found -> 1

(* a binding changed (Hashtbl.replace: ocaml-light's never grows the
 * table and goes down a bucket by a call per binding, and a table of
 * thousands of pages took a process's kernel stack, 16 KB, and the
 * next one's: docs/plans/bugs/ocaml_light.md) *)
let set (t : (int, int) Hashtbl.t) k v = Hashtbl.remove t k; Hashtbl.add t k v

(* SG_RONLY, segattach's attribute: the segment's pages mapped to be
 * read only, a write the program's trap *)
let sg_ronly = 0o40

(* (a data or bss page another holds too, since a fork: read only, a
 * write then the process's copy, Fault's copy on write. A text read
 * only, as Plan 9's: a write the program's trap, as a store through a
 * stray pointer. old: writable, but a kept one's, and a write to a
 * kept one's page made it writable, the same page: the code changed
 * for every process running the file, and for the next exec) *)
let map_seg pgdir s pg pa =
  match s.kind with
  | Attached a when a land sg_ronly <> 0 -> if not (Mmu.map_ro pgdir pg pa) then raise (Error enovmem)
  | Text -> if not (Mmu.map_ro pgdir pg pa) then raise (Error enovmem)
  | (Data | Bss) when held pa > 1 ->
      if not (Mmu.map_ro pgdir pg pa) then raise (Error enovmem)
  | _ -> map pgdir pg pa

(* A page for a process's fault. When none is left the process waits
 * for one, a tenth of a second at a time: another's exit gives its
 * pages back. Plan 9's newpage sleeps the same way (on palloc.r,
 * woken by a page's free; here the clock looks again, which needs no
 * wakeup in Mmu). A minute at most with no page given back by
 * anyone (Mmu.freed): every process may be waiting, and the one whose
 * minute ends first is refused as before, its pages then the others'.
 * While others give pages back it waits on: two mini-ld waited their
 * minute and were refused beside a build of games that went on for
 * ten (old: go (n - 1) whatever the others did). A note ends the wait
 * (Proc.tsleep raises it).
 * Seen in the whole build of ix on the card with four cores
 * (2026-11-18): four mini-ld at once, a copying collector's two
 * halves each, filled the Pi 2's 847 MB, and seven directories failed
 * with "virtual memory allocation failed"; one core never has two.
 * old: match Mmu.kalloc () with Some pa -> pa | None -> raise (Error enovmem) *)
let page_wait = 600
let page () =
  (* (the time slept counted: /dev/waits) *)
  let waited () =
    let t0 = Machine.timer_now () in
    Proc.tsleep 100;
    Proc.add_wait Proc.page_waited Proc.page_us ((Machine.timer_now () - t0) land 0x3fffffff) in
  let rec go n seen =
    match Mmu.kalloc () with
    | Some pa -> pa
    | None when !Mmu.freed <> seen -> waited (); go page_wait !Mmu.freed
    | None when n > 0 -> waited (); go (n - 1) seen
    | None -> raise (Error enovmem) in
  go page_wait !Mmu.freed

(* a page of s made: zeroed, or read from the image; recorded, mapped
 * (the time to get a zeroed one counted: /dev/lockstat's "in zeroing",
 * of the faults' and the calls' time) *)
let zeroing_part = Proc.part "zeroing"
let make caps pgdir s pg =
  (* the image read first: a read may sleep, another sharer make it *)
  let data = match s.image with
    | Some c when pg - s.base < s.flen -> Some (read_image c (s.fstart + pg - s.base) (min pgsize (s.flen - (pg - s.base))))
    | _ -> None in
  if not (Hashtbl.mem s.pages pg) then begin
    let t0 = Machine.timer_now () in
    let pa = page () in
    if data = None then Proc.part_add zeroing_part ((Machine.timer_now () - t0) land 0x3fffffff);
    (* (made by a sharer while this one waited for a page: given back) *)
    if Hashtbl.mem s.pages pg then Mmu.kfree pa
    else begin
      (match data with
       | Some d -> Kphys.write caps Kphys.user_area pa d
       | None -> ());
      Hashtbl.add s.pages pg pa
    end
  end;
  map_seg pgdir s pg (Hashtbl.find s.pages pg)

let fill caps pgdir s pg =
  match s.kind with
  | Physical pa -> map pgdir pg (pa + (pg - s.base))
  | _ ->
      (try map_seg pgdir s pg (Hashtbl.find s.pages pg)
       with Not_found -> make caps pgdir s pg)

(* opti: fault-around (Linux's fault_around_bytes, which maps a file's
 * pages already in its cache; here a heap's zeros). A zero fault of the
 * bss whose page below is the segment's already, a program walking up
 * its heap, makes the pages after it too, up to [around] in all: a
 * fault costs 70 µs under QEMU, the zeroing 19 of them (make self,
 * 2026-11-27: 9.3 million zero faults, 658 s of the lock), and a
 * copying collector's halves are walked up again after each segfree
 * (mini-ml's GIVEBACK: mini-ld's were half of those faults). Only the
 * walk up: a page made and never touched costs a fork its copy (dup),
 * and rc forks the most. Pages from the free list alone, while more
 * than [around_spare] are left: never a wait for one, nor the kept
 * texts given back (Mmu.on_empty). around = 1: none.
 * old: each page its own fault *)
let around = 16
let around_spare = 2048
let fill_around pgdir s pg =
  if around > 1 && s.kind = Bss && Hashtbl.mem s.pages (pg - pgsize) then begin
    let rec go q n =
      if n > 0 && q < s.top && Mmu.nfree () > around_spare
         && not (Hashtbl.mem s.pages q) then
        match Mmu.kalloc () with
        | Some pa ->
            Hashtbl.add s.pages q pa; map pgdir q pa; go (q + pgsize) (n - 1)
        | None -> () in
    go (pg + pgsize) (around - 1)
  end

(* Copy on write (Plan 9's fork and fixfault): a fork gives the child
 * the data and bss pages of its parent, mapped to be read only in
 * both, and a page is copied when one of them writes it. How many
 * segments hold a physical page, when more than one; the others hold
 * theirs alone. A segment that several processes share (RFMEM) holds
 * only pages of its own (dup), so that a copy is seen by all who share
 * it. The stack is copied at the fork as before: the kernel writes the
 * child's in it (its pid, Sysproc).
 * What it saves: every Playground program forks four helpers at its
 * start (Plan9_loop: the keys, the mouse, the clock, the keys held),
 * and each had a copy of all the parent had touched, 20 MB for
 * mini-page. `page /lib/pdf/tex.pdf` under QEMU, the user's pages in
 * use (/dev/swap): 43,691 (170 MB of the Pi1's 352) before, 28,327
 * (110 MB) after (2026-10-22). Before it, troff.pdf's start failed at
 * a fork, and a zoom ended mini-page, or rio, the next to ask. *)
(* one holder less: the page freed by its last *)
let let_go pa =
  match held pa with
  | 1 -> Mmu.kfree pa
  | 2 -> Hashtbl.remove holders pa
  | n -> set holders pa (n - 1)

let shareable s = s.kind = Data || s.kind = Bss

(* segidle's ranges: pages a process says it does not need for now
 * (mini-ml's collector's emptied half), kept mapped, taken back only
 * when no page is left (idle_take, below) *)
type idle_range = { ip : proc; iseg : segment; ilo : int; ihi : int }
let idle : idle_range list ref = ref []

let release pgdir segs =
  List.iter (fun s ->
    s.sref <- s.sref - 1;
    if s.sref = 0 then begin
      if !idle <> [] then idle := List.filter (fun r -> r.iseg != s) !idle;
      Hashtbl.iter (fun _ pa -> let_go pa) s.pages;
      Hashtbl.clear s.pages;
      match s.image with Some c -> Kchan.close c | None -> ()
    end) segs;
  if pgdir <> 0 then Mmu.free_tables pgdir

(* a kept text out of the cache: the cache's reference given back *)
let unkeep s =
  if kept s then begin
    Hashtbl.remove texts (text_key s);
    release 0 [ s ]
  end

let unkeep_all () = List.iter unkeep (Hashtbl.fold (fun _ s l -> s :: l) texts [])

(* the page at pg of s made the segment's own, mapped to be written:
 * copied if another holds it too *)
let own caps pgdir s pg =
  let pa = Hashtbl.find s.pages pg in
  let pa =
    if held pa = 1 then pa
    else begin
      let npa = match Mmu.kalloc () with Some x -> x | None -> raise (Error enovmem) in
      Kphys.copy caps Kphys.user_area npa pa pgsize;
      let_go pa;
      set s.pages pg npa;
      npa
    end in
  map pgdir pg pa

(* a page mapped to be read only, of a segment that may share it *)
let shared pgdir s pg =
  shareable s && (match Mmu.lookup pgdir pg with Some page -> page.perm = Page.User_ro | None -> false)

let fault caps (p : proc) va =
  match segment p va with
  | None -> false
  | Some s ->
      let pg = va land lnot (pgsize - 1) in
      (* a mapped page's fault is its rights': a write to a page shared
       * since a fork, or the program's error *)
      if shared p.pgdir s pg then begin
        Proc.reaccount p Proc.a_fault_copy;
        own caps p.pgdir s pg; Machine.mmu_switch p.pgdir; true end
      (* (a text's page written: the program's trap, as any page whose
       * rights refuse the access. old: the text no longer kept, and
       * its page mapped to be written, counted as fault-text) *)
      else if Mmu.mapped p.pgdir pg then false
      else begin
        (* (/dev/lockstat: a page there, mapped; or one made, read from
         * the image or zeroed: make's) *)
        let read = match s.image with Some _ -> pg - s.base < s.flen | None -> false in
        let zero = not read && not (Hashtbl.mem s.pages pg) in
        Proc.reaccount p (if Hashtbl.mem s.pages pg then Proc.a_fault_map
                          else if read then Proc.a_fault_read else Proc.a_fault_zero);
        fill caps p.pgdir s pg;
        if zero then fill_around p.pgdir s pg;
        true end

(* (a page shared since a fork is made the process's own here, though
 * the call may only read it: the kernel then writes a user's page
 * through its physical address, and a semaphore's address is its
 * page's) *)
type uaddr = int
let address (a : uaddr) : int = a

let validaddr caps (p : proc) addr len : uaddr =
  let owned = ref false in
  let rec go pg =
    if pg < addr + len then begin
      (* opti: the page's table entry looked up once, for both
       * questions, shared and mapped: a walk of the tables each, and
       * a call's buffer is looked at again when it is read or written.
       * rio and cameltry's still title under mini-qemu (the page's
       * kernel, 20 s of the board's at ips=200): 3.2% fewer
       * instructions, 375 million where 388.
       * old: if shared p.pgdir s pg then (own) else if not
       * (Mmu.mapped p.pgdir pg) then (fill, then the same) *)
      (match segment p pg with
       | Some s ->
           (match Mmu.lookup p.pgdir pg with
            | Some page ->
                if page.perm = Page.User_ro && shareable s then begin own caps p.pgdir s pg; owned := true end
            | None ->
                fill caps p.pgdir s pg;
                (* (a fork's child's page, not mapped until now) *)
                if shared p.pgdir s pg then begin own caps p.pgdir s pg; owned := true end)
       | None -> ());
      go (pg + pgsize)
    end in
  if len > 0 then go (addr land lnot (pgsize - 1));
  if !owned then Machine.mmu_switch p.pgdir;
  addr

let page caps pgdir s va = fill caps pgdir s (va land lnot (pgsize - 1))

(* exec's text: the kept one of this file, all its pages mapped, or a
 * new one, kept from now on. c is the caller's reference to the file,
 * the segment's when it is new, closed when it is not. *)
let text pgdir base top (c : chan) flen =
  let s = create Text base top (Some c) 0 flen in
  let k = text_key s in
  match (if k = "" then None else try Some (Hashtbl.find texts k) with Not_found -> None) with
  | Some t when t.base = base && t.top = top ->
      t.sref <- t.sref + 1;
      (try Hashtbl.iter (fun pg pa -> if not (Mmu.map_ro pgdir pg pa) then raise (Error enovmem)) t.pages
       with e -> t.sref <- t.sref - 1; raise e);
      Kchan.close c;
      t
  | _ ->
      if k <> "" then begin
        if Hashtbl.fold (fun _ t n -> n + Hashtbl.length t.pages) texts 0 > text_max then unkeep_all ();
        (* (one of the same file at another address: not met, let go) *)
        (try unkeep (Hashtbl.find texts k) with Not_found -> ());
        Hashtbl.add texts k s;
        s.sref <- 2
      end;
      s

(* (and what was hooked before: Kfs's cache gives back some too.
 * old: Mmu.on_empty := unkeep_all) *)
let () = let next = !Mmu.on_empty in Mmu.on_empty := (fun () -> unkeep_all (); next ())

(* opti: the child's pages not mapped by the fork, but at its faults
 * (Plan 9's dupseg copies the segment's table, the child's MMU filled
 * by its faults). A fork's child mostly execs at once: rc's forks, 517
 * of self-quick's 659, had some 660 pages each, the text's mapped one
 * by one, 5.0 s of Rfork's 8.7 (2026-11-30). The parent's data and
 * bss pages are still made read only, for the copy on write; the
 * child's faults then (fault-map) 47,062 in self-quick,
 * 3.9 s, Rfork's 8.7 s now 3.0. A fault mapping the pages of the same
 * 16 the segment has, tried: 13,650 faults but 6.6 s, the neighbours
 * mostly not touched. old: every page mapped in the child,
 * lazy_child = false *)
let lazy_child = true

let dup caps s from pgdir share =
  if share then begin
    (* (its pages made its own first: one copied later would be the
     * copier's only) *)
    if shareable s then begin
      let pgs = Hashtbl.fold (fun pg _ acc -> pg :: acc) s.pages [] in
      List.iter (fun pg ->
          if held (Hashtbl.find s.pages pg) > 1 then own caps from s pg) pgs
    end;
    s.sref <- s.sref + 1;
    if not lazy_child then Hashtbl.iter (fun pg pa -> map_seg pgdir s pg pa) s.pages;
    s
  end else if shareable s && s.sref = 1 then begin
    (match s.image with Some c -> Kchan.incref c | None -> ());
    let n = create s.kind s.base s.top s.image s.fstart s.flen in
    (try
       Hashtbl.iter (fun pg pa ->
         set holders pa (held pa + 1);
         Hashtbl.add n.pages pg pa;
         let mapped = lazy_child || Mmu.map_ro pgdir pg pa in
         if not (Mmu.map_ro from pg pa && mapped) then
           raise (Error enovmem)) s.pages
     with e -> release 0 [ n ]; raise e);
    n
  end else begin
    (match s.image with Some c -> Kchan.incref c | None -> ());
    let n = create s.kind s.base s.top s.image s.fstart s.flen in
    Hashtbl.iter (fun pg pa ->
      let npa = match Mmu.kalloc () with Some x -> x | None -> raise (Error enovmem) in
      Kphys.copy caps Kphys.user_area npa pa pgsize;
      Hashtbl.add n.pages pg npa;
      map_seg pgdir n pg npa) s.pages;
    n
  end

(* Plan 9's txt2data, for a debugger's write: p's text made its own, a
 * copy, when another process or the kept texts hold it too, so that a
 * breakpoint is in p's code alone. The kept one stays, the file's
 * text, for the next exec. *)
let own_text caps (p : proc) va =
  match segment p va with
  | Some s when s.kind = Text && s.sref > 1 ->
      let n = dup caps s p.pgdir p.pgdir false in
      p.segs <- List.map (fun x -> if x == s then n else x) p.segs;
      release 0 [ s ];
      (* (p, the debugged process, is stopped, its TLB flushed when
       * it runs again: switching to its table here ran the debugger's
       * own code in p's, a fault) *)
      if p == Proc.myproc () then Machine.mmu_switch p.pgdir
  | _ -> ()

let flush (p : proc) = Machine.mmu_switch p.pgdir

let release_exiting (p : proc) =
  Machine.mmu_switch 0;
  release p.pgdir p.segs

let shrink (p : proc) s newtop =
  if s.sref > 1 then raise (Error einuse);
  let gone = ref [] in
  Hashtbl.iter (fun pg pa -> if pg >= newtop then gone := (pg, pa) :: !gone) s.pages;
  List.iter (fun (pg, pa) -> Hashtbl.remove s.pages pg; Mmu.unmap p.pgdir pg; let_go pa) !gone;
  (* the TLB flushed *)
  Machine.mmu_switch p.pgdir

(* segdetach: the segment out of the process, its pages out of its
 * table, freed by the segment's last process *)
let detach (p : proc) s =
  Hashtbl.iter (fun pg _ -> Mmu.unmap p.pgdir pg) s.pages;
  (* (a physical one's pages are in no table: all of its range) *)
  (match s.kind with
   | Physical _ ->
       let rec go pg =
         if pg < s.top then begin
           if Mmu.mapped p.pgdir pg then Mmu.unmap p.pgdir pg;
           go (pg + pgsize)
         end in
       go s.base
   | _ -> ());
  p.segs <- List.filter (fun x -> x != s) p.segs;
  release 0 [ s ];
  Machine.mmu_switch p.pgdir

(* segfree: the pages wholly in [lo, hi) freed, zeros at their next
 * touch (Error einuse when shared) *)
let free_range (p : proc) s lo hi =
  if s.sref > 1 then raise (Error einuse);
  (match s.kind with Physical _ -> raise (Error ebadarg) | _ -> ());
  let gone = ref [] in
  Hashtbl.iter (fun pg pa -> if pg >= lo && pg + pgsize <= hi then gone := (pg, pa) :: !gone) s.pages;
  List.iter (fun (pg, pa) -> Hashtbl.remove s.pages pg; Mmu.unmap p.pgdir pg; let_go pa) !gone;
  Machine.mmu_switch p.pgdir

(* segidle (ix's; Linux's madvise MADV_FREE, FreeBSD's MADV_FREE): the
 * pages wholly in [lo, hi) not needed for now, their bytes no longer
 * the process's concern; or ([on] false) needed again. Idle pages stay
 * mapped, and when the process needs them again it has them as they
 * were, without a fault: mini-ml's collector gives so the half it has
 * just emptied, and takes it back before the next collection copies
 * into it (gc.c's major). With segfree, the half's pages were taken
 * at once and each came back as a zero fault: mini-ld's, 872,000
 * faults and 344 segfrees, 140 s of the kernel's lock in make self
 * (plan_9pi_self_speed.md, 2026-12-23); with segidle, the lock held
 * 4.8% less (gc.c's major). A page is taken back only when no page is
 * left (idle_take), and is then a zero at its touch.
 * The process says it needs a range again before it touches it: until
 * then a page taken may be another's. *)
let set_idle (p : proc) s lo hi on =
  if s.sref > 1 then raise (Error einuse);
  (match s.kind with Physical _ | Text -> raise (Error ebadarg) | _ -> ());
  idle := List.filter (fun r -> r.iseg != s || r.ihi <= lo || r.ilo >= hi) !idle;
  if on && lo < hi then idle := { ip = p; iseg = s; ilo = lo; ihi = hi } :: !idle

(* when no page is left (Mmu.on_empty): an idle range's pages given
 * back, of a process that runs on no core (a core leaves a process
 * with the TLB emptied: Proc's scheduler, mmu_switch 0; one that runs
 * may still have the pages in its TLB). false: none to take. (Each
 * range taken counted, its pages as the "ms": /dev/lockstat's "in idle
 * taken") *)
let idle_part = Proc.part "idle taken"
let idle_take () =
  let rec go l kept =
    match l with
    | [] -> false
    | r :: rest when r.ip.state <> Running && r.iseg.sref = 1 ->
        idle := List.rev_append kept rest;
        let gone = ref [] in
        Hashtbl.iter (fun pg pa -> if pg >= r.ilo && pg < r.ihi then gone := (pg, pa) :: !gone) r.iseg.pages;
        List.iter (fun (pg, pa) -> Hashtbl.remove r.iseg.pages pg; Mmu.unmap r.ip.pgdir pg; let_go pa) !gone;
        Proc.part_add idle_part (List.length !gone * 1000);
        true
    | r :: rest -> go rest (r :: kept) in
  go !idle []
(* (hooked before the texts' and Kfs's, so asked first: an idle page is
 * nobody's need, a kept text's and a cached piece are reads saved) *)
let () = let next = !Mmu.on_empty in Mmu.on_empty := (fun () -> if not (idle_take ()) then next ())

(* segflush: the bytes of [va, va+len) the process wrote, through to
 * the memory and out of the instructions' cache, page by page (a page
 * not touched yet has nothing to tell); Error ebadarg outside the
 * process's segments *)
let sync caps (p : proc) va len =
  let rec go a =
    if a < va + len then begin
      let pg = a land lnot (pgsize - 1) in
      let n = min (pg + pgsize) (va + len) - a in
      (match segment p a with
       | Some s -> (try Kphys.sync caps Kphys.user_area (Hashtbl.find s.pages pg + (a - pg)) n
            with Not_found -> ())
       | None -> raise (Error ebadarg));
      go (pg + pgsize)
    end in
  go va
