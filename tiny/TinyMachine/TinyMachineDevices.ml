(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyMachineDevices.mli *)

(*****************************************************************************)
(* The registers of control, and the traps *)
(*****************************************************************************)

let status = 0 and epc = 1 and cause = 2 and tval = 3 and tvec = 4
and time = 5 and timecmp = 6 and base = 7 and bound = 8
(* v6's (plan_tiny_os.md): the core's number, the interrupts pending
 * and enabled (a bit per source), the pages' root, and a word for the
 * kernel (the trap frame's address while in user mode, 0 in the
 * kernel: RISC-V's sscratch) *)
and core_csr = 9 and ip = 10 and ie_csr = 11
and satp = 12   (* scratch, 13, only read and written *)
(* The machine's speed in instructions per second, so that a kernel can
 * turn its time, which counts instructions, into seconds. *)
and rate_csr = 14
(* the number of cores (-cores n), which a kernel reads at its boot *)
and cores_csr = 15
(* the text's window, with split (below) *)
and tbase_csr = 16 and tbound_csr = 17
let csr_names = TinyLibMachine.csr_names
let read_only k =
  k = time || k = core_csr || k = ip || k = rate_csr || k = cores_csr

(* status: the mode, the interrupts' bit, and the two as they were
 * before the trap *)
let supervisor_bit = 1 and ie = 2 and ps = 4 and pie = 8
(* t6's (plan_tiny_os.md): the window relocates, as the 360's and the
 * PDP-10's did: a user address a is base + a, below bound, a size.
 * Kept through traps and eret, as it is the kernel's choice *)
let relocate = 16
(* Segments (plan_tiny_memory.md), with relocate: the window split in
 * two, as the PDP-11/45's text and data. A user address below tbound
 * is the text's, tbase + a, fetched or loaded, a store a fault; one at
 * or above it the data's, base + (a - tbound), below bound. So a
 * program's text, linked at 0, can be one copy for all its runs *)
let split = 32

(* an interrupt's cause is 4, its sources in tval: the bits of ip and
 * ie, the timer's the first (v0's only one) *)
let c_sys = 1 and c_illegal = 2 and c_fault = 3 and c_intr = 4
let i_timer = 1 and i_console = 2 and i_disk = 4 and i_mouse = 8
and i_net = 16 and i_ipi = 32

(* the devices, at the top of memory, reached from anywhere by a
 * negative offset from r0: the console's output -16(r0), the halt
 * -12(r0); v6's in the 32 bytes below the top, the network's in the
 * 16 below those, the speaker's word below them, the date's, the
 * seed's, the cores' interrupt's, the second disk's 16 bytes, and
 * micro-cpu's 32 *)
(* 256 MB, for t-IX's self build with tiny-build -j 4 on four cores
 * (plan_tiny_multicore.md). tiny-kernel keeps the first 32 MB, and
 * each process gets a partition of what its texe's header asks for:
 * tiny-ml 32 MB, tiny-lk 64, tiny-build 16, most programs 1. A build
 * on one core holds about 85 MB of partitions and fits in 128 MB of
 * memory, but four tiny-ml compilers at once, 128 MB alone, do not.
 * The partitions are asked for, not touched: a host gives the pages
 * that tiny-kernel writes (on mini-9pi, a Bigarray's data in a
 * process's 1 GB of addresses, plan_tiny_under_mini.md). *)
let memsize = 1 lsl 28
let console = memsize - 16 and halt = memsize - 12 and devices = memsize - 112
let console_in = memsize - 8
let ndisks = 2
let disk_base n = if n = 0 then memsize - 32 else memsize - 80
(* the disk whose register w is, and which of its four *)
let disk_at w =
  let rec go n =
    if n >= ndisks then None
    else
      let b = disk_base n in
      if w >= b && w < b + 16 then Some (n, (w - b) / 4) else go (n + 1) in
  go 0
let mouse_dev = memsize - 4
let net_addr = memsize - 48 and net_len = memsize - 44
and net_cmd = memsize - 40 and net_status = memsize - 36
let speaker_dev = memsize - 52
(* the date at the boot, read at -56(r0): seconds since 2000-01-01 UTC
 * (an ML integer of 31 bits holds them until 2034, where 1970's would
 * not fit), the host's clock or -date's, so a run is the same each time
 * when asked; the kernel counts on from it by its ticks. The web page
 * leaves it at 0. *)
let date_dev = memsize - 56
let date = ref 0
(* a seed, read at -60(r0), for the programs' first random numbers
 * (tetris's pieces): tiny-machine's -seed, so that a run is the same
 * however long the boot took; 0, the default, says none, and the
 * kernel gives its clock instead. *)
let seed_dev = memsize - 60
let seed = ref 0
(* The cores (plan_tiny_multicore.md). All start at 0, and a kernel
 * parks them by their number (the register core), as RISC-V's cores all
 * start at the reset's address. Another core than 0 reaching a device
 * faults, but for -64(r0), the interrupt between cores. Storing k there
 * raises core k's (i_ipi); reading it returns the senders since the
 * last read, a bit each (1 lsl the sender's number), and clears them.
 * So a core knows whose mailbox to look at, and what it reads there was
 * written before the interrupt (an Atomic orders the memory between
 * domains). *)
let cores = ref 1
let ipi_dev = memsize - 64
(* micro-cpu, u-IX's machine, run by this one for tiny-kernel's
 * microcpu call (plan_nested_emulators_speed.md, step 3), as a CPU
 * runs its guest for KVM_RUN: eight words, pc, sp, fp, the stack's
 * limit, the memory's address and size (micro-machine's memory, a
 * string in its process), the most instructions to run, then the
 * command; storing 1 there runs it, up to an instruction it leaves to
 * micro-machine (a device's call, one that faults), and sets the first
 * three words and the count to where it stopped; read, it says whether
 * this machine has one (0: its interpreter alone). The instructions
 * run count as the machine's own, its time moved by them. *)
let micro_dev = memsize - 112
let micro_words = Array.make 8 0
let microcpu : (TinyMachineCPU.memory -> int array -> unit) option ref =
  ref None
(* The screen, below the devices, in a megabyte no kernel's image
 * reaches. 1024 by 768, Plan 9's: 640 by 480 at three times in the
 * host's window was coarse beside mini-9pi's text at two. *)
let screen = 0xf00000 and width = 1024 and height = 768

exception Trap of int * int                (* cause, tval *)

exception Halt of int

(*****************************************************************************)
(* The devices (v6's): the console's input, a disk *)
(*****************************************************************************)

type console = [%mli]

(* bytes typed: after those not yet read *)
let console_type k s =
  k.queue <- String.sub k.queue k.next (String.length k.queue - k.next) ^ s;
  k.next <- 0

(* (-2 and -1: the words 0xfffffffe and 0xffffffff, as an int of any
 * width gives them) *)
let console_read k =
  if k.next < String.length k.queue then
    (k.next <- k.next + 1; Char.code k.queue.[k.next - 1])
  else if k.eof then (k.eof_read <- true; -2) else -1

let console_waiting k =
  k.next < String.length k.queue || (k.eof && not k.eof_read)

(* A disk: an image file (-d; a second -d, the second disk), in blocks
 * of 1 KB, its registers the first's from -32(r0), the second's from
 * -80(r0). For the first: the kernel writes a
 * block's number at -32(r0), a physical address at -28(r0), then the
 * command at -24(r0), 1 to read the block into memory, 2 to write it
 * from memory; the transfer is done at once, and the disk's interrupt
 * waits until the kernel writes -20(r0) (which reads 1 while it does).
 * -32(r0) read is the disk's size, in blocks (0: no disk). [wrote] is
 * told of each block written (tiny-machine writes it to the file then:
 * a machine that ends without its halt leaves the disk as the kernel
 * last wrote it, as a crash does). *)
let bsize = 1024

type disk = [%mli]

let disk_command d (m : TinyMachineCPU.machine) cmd =
  let off = d.block * bsize in
  if d.block < 0 || d.block >= Bigarray.Array1.dim d.image / bsize
     || d.addr < 0 || d.addr > memsize - bsize
  then
    TinyMachineCPU.error
      "disk: block %d, address 0x%x: out of the image or the memory"
      d.block d.addr;
  d.needs d.block;
  (match cmd with
   | 1 -> TinyMachineCPU.blit d.image off m.mem d.addr bsize
   | 2 -> TinyMachineCPU.blit m.mem d.addr d.image off bsize; d.wrote d.block
   | _ -> TinyMachineCPU.error "disk: command %d" cmd);
  d.done_ <- true

(*****************************************************************************)
(* The network (plan_tiny_network.md) *)
(*****************************************************************************)

(* A wire with two ends, this machine at one: a packet is some bytes,
 * [packet_max] at most, sent whole and received whole. The kernel
 * writes a physical address at -48(r0) and a length at -44(r0), then
 * the command at -40(r0): 1 sends the bytes there (the host's [send]
 * has them at once), 2 takes the packet that waits to there (its
 * length, read at -44(r0) before, 0 when none waits; no more than the
 * length written is copied). The network's interrupt waits while a
 * packet does. -36(r0) reads 1 when there is a wire, 0 without one:
 * a send is then lost and nothing ever comes.
 *
 * What is at the other end is the host's. It gives a packet by
 * [net_give], to arrive so many instructions from now: [flying] has
 * those on their way, by their time, and [tick] lands them. So the
 * time of the network is the machine's too, and a run with it is the
 * same every time. No more than [queue_max] wait: the next is lost,
 * as a real card's when its kernel is slow.
 *
 * An empty packet is no packet (one sent is not, one given does not
 * reach the kernel): given, it comes back to [send] at its time. That
 * is the other end's clock, in the machine's time as the rest. *)
let packet_max = 2048 and queue_max = 64

type net = {
  wired : bool; mutable naddr : int; mutable nlen : int;
  mutable waiting : string list;                 (* landed, the first first *)
  (* each with its time, the nearest first *)
  mutable flying : (int * string) list;
}

let net_command n (m : TinyMachineCPU.machine) send cmd =
  let room len =
    if n.naddr < 0 || len < 0 || len > packet_max
       || n.naddr > memsize - len
    then
      TinyMachineCPU.error
        "network: %d bytes at 0x%x: too long or out of the memory"
        len n.naddr in
  match cmd with
  | 1 ->
      room n.nlen;
      if n.wired && n.nlen > 0 then
        send (TinyMachineCPU.sub_string m.mem n.naddr n.nlen)
  | 2 ->
      (match n.waiting with
       | p :: rest ->
           let len = min n.nlen (String.length p) in
           room len;
           TinyMachineCPU.blit_string p 0 m.mem n.naddr len;
           n.waiting <- rest
       | [] -> ())
  | _ -> TinyMachineCPU.error "network: command %d" cmd

(*****************************************************************************)
(* The screen, the mouse, a session's events (plan_tiny_windows.md) *)
(*****************************************************************************)

(* A pixel's byte is a colour of Plan 9's table (its m8 pixels, rgbv:
 * libmemdraw's cmap.c, whose 256 entries this gives): two bits of red,
 * two of how bright, four of green and blue, turned by the first two
 * so that a row of 16 is a ramp; 0 is black, 255 white. *)
let colour i =
  let r = i lsr 6 and v = (i lsr 4) land 3 in
  let j = (i - v + r) land 15 in
  let g = j lsr 2 and b = j land 3 in
  let den = max r (max g b) in
  if den = 0 then (17 * v, 17 * v, 17 * v)
  else
    let num = 17 * ((4 * den) + v) in
    (r * num / den, g * num / den, b * num / den)

let colours =
  String.init 768 (fun k ->
    let r, g, b = colour (k / 3) in
    Char.chr (match k mod 3 with 0 -> r | 1 -> g | _ -> b))

(* By the squares of the differences, computed once for each colour of
 * 15 bits (5 each of red, green and blue). *)
let nearest =
  let known = Array.make 32768 (-1) in
  fun r g b ->
    let key = ((r lsr 3) lsl 10) lor ((g lsr 3) lsl 5) lor (b lsr 3) in
    if known.(key) < 0 then begin
      let v shift = ((key lsr shift) land 31) * 255 / 31 in
      let d k =
        let c i = Char.code colours.[(3 * k) + i] - v (10 - (5 * i)) in
        (c 0 * c 0) + (c 1 * c 1) + (c 2 * c 2) in
      let rec go k bk bd =
        if k = 256 then bk
        else
          let dk = d k in
          if dk < bd then go (k + 1) k dk else go (k + 1) bk bd in
      known.(key) <- go 1 0 (d 0)
    end;
    known.(key)

type mouse = [%mli]

let default_rate = 8_000_000
let rate = ref default_rate

let mouse_set ms x y buttons =
  let at =
    max 0 (min (width - 1) x)
    lor (max 0 (min (height - 1) y) lsl 12)
    lor (buttons lsl 24) in
  if at <> ms.at then (ms.at <- at; ms.moved <- true)

(* An event of a session, a line: "m x y buttons" the mouse, "k text"
 * keys typed (in the text \n is a new line, \ and three digits a
 * byte: \003). In a file (-events) a time comes first, the events in
 * the order of their times; a window's program (-window) writes them
 * without one, as they happen. *)
let event (ms : mouse) k line =
  let bad () = TinyMachineCPU.error "not an event: %s" line in
  let number w =
    match int_of_string_opt w with Some n -> n | None -> bad () in
  match String.split_on_char ' ' line with
  | [ "m"; x; y; buttons ] ->
      mouse_set ms (number x) (number y) (number buttons)
  | "k" :: _ ->
      let b = Buffer.create 16 and n = String.length line in
      let rec go i =
        if i < n then
          if line.[i] <> '\\' || i + 1 >= n then
            (Buffer.add_char b line.[i]; go (i + 1))
          else if line.[i + 1] = 'n' then (Buffer.add_char b '\n'; go (i + 2))
          else if i + 3 < n then (
            Buffer.add_char b
              (Char.chr (number (String.sub line (i + 1) 3) land 255));
            go (i + 4))
          else bad () in
      go 2;
      console_type k (Buffer.contents b)
  | _ -> bad ()

let timed_events text =
  text
  |> String.split_on_char '\n'
  |> List.filter_map (fun l ->
    match Common.String_.cut ' ' l with
    | _ when l = "" -> None
    | Some (time, event) ->
        (match int_of_string_opt time with
         | Some t -> Some (t, event)
         | None -> TinyMachineCPU.error "not an event: %s" l)
    | None -> TinyMachineCPU.error "not an event: %s" l)

(*****************************************************************************)
(* The speaker (plan_tiny_audio.md) *)
(*****************************************************************************)

(* The speaker is memory, as the screen is: a ring of [ring] bytes, a
 * sample each (signed, 0 silence), that it plays at [hz] samples a
 * second of the machine's time, one every rate / hz instructions. The
 * kernel says where the ring is by writing its address at -52(r0) (0:
 * off, the start), and reads there the samples played since, modulo
 * 2^30: where the speaker is in the ring, which the kernel writes ahead
 * of. A sample played is made 0 again, so a ring nobody writes is
 * silence and not the last second again and again (notes_audio.md's D:
 * the kernel needs no clock to clean behind the speaker).
 *
 * Nothing happens at each sample: the samples due are played when
 * somebody looks, the kernel by reading the word, the host by [hear]
 * (its window, a WAV), so the speaker costs no instruction of its own
 * and a run is the same every time. *)
let ring = 8192 and hz = 8000

type speaker = [%mli]

(* Far in time: 2^30 instructions, less one so that it is an int where
 * an int has 31 bits (mini-ml on arm32, under mini-9pi). There the
 * times' differences are of 31 bits, positive up to this; 0x40000000
 * would be min_int, and every distance near (the batched [ticks] then
 * never batched). *)
let far = 0x3fffffff

(* the samples due since the last look, given to [hear] and made 0 *)
let speaker_play (sp : speaker) (m : TinyMachineCPU.machine) time hear =
  if sp.ring_at <> 0 then begin
    let period = max 1 (!rate / hz) in
    let d = TinyMachineCPU.m32 (time - sp.since) in
    let n = if d > far then 0 else d / period in
    if n > 0 then begin
      let b = Bytes.make n '\000' in
      for i = 0 to min n ring - 1 do
        let a = sp.ring_at + ((sp.played + i) land (ring - 1)) in
        Bytes.set b i (Bigarray.Array1.get m.mem a);
        Bigarray.Array1.set m.mem a '\000'
      done;
      hear (Bytes.unsafe_to_string b);
      sp.played <- (sp.played + n) land 0x3fffffff;
      sp.since <- TinyMachineCPU.m32 (sp.since + (n * period))
    end
  end

type machine = [%mli]

(* The control registers are Int32s, as the CPU's registers: satp's top
 * bit turns the pages on and timecmp all ones is no timer, which an int
 * of 31 bits (mini-ml's on arm32) cannot hold. [csr] reads one as an
 * unsigned int, for the flags, small numbers and addresses most of them
 * are; [set_csr] writes one. The time is not among them but [now], an
 * int: it moves at each instruction, where an Int32 would be a block
 * made each time; csrr reads it as an Int32. *)
let csr mc k = TinyMachineCPU.u mc.csr.(k)
let set_csr mc k v = mc.csr.(k) <- Int32.of_int v
let paged mc = Int32.logand mc.csr.(satp) Int32.min_int <> 0l

(* whether this core is core 0, which the devices are wired to *)
let first mc = csr mc core_csr = 0

(* the sources wanting an interrupt; another core than 0 has only its
 * timer and the cores' *)
let pending mc =
  (if not (TinyMachineCPU.ult mc.now (csr mc timecmp)) then i_timer else 0)
  lor (if Atomic.get mc.ipis.(csr mc core_csr) <> 0 then i_ipi else 0)
  lor (if not (first mc) then 0
       else
         (if console_waiting mc.cons then i_console else 0)
         lor (if Array.exists (fun (d : disk) -> d.done_) mc.disks then i_disk
              else 0)
         lor (if mc.mouse.moved then i_mouse else 0)
         lor (if mc.net.waiting <> [] then i_net else 0))

let supervisor mc = csr mc status land supervisor_bit <> 0
let window_base mc = csr mc base

let trap mc cause_v tval_v epc_v =
  let st = csr mc status in
  set_csr mc epc epc_v; set_csr mc cause cause_v; set_csr mc tval tval_v;
  set_csr mc status
    (supervisor_bit
     lor (if st land supervisor_bit <> 0 then ps else 0)
     lor (if st land ie <> 0 then pie else 0)
     lor (st land (relocate lor split)));
  mc.cpu.pc <- TinyMachineCPU.addr (csr mc tvec)

(*****************************************************************************)
(* The CPU's hooks: the window, the devices, the new instructions *)
(*****************************************************************************)

type access = Read | Write | Exec

(* (split tested inside relocate: a partition's access pays one test
 * more, not the split's arithmetic, which cost 7% of the host's
 * instructions in tiny-kernel's toolchain session) *)
let check mc access a =
  let a = TinyMachineCPU.addr a in
  if supervisor mc then a
  else if csr mc status land relocate <> 0 then (
    if csr mc status land split = 0 then (
      if not (TinyMachineCPU.ult a (csr mc bound)) then
        raise (Trap (c_fault, a));
      TinyMachineCPU.addr (csr mc base + a))
    else if TinyMachineCPU.ult a (csr mc tbound_csr) then (
      if access = Write then raise (Trap (c_fault, a));
      TinyMachineCPU.addr (csr mc tbase_csr + a))
    else (
      let d = a - csr mc tbound_csr in
      if not (TinyMachineCPU.ult d (csr mc bound)) then
        raise (Trap (c_fault, a));
      TinyMachineCPU.addr (csr mc base + d)))
  else if TinyMachineCPU.ult a (csr mc base)
          || not (TinyMachineCPU.ult a (csr mc bound))
  then raise (Trap (c_fault, a))
  else a

let tlb_size = 64
let tlb_flush mc = Array.fill mc.tlb_tag 0 tlb_size (-1)
(* satp's bit 30 (tiny-kernel's pages, plan_tiny_memory.md): the pages
 * for user mode only, the supervisor's addresses physical, as the
 * PDP-11 had a set of mapping registers for its kernel and another for
 * its user; the bit clear, both translated (v6's way) *)
let user_only = 0x40000000

(* Pages (v6's): Sv32, RISC-V's 32-bit scheme (xv6's vm.c walks Sv39,
 * the 64-bit one: three levels of 9 bits for these two). With satp's
 * top bit set, an address is 10 bits of the root table's index, 10 of
 * a table's, 12 in the page; an entry is a page's number above 10 bits
 * of flags: V R W X U. A table's entry has none of R W X (no large
 * pages); a page's needs V and the access's R, W or X, and U in user
 * mode (the supervisor reaches every page: xv6's copyin walks the
 * tables anyway). Else a fault, the address in tval. Off (satp's top
 * bit clear), the window, as v0 has it. The pc stays below the
 * memory's size (the CPU keeps it modulo), so the virtual addresses a
 * program runs at do too. In user mode a page's entry is kept in the
 * cache, a walk of two loads saved at each access but the first: a
 * kernel that changes the tables writes satp before it runs the
 * process again (RISC-V's sfence.vma). *)
(* The entry of va's page, walking the tables from the root at satp. *)
let tables (m : TinyMachineCPU.machine) sat va =
  let entry at =
    if not (TinyMachineCPU.ult at memsize) then raise (Trap (c_fault, va));
    TinyMachineCPU.load m TinyLibMachine.W at in
  let e1 = entry (((sat land 0x3fffff) lsl 12) + (4 * (va lsr 22))) in
  if e1 land 1 = 0 || e1 land 14 <> 0 then raise (Trap (c_fault, va));
  entry (((e1 lsr 10) lsl 12) + (4 * ((va lsr 12) land 0x3ff)))

let walk mc m access va =
  let sat = csr mc satp in
  if sat land user_only <> 0 && supervisor mc then check mc access va
  else begin
    let va = TinyMachineCPU.m32 va in
    let vpn = va lsr 12 in
    let k = vpn land (tlb_size - 1) in
    let e0 =
      if supervisor mc then tables m sat va
      else if mc.tlb_tag.(k) = vpn then mc.tlb_pte.(k)
      else begin
        let e = tables m sat va in
        if e land 1 <> 0 then (mc.tlb_tag.(k) <- vpn; mc.tlb_pte.(k) <- e);
        e
      end in
    let needed = match access with Read -> 2 | Write -> 4 | Exec -> 8 in
    if e0 land 1 = 0 || e0 land needed = 0
       || (not (supervisor mc) && e0 land 16 = 0)
    then raise (Trap (c_fault, va));
    let pa = ((e0 lsr 10) lsl 12) lor (va land 0xfff) in
    if not (TinyMachineCPU.ult pa memsize) then raise (Trap (c_fault, va));
    pa
  end

(* One test here, the walk being a function of its own: in the host's
 * instructions for tiny-kernel's toolchain session with partitions,
 * 292.9 thousand million, against 301.2 with the walk inlined here. *)
let translate mc m access va =
  if not (paged mc) then check mc access va
  else walk mc m access va

(* what wakes core k when it is given the cores' interrupt: nothing in
 * turns; a core asleep on its own domain (TinyMachineMain.ml's
 * -cores-parallel) waits for it *)
let ipi_wake : (int -> unit) ref = ref (fun _ -> ())

(* the cores' interrupt: core k's raised, from this one *)
let ipi_send mc k =
  if k >= 0 && k < Array.length mc.ipis then begin
    let bit = 1 lsl csr mc core_csr in
    let rec set () =
      let v = Atomic.get mc.ipis.(k) in
      if not (Atomic.compare_and_set mc.ipis.(k) v (v lor bit)) then set () in
    set ();
    !ipi_wake k
  end

(* whether core mc sleeps until another core's interrupt and nothing
 * else: asleep (wfi), its timer off (timecmp all ones, as kentry.s's
 * slave sets it while it has no process), no interrupt pending. Its
 * domain can then wait instead of spinning, its clock left as it is *)
let idle_until_ipi mc =
  mc.waiting && mc.csr.(timecmp) = -1l && pending mc = 0

(* whether core mc sleeps (wfi) with no interrupt it takes pending: its
 * next [ticks] would only move its clock to its timer *)
let asleep mc = mc.waiting && pending mc land csr mc ie_csr = 0

(* a load and a store: the pages or the window, then memory or a device
 * (core 0's: another faults, but on the cores' word) *)
let device_load mc m a w =
  match w with
  | _ when (mc.touched <- true; w = ipi_dev) ->
      Atomic.exchange mc.ipis.(csr mc core_csr) 0
  | _ when not (first mc) -> raise (Trap (c_fault, a))
  | w when w = console_in ->
      mc.on_open mc.cons; console_read mc.cons
  | w when disk_at w <> None ->
      (match disk_at w with
       | Some (n, 3) -> if mc.disks.(n).done_ then 1 else 0
       | Some (n, 0) -> Bigarray.Array1.dim mc.disks.(n).image / bsize
       | _ -> 0)
  | w when w = mouse_dev -> mc.mouse.moved <- false; mc.mouse.at
  | w when w = net_len ->
      (match mc.net.waiting with p :: _ -> String.length p | [] -> 0)
  | w when w = net_status -> if mc.net.wired then 1 else 0
  | w when w = speaker_dev ->
      speaker_play mc.speaker m mc.now mc.hear; mc.speaker.played
  | w when w = date_dev -> !date
  | w when w = seed_dev -> !seed
  | w when w = micro_dev + 28 -> if !microcpu <> None then 1 else 0
  | w when w >= micro_dev && w < micro_dev + 28 ->
      micro_words.((w - micro_dev) / 4)
  | _ -> 0

(* a word in memory as it is; a device's, an int *)
let load mc m s a =
  let a = translate mc m Read a in
  let w = TinyMachineCPU.word a in
  if w < devices then TinyMachineCPU.load32 m s a
  else Int32.of_int (device_load mc m a w)

let device_store mc m a w v =
  match w with
  | _ when (mc.touched <- true; w = ipi_dev) -> ipi_send mc v
  | _ when not (first mc) -> raise (Trap (c_fault, a))
  | w when w = console -> mc.put (Char.chr (v land 0xff))
  | w when w = halt -> raise (Halt (v land 0xff))
  | w when disk_at w <> None ->
      (match disk_at w with
       | Some (n, 0) -> mc.disks.(n).block <- v
       | Some (n, 1) -> mc.disks.(n).addr <- v
       | Some (n, 2) -> disk_command mc.disks.(n) m v
       | Some (n, _) -> mc.disks.(n).done_ <- false
       | None -> ())
  | w when w = net_addr -> mc.net.naddr <- v
  | w when w = net_len -> mc.net.nlen <- v
  | w when w = net_cmd -> net_command mc.net m mc.send v
  | w when w = speaker_dev ->
      let v = TinyMachineCPU.addr v in
      if v <> 0 && v > memsize - ring then
        TinyMachineCPU.error "speaker: a ring at 0x%x: out of the memory" v;
      mc.speaker.ring_at <- v;
      mc.speaker.played <- 0;
      mc.speaker.since <- mc.now
  (* written, the mouse's word is its look: 0 the arrow, 1 a hand *)
  | w when w = mouse_dev -> mc.mouse.cursor <- v
  | w when w = micro_dev + 28 ->
      (match !microcpu with
       | Some run when v = 1 ->
           run m.mem micro_words;
           mc.now <- TinyMachineCPU.m32 (mc.now + micro_words.(6))
       | _ -> ())
  | w when w >= micro_dev && w < micro_dev + 28 ->
      micro_words.((w - micro_dev) / 4) <- v
  | _ -> ()

let store mc m s a v =
  let a = translate mc m Write a in
  let w = TinyMachineCPU.word a in
  if w < devices then TinyMachineCPU.store32 m s a v
  else device_store mc m a w (TinyMachineCPU.u v)

(* Waiting for an interrupt: wfi (0x37, the supervisor's).
 *
 * The machine's time is the count of the instructions it ran, and a
 * window holds that count to the host's clock (its rate a second);
 * a host that cannot run so many falls behind, and the speaker's
 * samples come in gaps. A kernel with nothing to run used to wait in
 * a jump to itself (k_idle1: j k_idle1) until the timer's interrupt:
 * the host emulated thousands of jumps a tick that changed nothing but
 * the time (play's WAV and a sleep: 57 of its 192 million). A processor
 * spins the same way, burning power, so each has an instruction for
 * it: ARM's and RISC-V's wfi, x86's hlt (the 8086's already). The core
 * stops until an interrupt comes, and an emulator (QEMU) jumps its
 * clock to the next event. So here: wfi puts the core to sleep, and the
 * next ticks only count the time, at once in [ticks]'s calm stretch
 * (nothing can happen in it, by [calm]'s definition), until an
 * interrupt among ie's sources is pending; then the core goes on after
 * the wfi, taking the interrupt when status's ie is on (RISC-V's
 * rule: a source enabled in ie wakes it even when ie is off in
 * status). The machine after the sleep is the one a loop of jumps
 * leaves: the registers, the memory and the time the same. Guessing
 * the idle kernel from a jump to itself instead would silently miss
 * another shape of idle loop: wfi says it. *)

(* the words the CPU does not know: 0x3a-0x3c, csrr, csrw and eret,
 * the supervisor's, and 0x3e, csrrw d, csr, a (both at once: d the
 * register's old value, the register a's: at a trap, r1 swapped with
 * scratch frees a register); 0x3d, amoswap d, a, (b), anyone's: d the
 * word at the address in b, which becomes a, in one instruction (the atomic
 * swap a spinlock is made of, RISC-V's amoswap.w, ARM's swp). Atomic
 * between cores in turns, a turn never ending inside an instruction;
 * not with each core on a domain (tiny-machine's -cores-parallel),
 * where another core's store may come between its load and its store:
 * tiny-kernel's cores speak by mailboxes and the interrupt, not by a
 * lock *)
let extra mc (m : TinyMachineCPU.machine) w =
  let c = mc.csr and next () = m.pc <- TinyMachineCPU.addr (m.pc + 4) in
  let illegal () = raise (Trap (c_illegal, w)) in
  let read k =
    if k = ip then Int32.of_int (pending mc)
    else if k = time then Int32.of_int mc.now
    else c.(k) in
  mc.touched <- true;
  match TinyLibMachine.decode_machine w with
  | None -> illegal ()
  | Some (Amoswap (d, a, b)) ->
      let at = TinyMachineCPU.reg m b in
      let old = load mc m TinyLibMachine.W at in
      store mc m TinyLibMachine.W at (TinyMachineCPU.reg32 m a);
      TinyMachineCPU.set_reg32 m d old;
      next ()
  | Some _ when not (supervisor mc) -> illegal ()
  | Some Wfi -> mc.waiting <- true; next ()
  | Some (Csrr (d, k)) -> TinyMachineCPU.set_reg32 m d (read k); next ()
  | Some (Csrrw (d, k, a)) ->
      let old = read k and v = TinyMachineCPU.reg32 m a in
      if not (read_only k) then c.(k) <- v;
      if k = satp then tlb_flush mc;
      TinyMachineCPU.set_reg32 m d old;
      next ()
  | Some (Csrw (k, a)) ->
      if not (read_only k) then c.(k) <- TinyMachineCPU.reg32 m a;
      if k = satp then tlb_flush mc;
      if k = ie_csr && csr mc k land i_console <> 0 then mc.on_open mc.cons;
      next ()
  | Some Eret ->
      let st = csr mc status in
      set_csr mc status
        ((if st land ps <> 0 then supervisor_bit else 0)
         lor (if st land pie <> 0 then ie else 0)
         lor (st land (relocate lor split)));
      m.pc <- TinyMachineCPU.addr (csr mc epc)

let env mc : TinyMachineCPU.env = {
  fetch =
    (fun m pc -> TinyMachineCPU.load m TinyLibMachine.W (translate mc m Exec pc));
  load = load mc;
  store = store mc;
  sys = (fun _ n -> raise (Trap (c_sys, n)));
  illegal = extra mc;
}

let show w =
  Option.map TinyLibMachine.machine_text (TinyLibMachine.decode_machine w)

(*****************************************************************************)
(* The machine at its start, and one instruction of its time *)
(*****************************************************************************)

let create ~put ~on_open ~send ~hear ~disks ~events image =
  TinyMachineCPU.memsize := memsize;
  let m : TinyMachineCPU.machine = TinyMachineCPU.boot image in
  TinyMachineCPU.set_reg m TinyLibMachine.sp devices;
  let c = Array.make (Array.length csr_names) 0l in
  c.(status) <- Int32.of_int supervisor_bit;
  c.(timecmp) <- -1l;
  c.(ie_csr) <- Int32.of_int i_timer;
  c.(rate_csr) <- Int32.of_int !rate;
  c.(cores_csr) <- Int32.of_int !cores;
  { cpu = m; csr = c; now = 0;
    cons = { queue = ""; next = 0; eof = events = Some [];
             opened = events <> None; eof_read = false };
    disks = Array.init ndisks (fun n ->
      { image = (match List.nth_opt disks n with
                 | Some d -> d | None -> TinyMachineCPU.memory 0);
        block = 0; addr = 0; done_ = false; wrote = ignore;
        needs = ignore });
    mouse = { at = 0; moved = false; cursor = 0 };
    events = (match events with Some l -> l | None -> []); put; on_open;
    net = { wired = send <> None; naddr = 0; nlen = 0; waiting = [];
            flying = [] };
    speaker = { ring_at = 0; played = 0; since = 0 }; hear;
    send = (match send with Some f -> f | None -> ignore); touched = false;
    waiting = false;
    ipis = Array.init !cores (fun _ -> Atomic.make 0); spent = [| 0; 0; 0 |];
    tlb_tag = Array.make tlb_size (-1); tlb_pte = Array.make tlb_size 0 }

let core mc k =
  let c = Array.copy mc.csr in
  c.(status) <- Int32.of_int supervisor_bit;
  c.(timecmp) <- -1l;
  c.(ie_csr) <- Int32.of_int i_timer;
  c.(core_csr) <- Int32.of_int k;
  let cpu = { TinyMachineCPU.r = TinyMachineCPU.registers (); pc = 0;
              mem = mc.cpu.mem } in
  TinyMachineCPU.set_reg cpu TinyLibMachine.sp devices;
  { mc with cpu; csr = c; events = [];
            touched = false; waiting = false; spent = [| 0; 0; 0 |];
            tlb_tag = Array.make tlb_size (-1); tlb_pte = Array.make tlb_size 0 }

let speaker_hear mc = speaker_play mc.speaker mc.cpu mc.now mc.hear

(* a time's distance from now, in instructions: 0 when it is now or
 * passed (the differences are of 32 bits, an int's or not; more than
 * 2^30 is a time passed, the count having gone round) *)
let from_now mc t =
  let d = TinyMachineCPU.m32 (t - mc.now) in
  if d <= 0 || d > far then 0 else d

(* After 0 lands the packet at the next tick. *)
let net_give mc ~after packet =
  let t = TinyMachineCPU.m32 (mc.now + max after 1) in
  let rec place = function
    | (t', p) :: rest when from_now mc t' <= max after 1 ->
        (t', p) :: place rest
    | later -> (t, packet) :: later in
  mc.net.flying <- place mc.net.flying;
  mc.touched <- true

(* the packets whose time has come: waiting, or lost when too many do;
 * an empty one is the host's clock *)
let rec landed mc =
  match mc.net.flying with
  | (t, p) :: rest when from_now mc t = 0 ->
      mc.net.flying <- rest;
      if p = "" then mc.send ""
      else if List.length mc.net.waiting < queue_max then
        mc.net.waiting <- mc.net.waiting @ [ p ];
      landed mc
  | _ -> ()

(* the time, a session's event that is due, a packet that lands, then
 * an interrupt or a step; Halt when the kernel halts the machine *)
let tick mc (env : TinyMachineCPU.env) =
  let m = mc.cpu in
  let pc = m.pc in
  mc.now <- TinyMachineCPU.m32 (mc.now + 1);
  (match mc.events with
   | (t, e) :: rest when not (TinyMachineCPU.ult mc.now t) ->
       event mc.mouse mc.cons e;
       mc.events <- rest;
       if rest = [] then mc.cons.eof <- true
   | _ -> ());
  if mc.net.flying <> [] && first mc then landed mc;
  try
    let wanted = pending mc land csr mc ie_csr in
    if wanted <> 0 then mc.waiting <- false;
    if csr mc status land ie <> 0 && wanted <> 0 then trap mc c_intr wanted pc
    else if not mc.waiting then TinyMachineCPU.step env m
  with Trap (cause_v, tval_v) ->
    trap mc cause_v tval_v
      (if cause_v = c_sys then TinyMachineCPU.addr (pc + 4) else pc)

(*****************************************************************************)
(* Faster: the instructions between two looks *)
(*****************************************************************************)

(* [ticks mc env n] is n ticks. A tick looks at everything before its
 * instruction: a session's event that is due, the five sources of an
 * interrupt, the interrupts' bit; nearly always to find nothing, and
 * it is most of an instruction's time. But what it looks at changes
 * at few moments, all known:
 *
 * - the time reaches a session's next event, or timecmp: both are so
 *   many instructions away, counted;
 * - an instruction reads or writes a device or a register of control
 *   (the console, the disk, the mouse; status, ie, timecmp...), or
 *   traps: [touched], set by load, store and extra, and a trap leaves
 *   the loop by its exception;
 * - a packet lands: at its time, counted too;
 * - the host types a key or moves the mouse: between two calls only.
 *
 * So after one tick that looked and found the machine calm, the steps
 * that follow, until the nearest of those moments, are steps and the
 * time's count, nothing else; and an interrupt is taken at the very
 * instruction the simple loop takes it at (tiny-kernel's recorded
 * sessions, whose screens depend on it, have the same sums). With
 * [batched] false, ticks is tick n times. (tests/TinyMachine_bench.sh,
 * tiny-kernel's paint.events: by js_of_ocaml under node, 6.8 million
 * instructions a second without it, 8.1 with it; natively 15.2 and
 * 22.0.) *)
let batched = ref true

(* The JIT's hooks (tiny/TinyMachine/jit/arm32/, plan_nested_emulators_speed.md;
 * the web page's, tiny/TinyMachine/jit/js/), in the builds that link
 * it: [jit_attach] is set by it, and a front end's -jit calls it, which
 * sets [jit]. [jit mc lo hi off top k] runs
 * translated blocks from the pc, in the stretch's window (lo, hi, off,
 * the devices from top), k instructions at most, and says how many it
 * ran: 0, and the stretch's step is the interpreter's (ticks asks it
 * again only after a step that jumped). It runs what the
 * interpreter would, instruction for instruction: it stops before an
 * access outside the window, a system call, an instruction of [extra],
 * and before a block longer than what is left of k. *)
let jit_attach : (< Cap.open_in > -> checked:bool -> unit) option ref = ref None
let jit : (machine -> int -> int -> int -> int -> int -> int) option ref =
  ref None
(* [jit_alone m k], set with [jit]: the CPU m alone, its whole memory its
 * window, k instructions at most by the JIT, how many ran (0: none);
 * for the host's speed, measured before the machine runs *)
let jit_alone : (TinyMachineCPU.machine -> int -> int) option ref = ref None

(* The host's speed, in instructions a second: a loop of five (a load,
 * an addition, a store, an addition, a branch) run by the CPU alone (by
 * the JIT, with -jit),
 * the best of its slices of 20 ms in 150 ms (the first ones slower,
 * while the host's processor speeds up); [now] is the host's clock, in
 * seconds. tiny-machine's window and the web page set their rate from
 * it. *)
let host_speed (now : unit -> float) : int =
  let m : TinyMachineCPU.machine =
    { r = TinyMachineCPU.registers (); pc = 0;
      mem = TinyMachineCPU.memory 0x2000 } in
  List.iteri (fun i ins ->
      TinyMachineCPU.set32 m.mem (4 * i)
        (Int32.of_int (TinyLibMachine.encode ins)))
    [ TinyLibMachine.Load (TinyLibMachine.W, 1, 0, 0x1000);
      TinyLibMachine.Alui (TinyLibMachine.Add, 1, 1, 1);
      TinyLibMachine.Store (TinyLibMachine.W, 1, 0, 0x1000);
      TinyLibMachine.Alui (TinyLibMachine.Add, 2, 2, 3);
      TinyLibMachine.Branch (TinyLibMachine.Ne, 1, 0, -5) ];
  let env = TinyMachineCPU.plain ~sys:(fun _ _ -> ()) in
  let start = now () and best = ref 0. in
  while now () -. start < 0.15 do
    let t0 = now () and n = ref 0 in
    while now () -. t0 < 0.02 do
      match !jit_alone with
      | Some run ->
          let ran = run m 10_000 in
          if ran > 0 then n := !n + ran
          else begin TinyMachineCPU.step env m; incr n end
      | None ->
          for _i = 1 to 10_000 do TinyMachineCPU.step env m done;
          n := !n + 10_000
    done;
    let r = float_of_int !n /. (now () -. t0) in
    if r > !best then best := r
  done;
  int_of_float !best

(* how many instructions from now need no look: 0 if an interrupt would
 * be taken at the next *)
let calm mc =
  if csr mc status land ie <> 0 && pending mc land csr mc ie_csr <> 0 then 0
  else begin
    (* to a time t from now, less one: the tick at t must look; a t
     * already passed or more than 2^30 away is far (the differences
     * are of 32 bits, or of 31 where an int has 31: [far]) *)
    let until t =
      let d = TinyMachineCPU.m32 (t - mc.now) in
      if d <= 0 || d > far then far else d - 1 in
    (* (an event already due is the next tick's: a tick takes one) *)
    let event =
      match mc.events with
      | (t, _) :: _ -> if TinyMachineCPU.ult mc.now t then until t else 0
      | [] -> far in
    (* a packet lands at its tick, which must look: one less, as [until] *)
    let packet =
      match mc.net.flying with
      | (t, _) :: _ when first mc -> max 0 (from_now mc t - 1)
      | _ -> far in
    min packet (min event (until (csr mc timecmp)))
  end

(* What the instructions from here are, for [spent]: a program's (user
 * mode), the kernel's, or idle, asleep after a wfi. The steps that
 * follow one look are all of one kind: a change of mode is a trap or
 * an eret, and a wfi or a wake ends the stretch ([touched], the next
 * tick). So one look a batch counts every instruction's time, and the
 * count costs nothing that shows. *)
let what mc =
  if not (supervisor mc) then 0 else if mc.waiting then 2 else 1

(* The window the stretch's accesses go through, for
 * TinyMachineCPU.step_in: lo, hi and off, as [check] translates for the
 * mode; empty with the pages (a walk for each page) or the split
 * segments, which [check] alone does. Nothing in a stretch can change
 * the mode, the window or satp: that is a register of control written
 * ([touched]), a trap or an eret. *)
let window mc =
  let paged = paged mc in
  if not !TinyMachineCPU.direct then (0, 0, 0)
  else if supervisor mc then
    (if paged && csr mc satp land user_only = 0 then (0, 0, 0)
     else (0, memsize, 0))
  else if paged then (0, 0, 0)
  else if csr mc status land relocate = 0 then
    (csr mc base, csr mc bound, 0)
  else if csr mc status land split = 0 then (0, csr mc bound, csr mc base)
  else (0, 0, 0)

let ticks mc (env : TinyMachineCPU.env) n =
  if not !batched then
    for _i = 1 to n do
      let w = what mc in
      tick mc env; mc.spent.(w) <- mc.spent.(w) + 1
    done
  else begin
    let m = mc.cpu in
    let left = ref n in
    while !left > 0 do
      let w = what mc in
      tick mc env; decr left;
      mc.spent.(w) <- mc.spent.(w) + 1;
      mc.touched <- false;
      (* the stretch's kind is the one after the tick, which may have
       * trapped or run a wfi *)
      let w = what mc in
      let k = ref (min !left (calm mc)) in
      let k0 = !k in
      left := !left - !k;
      (* asleep (wfi) until the next look: only the time moves, so it
       * moves at once *)
      if mc.waiting && !k > 0 then begin
        mc.now <- TinyMachineCPU.m32 (mc.now + !k);
        k := 0
      end;
      let pc = ref m.pc in
      let lo, hi, off = window mc in
      (* opti: the JIT is asked only at the stretch's start and after
       * a step that jumped, so a block starts only where a jump lands.
       * Before, each step of the code the interpreter runs (code not
       * hot yet) called the JIT, which counted the place, and a place
       * in the middle of straight code could start a block of its
       * own. officedraw.events by the web page's JIT
       * under node: 7.1 s to 6.2 s, 3,214 blocks made to 1,735;
       * tiny-kernel's toolchain session by the arm32 JIT: 6.5 s to
       * 6.4 s, 19,109 blocks translated to 7,184.
       * old: the JIT asked at every step *)
      let ask = ref true in
      (try
         while !k > 0 && not mc.touched do
           pc := m.pc;
           let ran =
             if not !ask then 0
             else match !jit with
               | None -> 0
               | Some run -> run mc lo hi off devices !k in
           if ran > 0 then begin
             mc.now <- TinyMachineCPU.m32 (mc.now + ran);
             k := !k - ran
           end else begin
             mc.now <- TinyMachineCPU.m32 (mc.now + 1);
             decr k;
             TinyMachineCPU.step_in env m lo hi off devices;
             ask := m.pc <> TinyMachineCPU.addr (!pc + 4)
           end
         done
       with Trap (cause_v, tval_v) ->
         trap mc cause_v tval_v
           (if cause_v = c_sys then TinyMachineCPU.addr (!pc + 4) else !pc));
      mc.spent.(w) <- mc.spent.(w) + k0 - !k;
      (* the steps not run, a device touched: they are still to do *)
      left := !left + !k
    done
  end
