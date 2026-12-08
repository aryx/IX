(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Emmc.mli *)
(* What a real board asks and an emulator does not (found on the
 * author's Pi1, 2026-10-08; the witness is principia's emmc.c and
 * sdmmc.c, which run there):
 * - time: after the controller's reset, before each write of one of
 *   its registers, around the change of clock, and above all while the
 *   card powers up (a tenth of a second between two tries);
 * - the controller's clock as the firmware says it: the dividers for
 *   400 kHz and 25 MHz are computed from it, and 50 MHz is QEMU's. *)

open Errors

let eio = "i/o error"

(*****************************************************************************)
(* The controller (emmc.c) *)
(*****************************************************************************)

(* its registers: offsets from the peripherals' base *)
let base = 0x300000
let blksizecnt = 0x04 and arg1 = 0x08 and cmdtm = 0x0c and resp0 = 0x10 and data = 0x20
and status = 0x24 and control0 = 0x28 and control1 = 0x2c and interrupt = 0x30 and irptmask = 0x34
and slotisrver = 0xfc and irpten = 0x38 [@@warning "-32"]

let lo caps r = Kio.get16 caps Kio.sd (base + r) false
let hi caps r = Kio.get16 caps Kio.sd (base + r) true

(* A wait, by the timer's microseconds (its 30 low bits): the
 * controller and the card want time, which an emulator's do not, and
 * this driver, written with the emulators only, gave them none: on
 * the author's Pi1, "sdmmc: card won't power up" (bugs/ix.md). The
 * waits are emmc.c's and sdmmc.c's, each said where it is. *)
let microdelay us =
  let t0 = Machine.timer_now () in
  while (Machine.timer_now () - t0) land 0x3fffffff < us do () done
let delay ms = microdelay (ms * 1000)

(* the card's clock is the fast one (after it is selected) *)
let fastclock = ref false

(* a word written, its halves, after a wait (emmc.c's WR: the
 * controller loses a write that comes too soon after another, 20
 * microseconds at the first clock, 2 at the fast one) *)
let set caps r h l =
  microdelay (if !fastclock then 2 else 20);
  Kio.set32 caps Kio.sd (base + r) h l
(* (v in the Pi1's ints, a negative one's bit 31 set: a mask's lnot) *)
let wr caps r v = set caps r ((v asr 16) land 0xffff) (v land 0xffff)

(* Control1's bits *)
let srstdata = 1 lsl 26 and srstcmd = 1 lsl 25 and srsthc = 1 lsl 24 and datatoshift = 16
and clken = 1 lsl 2 and clkintlen = 1
(* Interrupt's (the low half's; the errors' from 16: the high half) *)
let cmddone = 1 and datadone = 2 and err = 1 lsl 15
(* Status's *)
let cmdinhibit = 1 and datinhibit = 2
let bufwrite = 1 lsl 10 [@@warning "-32"]
let bufread = 1 lsl 11 [@@warning "-32"]

(* Cmdtm's fields *)
let ixchken = 1 lsl 20 and crcchken = 1 lsl 19 and isdata = 1 lsl 21
let respnone = 0 and resp136 = 1 lsl 16 and resp48 = 2 lsl 16 and resp48busy = 3 lsl 16
let multiblock = 1 lsl 5 and card2host = 1 lsl 4 and blkcnten = 1 lsl 1

(* cmdinfo: each command's response and data *)
let cmdinfo cmd =
  let crc = ixchken lor crcchken in
  match cmd with
  | 0 -> ixchken
  | 2 | 9 -> resp136
  | 3 | 6 | 8 | 13 | 55 -> resp48 lor crc
  | 7 | 12 -> resp48busy lor crc
  | 16 | 41 -> resp48
  | 17 -> resp48 lor isdata lor card2host lor crc
  | 18 -> resp48 lor isdata lor card2host lor multiblock lor blkcnten lor crc
  | 24 -> resp48 lor isdata lor crc
  | 25 -> resp48 lor isdata lor multiblock lor blkcnten lor crc
  | _ -> raise (Error eio)

(* polled until [f ()], a second at most (emmccmd's timeout, by the
 * timer: a million turns of this loop are a time only the machine
 * knows, and it was the bound.
 * old: let rec go n = if f () then true else if n = 0 then false else go (n - 1) in go 1000000) *)
let poll f =
  let t0 = Machine.timer_now () in
  let rec go () = if f () then true else if (Machine.timer_now () - t0) land 0x3fffffff > 1000000 then false else go () in
  go ()

(* The clocks. A card and its controller talk over a few wires, one of
 * which is a clock: a square signal the controller makes, each of its
 * beats one bit of a command, an answer or a block. How fast it beats
 * is the controller's to choose, and the card's to bear:
 *
 *   the controller's own clock (extclk), which the firmware set up
 *     |  divided by a whole number, written in Control1 (clkdiv)
 *     v
 *   the card's clock: 400 kHz at most while the card is found and
 *   powered up (initfreq: every card answers at that), then 25 MHz once
 *   it is selected (sdfreq: what any SD card takes)
 *
 * So the divider needs the controller's clock, and that is not a
 * constant of the chip: the firmware chooses it, differently by board
 * and by version. It is asked (Machine.clock_rate; emmcinit's
 * getclkrate): QEMU's is 50 MHz; when the firmware does not say, 100 is
 * guessed (emmc.c's Extfreq). Taken for 50 where it is 100, the card
 * was driven at twice each rate: 800 kHz to a card that is to be found
 * at 400, then 50 MHz. *)
let extclk = ref 50000000
let initfreq = 400000
let sdfreq = 25000000
let dto = 14

(* the clock's divider in Control1's fields *)
let clkdiv d = ((d lsl 8) land 0xff00) lor (((d lsr 8) lsl 6) land 0xc0)

let init (caps : < Kcap.disk; .. >) =
  (* emmcinit's message *)
  let clk = Machine.clock_rate 1 in
  extclk := (if clk = 0 then 100000000 else clk);
  Devcons.print (Printf.sprintf "%seMMC external clock %d Mhz\n" (if clk = 0 then "Assuming " else "") (!extclk / 1000000));
  wr caps control1 srsthc;
  delay 10;
  ignore (poll (fun () -> hi caps control1 land (srsthc lsr 16) = 0))

let clock caps freq =
  wr caps control1 (clkdiv ((!extclk / freq) - 1) lor (dto lsl datatoshift) lor clken lor clkintlen);
  (* stable within a second, looked at each millisecond (emmcenable's) *)
  let rec stable i = if lo caps control1 land 2 <> 0 then true else if i = 1000 then false else begin delay 1; stable (i + 1) end in
  if not (stable 0) then Devcons.print "SD clock won't initialise!\n"

let enable (caps : < Kcap.disk; .. >) =
  clock caps initfreq;
  (* all but Dtoerr and Cardintr *)
  wr caps irptmask (lnot ((1 lsl 20) lor (1 lsl 8)))

let inquiry (caps : < Kcap.disk; .. >) =
  let ver = hi caps slotisrver in
  Printf.sprintf "Arasan eMMC SD Host Controller %02x Version %02x" (ver land 0xff) (ver lsr 8)

(* a register's 4 bytes, the lowest first *)
let bytes caps r =
  let l = lo caps r and h = hi caps r in
  let b = Bytes.create 4 in
  Bytes.set b 0 (Char.chr (l land 0xff)); Bytes.set b 1 (Char.chr (l lsr 8));
  Bytes.set b 2 (Char.chr (h land 0xff)); Bytes.set b 3 (Char.chr (h lsr 8));
  Bytes.unsafe_to_string b

(* Interrupt cleared of what is set (its halves) *)
let clear_interrupt caps mask_lo =
  let l = lo caps interrupt land mask_lo and h = hi caps interrupt in
  if l <> 0 || h <> 0 then set caps interrupt h l

(* a command (emmccmd): its response, as bytes (R2's 16: the 128 bits
 * shifted by 8, as the controller drops the CRC; R1's 4) *)
let rec cmd caps c arg = cmd2 caps c ((arg asr 16) land 0xffff) (arg land 0xffff)

(* a command whose argument is an RCA (its high half: rca lsl 16 is past
 * the Pi1's ints) *)
and cmd_rca caps c rca = cmd2 caps c rca 0

and cmd2 caps c arg_hi arg_lo =
  let info = cmdinfo c in
  let command = (c lsl 24) lor info in
  if lo caps status land cmdinhibit <> 0 then begin
    set caps control1 (hi caps control1 lor (srstcmd lsr 16)) (lo caps control1);
    ignore (poll (fun () -> hi caps control1 land (srstcmd lsr 16) = 0))
  end;
  if lo caps status land datinhibit <> 0 && (info land isdata <> 0 || info land resp48busy = resp48busy) then begin
    set caps control1 (hi caps control1 lor (srstdata lsr 16)) (lo caps control1);
    ignore (poll (fun () -> hi caps control1 land (srstdata lsr 16) = 0))
  end;
  set caps arg1 arg_hi arg_lo;
  clear_interrupt caps 0xffff;
  wr caps cmdtm command;
  ignore (poll (fun () -> lo caps interrupt land (cmddone lor err) <> 0));
  let i = lo caps interrupt in
  if i land (cmddone lor err) <> cmddone then begin
    (* all but a timeout said (9pi's) *)
    if not (i land err <> 0 && hi caps interrupt = 1) then
      Devcons.print (Printf.sprintf "emmc: cmd %x error intr %x stat %x\n" command ((hi caps interrupt lsl 16) lor i)
                       ((hi caps status lsl 16) lor lo caps status));
    clear_interrupt caps 0xffff;
    raise (Error eio)
  end;
  (* the done bit cleared, not the data's *)
  clear_interrupt caps (lnot (datadone lor (1 lsl 5) lor (1 lsl 4)) land 0xffff);
  let resp =
    if info land resp48busy = resp136 then
      "\000" ^ String.sub (bytes caps resp0 ^ bytes caps (resp0 + 4) ^ bytes caps (resp0 + 8) ^ bytes caps (resp0 + 12)) 0 15
    else if info land resp48busy = respnone then "\000\000\000\000"
    else bytes caps resp0 in
  if info land resp48busy = resp48busy then begin
    if not (poll (fun () -> lo caps interrupt land (datadone lor err) <> 0)) then
      Devcons.print (Printf.sprintf "emmcio: no Datadone after CMD%d\n" c);
    clear_interrupt caps 0xffff
  end;
  (* the card selected: the fast clock from now on (emmccmd's waits) *)
  if c = 7 then begin delay 10; clock caps sdfreq; delay 10; fastclock := true end;
  if c = 6 then wr caps control0 (if arg_lo = 2 then lo caps control0 lor 2 else lo caps control0 land lnot 2);
  resp

(*****************************************************************************)
(* The card (sdmmc.c) *)
(*****************************************************************************)

type card = { rca : int; ocr : string; cid : string; csd : string; sectors : int; secsize : int }

(* rbits: [len] bits of a register's bytes from bit [start] *)
let rbits b start len =
  let v = ref 0 in
  for i = len - 1 downto 0 do
    let bit = start + i in
    v := (!v lsl 1) lor ((Char.code b.[bit / 8] lsr (bit mod 8)) land 1)
  done;
  !v

let csdbits csd hi_ lo_ = rbits csd lo_ (hi_ - lo_ + 1)

(* the geometry from the CSD (identify) *)
let identify csd =
  let secsize = 1 lsl csdbits csd 83 80 in
  let sectors =
    match csdbits csd 127 126 with
    | 0 -> (csdbits csd 73 62 + 1) * (1 lsl (csdbits csd 49 47 + 2))
    | _ -> (csdbits csd 69 48 + 1) * (512 * 1024 / secsize) in
  if secsize = 1024 then sectors * 2, 512 else sectors, secsize

let voltage = 1 lsl 8 and checkpattern = 0x42 and hcs = 1 lsl 30 and v3_3 = 3 lsl 20

let online (caps : < Kcap.disk; .. >) =
  ignore (cmd caps 0 0);
  let hcs =
    try
      let r = cmd caps 8 (voltage lor checkpattern) in
      if Char.code r.[0] = checkpattern && Char.code r.[1] = 1 && r.[2] = '\000' && r.[3] = '\000' then hcs else 0
    with Error _ -> 0 in
  let rec power i =
    if i = 15 then begin Devcons.print "sdmmc: card won't power up\n"; raise (Error eio) end;
    (* (a card takes up to a second to say it is ready: sdmmc.c's
     * Inittimeout, 15 tries a tenth of a second apart) *)
    delay 100;
    ignore (cmd caps 55 0);
    let r = cmd caps 41 (hcs lor v3_3) in
    if Char.code r.[3] land 0x80 <> 0 then r else power (i + 1) in
  let ocr = power 0 in
  let cid = cmd caps 2 0 in
  let r = cmd caps 3 0 in
  let rca = Char.code r.[2] lor (Char.code r.[3] lsl 8) in
  let csd = cmd_rca caps 9 rca in
  let sectors, secsize = identify csd in
  ignore (cmd_rca caps 7 rca);
  ignore (cmd caps 16 secsize);
  ignore (cmd_rca caps 55 rca);
  ignore (cmd caps 6 2);
  { rca = rca; ocr = ocr; cid = cid; csd = csd; sectors = sectors; secsize = secsize }

(* the card's address of a block: its byte offset, but an SDHC's (Ccs) *)
let address c b = if Char.code c.ocr.[3] land 0x40 <> 0 then b else b * c.secsize

(* opti: a transfer's bytes moved by the DMA controller, as 9pi does
 * (dma.c, emmc.c's emmcio): the controller takes the words from the
 * data register as the card gives them and puts them in memory, or the
 * other way, 4 KB a request (a piece of Kfs's cache), where the loop
 * below takes each word by a read of the register: 1,024 of them for
 * 4 KB, each one emulated under QEMU, 1.4 ms. make self-quick on
 * mini-9pi spent 7 of its 26 s there, the kernel's lock held
 * (plan_9pi_self_speed.md).
 * The channel is 9pi's (4: only 2 to 5 work with the card), the
 * peripheral 11. Its block, 6 words, and the bytes are in two pages
 * that are never cached (Machine.dma_pages). A move that fails says
 * so once, and the words are taken one by one from then on. *)
let dma_chan = 4
let dma_cs = 0x7000 + (dma_chan * 0x100)
let dma_conblk = dma_cs + 0x04 and dma_debug = dma_cs + 0x20 and dma_enable = 0x7ff0
let dma_max = 4096
let use_dma = ref true
let dma_page = ref 0

(* the channel enabled and reset, at the first transfer *)
let dma_ready caps =
  if !use_dma && !dma_page = 0 then begin
    dma_page := Machine.dma_pages ();
    Kio.set32 caps Kio.sd dma_enable (Kio.get16 caps Kio.sd dma_enable true) (Kio.get16 caps Kio.sd dma_enable false lor (1 lsl dma_chan));
    Kio.set32 caps Kio.sd dma_cs 0x8000 0;
    if not (poll (fun () -> Kio.get16 caps Kio.sd dma_cs true land 0x8000 = 0)) then use_dma := false
  end;
  !use_dma

(* What reaches the card, one process at a time: the card's transfers
 * go on without the kernel's lock (dma_move), so whatever reads or
 * writes it (Devsd's partitions, the file systems on them: Kdos, Kfs,
 * and Kfs's writer) holds this, each of their calls whole (Devsd's
 * serialized), a file system's state never seen half changed by
 * another call. *)
let storage = Proc.qlock_new ()
(* (the time out of the kernel's lock: /dev/lockstat's "in unlocked
 * card", not held, tests/self.sh) *)
let unlocked_part = Proc.part "unlocked card"

(* [n] bytes between the card and the second page; false when the
 * controller did not end them (Cs: active 1, end 2, error 0x100) *)
let dma_move caps write n =
  let cb = !dma_page in
  let word k hi lo =
    Kphys.set16 caps Kphys.disk_area (cb + (4 * k)) lo;
    Kphys.set16 caps Kphys.disk_area (cb + (4 * k) + 2) hi in
  let alias = Machine.bus_alias16 () in
  let mem k = word k (alias lor ((cb + 4096) lsr 16)) ((cb + 4096) land 0xffff) in
  (* (the data register as the controller names it: the peripherals
   * are at 0x7E000000 there) *)
  let port k = word k 0x7e30 data in
  (* TI: the peripheral, and from the card SRC_DREQ and DEST_INC, to it
   * DEST_DREQ and SRC_INC *)
  word 0 11 (if write then (1 lsl 6) lor (1 lsl 8) else (1 lsl 10) lor (1 lsl 4));
  if write then begin mem 1; port 2 end else begin port 1; mem 2 end;
  word 3 0 n; word 4 0 0; word 5 0 0;
  Kio.set32 caps Kio.sd dma_cs 0 0;
  Kio.set32 caps Kio.sd dma_conblk (alias lor (cb lsr 16)) (cb land 0xffff);
  Kio.set32 caps Kio.sd dma_cs 0 6;
  (* opti: started and waited for with the kernel's lock given back
   * (runtime.c's io_run): other cores run what is not the card's
   * meanwhile; the card is the storage qlock's (below).
   * old: Kio.set32 caps Kio.sd dma_cs 0 1; ignore (poll (fun () -> cs () <> 1)) *)
  let t0 = Machine.timer_now () in
  ignore (Kio.run caps Kio.sd dma_cs 0 1 0x103 1);
  let d = (Machine.timer_now () - t0) land 0x3fffffff in
  Proc.part_add unlocked_part d;
  (match Proc.procs.(Machine.current ()) with
   | Some p -> Proc.add_out p d
   | None -> ());
  let cs () = Kio.get16 caps Kio.sd dma_cs false land 0x103 in
  if cs () = 2 then begin Kio.set32 caps Kio.sd dma_cs 0 6; true end
  else begin
    Devcons.print (Printf.sprintf "emmc: dma: cs %x, the words one by one from now on\n" (Kio.get16 caps Kio.sd dma_cs false));
    Kio.set32 caps Kio.sd dma_cs 0x8000 0;
    Kio.set32 caps Kio.sd dma_debug 0 7;
    use_dma := false;
    false
  end

let rec bio_ caps c write buf bno nb =
  let len = c.secsize in
  wr caps blksizecnt ((nb lsl 16) lor len);
  let r = Buffer.create (if write then 0 else nb * len) in
  let by_dma = dma_ready caps in
  let again = ref false in
  (try
    ignore (cmd caps (if write then 25 else 18) (address c bno));
    if by_dma then begin
      let at = ref 0 in
      while !at < nb * len do
        let n = min dma_max ((nb * len) - !at) in
        if write then
          Kphys.write caps Kphys.disk_area (!dma_page + 4096)
            (String.sub buf !at n);
        if not (dma_move caps write n) then raise (Error eio);
        if not write then
          Buffer.add_string r
            (Kphys.read caps Kphys.disk_area (!dma_page + 4096) n);
        at := !at + n
      done
    end
    else
      for k = 0 to nb - 1 do
        (* A block is asked of the controller when it says, once, that it
         * has one (or room for one): the Interrupt register's bit 5 (4
         * to write), which stays until it is written back, so the next
         * block's is another. Not Status's bit 11, a state: it is still
         * there a moment after a block's last word is taken, and a
         * processor with its caches on is back before it falls; the
         * block read then is not the card's (the author's Pi1,
         * 2026-10-08: the programs read from the card jumped to anywhere,
         * with the caches on only. Principia's emmc.c has no such loop:
         * the bytes are moved by DMA).
         * old: poll (fun () -> lo status land (if write then bufwrite else bufread) <> 0) *)
        let ready = if write then 1 lsl 4 else 1 lsl 5 in
        if not (poll (fun () -> lo caps interrupt land (ready lor err) <> 0)) then raise (Error eio);
        if lo caps interrupt land err <> 0 then begin clear_interrupt caps 0xffff; raise (Error eio) end;
        set caps interrupt 0 ready;
        if write then Kio.write_fifo caps Kio.sd (base + data) (String.sub buf (k * len) len)
        else Buffer.add_string r (Kio.read_fifo caps Kio.sd (base + data) len)
      done;
    if not (poll (fun () -> lo caps interrupt land (datadone lor err) <> 0)) then raise (Error eio);
    if lo caps interrupt land err <> 0 then begin clear_interrupt caps 0xffff; raise (Error eio) end;
    clear_interrupt caps 0xffff
  with e ->
    (try ignore (cmd caps 12 0) with Error _ -> ());
    (* (the DMA controller gave up in this transfer: all of it again) *)
    if by_dma && not !use_dma then again := true else raise e);
  if !again then bio_ caps c write buf bno nb
  else begin
    ignore (cmd caps 12 0);
    Buffer.contents r
  end

(* (each transfer timed: the kernel's lock is held while it polls,
 * /dev/lockstat's card) *)
let read_part = Proc.part "card-read"
let write_part = Proc.part "card-write"
let bio (caps : < Kcap.disk; .. >) c write buf bno nb =
  let t0 = Machine.timer_now () in
  let fin () = Proc.part_add (if write then write_part else read_part) ((Machine.timer_now () - t0) land 0x3fffffff) in
  let r = try bio_ caps c write buf bno nb with e -> fin (); raise e in
  fin ();
  r

(* %8.8ux of a register's bytes, the highest first *)
let hex b =
  let s = ref "" in
  for i = 0 to String.length b - 1 do s := Printf.sprintf "%02x" (Char.code b.[i]) ^ !s done;
  !s

let rctl c =
  Printf.sprintf "rca %04x ocr %s\ncid %s csd %s\ngeometry %d %d\n" c.rca (hex c.ocr) (hex c.cid) (hex c.csd)
    c.sectors c.secsize
