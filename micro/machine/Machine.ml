(*s: micro/machine/Machine.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The machine of u-IX: its state, its instructions run one at a time,
 * its console. What each instruction does, the layout of an image, of
 * a frame and of a block are in micro/docs/machine.md, the file to
 * read with this one.
 *
 * This module is the host's, written in OCaml for the host (it reads
 * and writes words of 32 bits with Int32), like t-IX's TinyMachine:
 * the hardware u-IX runs on, not a part of u-IX. Its only u-ML part is
 * Opcode, which micro-ml shares.
 *
 * The machine knows words, not ML: no ints, blocks, closures,
 * exceptions or allocation, which micro-ml's code makes of loads,
 * stores and jumps (micro/docs/plans/done/plan_classic_machine.md).
 *
 * dropped:
 * Against t-IX's machine (TinyMachine, its CPU ARM-like): the
 * registers; the two modes, the system calls and eret, a trap here
 * being a call that no instruction made; base and bound and the pages;
 * the cores; the sound's voices, mixed, the speaker here
 * taking one stream; the network's card, the device carrying IP's
 * packets themselves, to and from the host's end of the wire
 * (peer/Peer); and the front ends in a browser and on a socket, u-IX's
 * window being tiny-machine's (Display).
 *)

(* the words in the memory, each host's own (hosts/unix/MachineWord.ml) *)
module Word = MachineWord

(*****************************************************************************)
(* The machine's state *)
(*****************************************************************************)

(*s: type [[Machine.event]] *)
(* What the user does, as the host gives it: a key's byte, typed (again
 * and again while it is held) or let go, which not every host says
 * (t-IX's does not); the mouse at x y with its buttons (1 left,
 * 2 middle, 4 right); nothing in the time waited; or the end of the
 * input. *)
type event =
  | Key of int
  | Release of int
  | Mouse of int * int * int
  | Timeout
  | End
(*e: type [[Machine.event]] *)

(*s: type [[Machine.t]] *)
type t = {
  (*s: [[Machine.t]] memory and registers *)
  mem : Word.mem;  (* the host's: bytes, or tiny-machine's own memory *)
  mutable pc : int;
  mutable sp : int;
  mutable fp : int;
  limit : int;  (* the stack's bottom, three fourths of the memory up *)
  (*e: [[Machine.t]] memory and registers *)
  (*s: [[Machine.t]] execution fields *)
  ops : Opcode.t array;
  trace : bool;
  (*e: [[Machine.t]] execution fields *)
  (*s: [[Machine.t]] console *)
  (* The host is reached only through functions that it gives, these and
   * those of the other devices, so that any host can run the machine
   * (hosts/). *)
  mutable put : char -> unit;  (* a byte to the console *)
  mutable get : unit -> int;  (* the console's next byte, -1 at its end *)
  mutable say : string -> unit;  (* the machine's own messages *)
  (*e: [[Machine.t]] console *)
  (*s: [[Machine.t]] words of the kernel *)
  mutable entry : int;  (* the kernel's entry: a word the kernel sets *)
  (*s: [[Machine.t]] profiling field *)
  mutable names : int;  (* the loader's table of names, for a profile *)
  (*e: [[Machine.t]] profiling field *)
  (*e: [[Machine.t]] words of the kernel *)
  (*s: [[Machine.t]] disk *)
  mutable disk : bytes;  (* its sectors, empty when none *)
  mutable written : int -> unit;  (* the host's: the sector at that offset *)
  (*e: [[Machine.t]] disk *)
  (*s: [[Machine.t]] screen *)
  mutable width : int;  (* the host's choice (1024 by 768) *)
  mutable height : int;
  mutable show : int -> unit;  (* the host's: the pixels at that address
                                * (pixels()) until it returns *)
  mutable screen : int;  (* the address last shown, 0 if none *)
  (*e: [[Machine.t]] screen *)
  (*s: [[Machine.t]] keyboard and mouse *)
  mutable wait : int -> event;  (* the host's: the next one, in ms at most *)
  mutable stopped : unit -> bool;  (* the host's: ^C typed? asked with no
                                    * wait, while a command runs; taken if
                                    * so *)
  mutable event : event;  (* the last one *)
  (*e: [[Machine.t]] keyboard and mouse *)
  (*s: [[Machine.t]] network *)
  mutable send : string -> unit;  (* the host's: a packet *)
  mutable receive : int -> string;  (* the host's: the next one, in ms at
                                     * most, or "" *)
  (*e: [[Machine.t]] network *)
  (*s: [[Machine.t]] clock *)
  mutable time : unit -> int;  (* the host's: seconds since 2000-01-01 UTC *)
  mutable millis : unit -> int;  (* the host's: its own clock, in ms *)
  mutable date : int * int;  (* the last read: its days, seconds *)
  (*e: [[Machine.t]] clock *)
  (*s: [[Machine.t]] speaker *)
  mutable hear : string -> unit;  (* the host's: samples *)
  mutable due : int;  (* when it ends what it was given, in samples of the
                       * clock (8 a ms) *)
  (*e: [[Machine.t]] speaker *)
  (*s: [[Machine.t]] mailbox field *)
  (* What a store in the mailbox does: mail(), but for a machine whose
   * devices are another's, which stops there (tiny-machine's MicroCPU,
   * -jit-check's twin). *)
  mutable post : t -> int -> unit;
  (*e: [[Machine.t]] mailbox field *)
  (*s: [[Machine.t]] traps *)
  (* The traps (below), the kernel's to set. *)
  mutable floor : int;  (* the stack's lowest address, limit at first *)
  mutable vector : int;  (* the handler's code, 0 if none *)
  mutable refuge : int;  (* the word that holds a fault's sp *)
  mutable timer : int;  (* the instructions before its trap, 0: off *)
  mutable trapped : int;  (* the pc that the last trap left, a sample *)
  mutable trapped_sp : int;  (* and its sp *)
  mutable breaks : int list;  (* the breakpoints, the debugger's (Trace) *)
  mutable passed : int;  (* a breakpoint to pass once, -1 if none *)
  mutable came : int;  (* the instruction before the last breakpoint's *)
  (*e: [[Machine.t]] traps *)
}
(*e: type [[Machine.t]] *)

(*s: exception [[Machine.Stop]] *)
(* The machine stopped, its status. *)
exception Stop of int
(*e: exception [[Machine.Stop]] *)

(*s: exception [[Machine.Pause]] *)
(* Raised by the host in a device's call (the console's read, the
 * events' wait): the machine stops before the instruction that called
 * it, which runs again when the machine resumes. run raises it. *)
exception Pause
(*e: exception [[Machine.Pause]] *)

(*s: type [[Machine.cause]] *)
(* The traps' causes, as the handler is given them. *)
type cause = Timer | Address | Overflow | Division | Other | Break

let number (c : cause) : int =
  match c with
  | Timer -> 1
  | Address -> 2
  | Overflow -> 3
  | Division -> 4
  | Other -> 5
  | Break -> 6
(*e: type [[Machine.cause]] *)

(*s: exception [[Machine.Fault]] *)
(* An instruction that cannot be done, and what is said when the kernel
 * has no handler for it (fault). *)
exception Fault of cause * string

let fail (c : cause) (msg : string) : 'a = raise (Fault (c, msg))
(*e: exception [[Machine.Fault]] *)

(*****************************************************************************)
(* Words, ints and the stack *)
(*****************************************************************************)

(*s: functions [[Machine]] get and set *)
(* A word, its address checked (Word does not). *)
let get (m : t) (a : int) : int =
  if a < 0 || a + 4 > Word.size m.mem then fail Address "bad address";
  Word.load m.mem a

let set (m : t) (a : int) (w : int) : unit =
  if a < 0 || a + 4 > Word.size m.mem then fail Address "bad address";
  Word.store m.mem a w
(*e: functions [[Machine]] get and set *)

(*s: function [[Machine.of_bool]] *)
(* A comparison's result: the word 1 or 0. *)
let of_bool (b : bool) : int = if b then 1 else 0
(*e: function [[Machine.of_bool]] *)

(*s: functions [[Machine]] push and pop *)
let push (m : t) (w : int) : unit =
  m.sp <- m.sp - 4;
  if m.sp < m.floor then fail Overflow "stack overflow";
  set m m.sp w

let pop (m : t) : int =
  let w = get m m.sp in
  m.sp <- m.sp + 4;
  w
(*e: functions [[Machine]] push and pop *)

(*****************************************************************************)
(* The devices *)
(*****************************************************************************)

(*s: constant [[Machine.sector_size]] *)
(* The disk's sectors, in bytes. *)
let sector_size : int = 1024
(*e: constant [[Machine.sector_size]] *)

(*s: constant [[Machine.packet_size]] *)
(* A packet's bytes at most, received. *)
let packet_size : int = 2048
(*e: constant [[Machine.packet_size]] *)

(*s: functions [[Machine]] numbers of an event *)
(* The event's kind for its device, and its numbers. *)
let kind (e : event) : int =
  match e with
  | Timeout -> 0
  | Key _ -> 1
  | Mouse _ -> 2
  | Release _ -> 3
  | End -> -1

let field (e : event) (op : int) : int =
  match (e, op) with
  | Key k, 1 -> k
  | Release k, 1 -> k
  | Mouse (x, _, _), 2 -> x
  | Mouse (_, y, _), 3 -> y
  | Mouse (_, _, b), 4 -> b
  | _ -> 0
(*e: functions [[Machine]] numbers of an event *)

(*s: function [[Machine.sector]] *)
(* The sector s, between the disk and the memory at a. *)
let sector (m : t) (s : int) (a : int) (write : bool) : int =
  let n = Bytes.length m.disk / sector_size in
  if s < 0 || s >= n then fail Other ("no sector " ^ string_of_int s);
  if a < 0 || a + sector_size > Word.size m.mem then
    fail Address "bad address";
  let d = s * sector_size in
  if write then (Word.to_bytes m.mem a m.disk d sector_size; m.written d)
  else Word.of_bytes m.disk d m.mem a sector_size;
  0
(*e: function [[Machine.sector]] *)

(*s: function [[Machine.io]] *)
let io (m : t) (dev : int) (op : int) (a : int) (b : int) : int =
  match (dev, op) with
  (*s: [[Machine.io()]] cases, console *)
  | 0, 0 -> raise (Stop a)
  | 0, 1 ->
      m.put (Char.chr (a land 0xff));
      0
  | 0, 2 -> m.get ()
  (*e: [[Machine.io()]] cases, console *)
  (*s: [[Machine.io()]] cases, limit *)
  | 1, 2 -> m.limit
  (*e: [[Machine.io()]] cases, limit *)
  (*s: [[Machine.io()]] cases, floor and trap handler *)
  | 1, 4 ->
      let old = m.floor in
      m.floor <- max m.limit a;
      old
  | 1, 5 ->
      m.vector <- a;
      m.refuge <- b;
      0
  (*e: [[Machine.io()]] cases, floor and trap handler *)
  (*s: [[Machine.io()]] cases, memory size *)
  | 1, 3 -> Word.size m.mem
  (*e: [[Machine.io()]] cases, memory size *)
  (*s: [[Machine.io()]] cases, words of the kernel *)
  | 1, 6 -> m.entry
  | 1, 7 ->
      m.entry <- a;
      0
  (*e: [[Machine.io()]] cases, words of the kernel *)
  (*s: [[Machine.io()]] cases, table of names *)
  | 1, 8 -> m.names
  | 1, 9 ->
      m.names <- a;
      0
  | 1, 10 -> m.trapped
  | 1, 11 ->
      if not (List.mem a m.breaks) then m.breaks <- a :: m.breaks;
      0
  | 1, 12 ->
      m.breaks <- List.filter (fun b -> b <> a) m.breaks;
      0
  | 1, 13 ->
      m.passed <- a;
      0
  | 1, 14 -> m.trapped_sp
  | 1, 15 -> m.came
  (*e: [[Machine.io()]] cases, table of names *)
  (*s: [[Machine.io()]] cases, disk *)
  | 2, 0 -> sector m a b false
  | 2, 1 -> sector m a b true
  | 2, 2 -> Bytes.length m.disk / sector_size
  (*e: [[Machine.io()]] cases, disk *)
  (*s: [[Machine.io()]] cases, screen *)
  | 3, 0 -> m.width
  | 3, 1 -> m.height
  | 3, 2 ->
      if a < 0 || a + (m.width * m.height) > Word.size m.mem then
        fail Address "bad address";
      m.screen <- a;
      m.show a;
      0
  (*e: [[Machine.io()]] cases, screen *)
  (*s: [[Machine.io()]] cases, keyboard and mouse *)
  | 4, 0 ->
      m.event <- m.wait a;
      kind m.event
  | 4, 5 -> if m.stopped () then 1 else 0
  | 4, _ -> field m.event op
  (*e: [[Machine.io()]] cases, keyboard and mouse *)
  (*s: [[Machine.io()]] cases, network *)
  | 5, 0 ->
      if a < 0 || b < 0 || a + b > Word.size m.mem then
        fail Address "bad address";
      m.send (Word.sub m.mem a b);
      0
  | 5, 1 ->
      let p = m.receive b in
      let n = min (String.length p) packet_size in
      if a < 0 || a + n > Word.size m.mem then fail Address "bad address";
      Word.of_string p 0 m.mem a n;
      n
  (*e: [[Machine.io()]] cases, network *)
  (*s: [[Machine.io()]] cases, clock *)
  | 6, 0 ->
      let t = m.time () in
      m.date <- (t / 86400, t mod 86400);
      fst m.date
  | 6, 1 -> snd m.date
  (* 29 bits, so that it is an int of u-ML and never below 0 *)
  | 6, 2 -> m.millis () land 0x1fffffff
  (*e: [[Machine.io()]] cases, clock *)
  (*s: [[Machine.io()]] cases, timer *)
  | 6, 3 ->
      let left = m.timer in
      m.timer <- a;
      left
  (*e: [[Machine.io()]] cases, timer *)
  (*s: [[Machine.io()]] cases, speaker *)
  | 7, 0 ->
      if a < 0 || b < 0 || a + b > Word.size m.mem then
        fail Address "bad address";
      let now = 8 * m.millis () in
      if b > 0 then (m.hear (Word.sub m.mem a b); m.due <- max now m.due + b);
      max 0 (m.due - now)
  (*e: [[Machine.io()]] cases, speaker *)
  (*s: [[Machine.io()]] cases, copier *)
  (* (the copier's operation is the number of bytes) *)
  | (8 | 9), n ->
      let from = if dev = 8 then a else 0 in
      if b < 0 || from < 0 || n < 0 || n > Word.size m.mem - max b from then
        fail Address "bad address";
      if dev = 8 then Word.blit m.mem a b n else Word.fill m.mem b n a;
      0
  (* a box, as by the Amiga's blitter or Smalltalk's BitBlt: its width and
   * its rows, the byte and the way to the next row *)
  | 10, op ->
      let n = op land 0xfff and rows = op lsr 12 and stride = a asr 8 in
      let left = Word.size m.mem - b - n in
      if op < 0 || stride < n || b < 0 || left < 0
         || rows - 1 > left / max 1 stride then
        fail Address "bad address";
      for y = 0 to rows - 1 do Word.fill m.mem (b + (y * stride)) n a done;
      0
  (*e: [[Machine.io()]] cases, copier *)
  | _ -> fail Other ("no device " ^ string_of_int dev ^ ", " ^ string_of_int op)
(*e: function [[Machine.io]] *)

(*s: function [[Machine.mail]] *)
(* The message at a, given to its device: its four words, from a up, are
 * b, a, the operation and the device, in whose place the answer goes. *)
let mail (m : t) (a : int) : unit =
  let r = io m (get m (a + 12)) (get m (a + 8)) (get m (a + 4)) (get m a) in
  set m (a + 12) (Word.word r)
(*e: function [[Machine.mail]] *)

(*s: function [[Machine.store]] *)
(* A STORE or a SETGLOBAL, at pc, of w at a, n words popped for it. On a
 * Pause the machine is put back to before the instruction, whose words
 * are still there, above sp. *)
let store (m : t) (pc : int) (n : int) (a : int) (w : int) : unit =
  if a <> Opcode.mailbox then set m a w
  else
    try m.post m w
    with Pause ->
      m.sp <- m.sp - (4 * n);
      m.pc <- pc;
      raise Pause
(*e: function [[Machine.store]] *)

(*****************************************************************************)
(* An instruction *)
(*****************************************************************************)

(*s: function [[Machine.second]] *)
(* The second operand: the instruction's own, x, or when x is 0 the
 * word on top. *)
let second (m : t) (x : int) : int = if x <> 0 then x else pop m
(*e: function [[Machine.second]] *)

(*s: function [[Machine.binary]] *)
(* An arithmetic instruction or a comparison, on words, not ints:
 * micro-ml tags and untags (machine.md). opti: a match, not a function
 * passed to apply, which OCaml called through caml_apply2. *)
let binary (m : t) (op : Opcode.t) (x : int) : unit =
  let b = second m x in
  let a = pop m in
  push m
    (match op with
     | Opcode.Add -> Word.word (a + b)
     | Opcode.Sub -> Word.word (a - b)
     | Opcode.Mul -> Word.word (a * b)
     | Opcode.Div | Opcode.Mod when b = 0 -> fail Division "division by zero"
     | Opcode.Div -> Word.word (a / b)
     | Opcode.Mod -> Word.word (a mod b)
     | Opcode.And -> a land b
     | Opcode.Or -> a lor b
     | Opcode.Xor -> a lxor b
     | Opcode.Lsl -> Word.word (a lsl b)
     (* a's 31 bits, unsigned: 1 lsl 30, as Word.word, is a host's int *)
     | Opcode.Lsr ->
         Word.word (((a land 0x3fffffff) lor (a land (1 lsl 30))) lsr b)
     | Opcode.Asr -> a asr b
     | Opcode.Eq -> of_bool (a = b)
     | Opcode.Ne -> of_bool (a <> b)
     | Opcode.Lt -> of_bool (a < b)
     | Opcode.Le -> of_bool (a <= b)
     | Opcode.Gt -> of_bool (a > b)
     | _ -> of_bool (a >= b))
(*e: function [[Machine.binary]] *)

(*s: constant [[Machine.ext]] *)
let ext : int = Opcode.code Opcode.Ext
(*e: constant [[Machine.ext]] *)

(*s: function [[Machine.opcode]] *)
(* The opcode of the instruction at pc, after its EXT if it has one. *)
let opcode (m : t) (pc : int) : int =
  let w = get m pc land 0xff in
  if w = ext then get m (pc + 4) land 0xff else w
(*e: function [[Machine.opcode]] *)

(*s: function [[Machine.execute]] *)
(* The instruction at pc. *)
let execute (m : t) : unit =
  let pc = m.pc in
  let w = get m pc in
  (*s: [[Machine.execute()]] decode the instruction *)
  (* an instruction's word: its opcode in the low 8 bits, its operand,
   * signed, in the 23 above; after an EXT, the EXT's operand is the
   * operand's top bits (machine.md) *)
  let w, x, next =
    if w land 0xff <> ext then (w, w asr 8, pc + 4)
    else
      let w2 = get m (pc + 4) in
      (w2, Word.word (((w asr 8) lsl 23) lor ((w2 asr 8) land 0x7fffff)),
       pc + 8)
  in
  (*e: [[Machine.execute()]] decode the instruction *)
  let w = w land 0xff in
  if w >= Array.length m.ops then fail Other "bad opcode";
  let op = m.ops.(w) in
  (*s: [[Machine.execute()]] trace the instruction *)
  if m.trace then
    m.say
      (string_of_int pc ^ " " ^ Opcode.name op ^ " " ^ string_of_int x ^ "\n");
  (*e: [[Machine.execute()]] trace the instruction *)
  m.pc <- next;
  match op with
  (*s: [[Machine.execute()]] cases, constants and variables *)
  | Opcode.Const -> push m x
  | Opcode.Local -> push m (get m (m.fp - (4 * (x + 1))))
  | Opcode.Setlocal -> set m (m.fp - (4 * (x + 1))) (pop m)
  | Opcode.Global -> push m (get m x)
  | Opcode.Setglobal -> store m pc 1 x (pop m)
  | Opcode.Pop -> m.sp <- m.sp + (4 * x)
  | Opcode.Dup -> push m (get m m.sp)
  (*e: [[Machine.execute()]] cases, constants and variables *)
  (*s: [[Machine.execute()]] cases, memory *)
  | Opcode.Load -> push m (get m (pop m + x))
  | Opcode.Store ->
      let v = pop m in
      let b = pop m in
      store m pc 2 (b + x) v
  (* The address of a word or a byte: a base, an index, scaled by 4 for
   * a word, and the offset x, in bytes, as an x86's base + 4 index +
   * offset (machine.md). *)
  | Opcode.Loadx ->
      let i = pop m in
      let b = pop m in
      push m (get m (b + (4 * i) + x))
  | Opcode.Storex ->
      let v = pop m in
      let i = pop m in
      let b = pop m in
      set m (b + (4 * i) + x) v
  | Opcode.Loadb ->
      let i = pop m in
      let s = pop m in
      push m (Word.byte m.mem (s + i + x))
  | Opcode.Ext -> fail Other "an EXT after an EXT"
  | Opcode.Storeb ->
      let c = pop m in
      let i = pop m in
      let s = pop m in
      Word.set_byte m.mem (s + i + x) c
  (*e: [[Machine.execute()]] cases, memory *)
  (*s: [[Machine.execute()]] cases, arithmetic *)
  | Opcode.Add | Opcode.Sub | Opcode.Mul | Opcode.Div | Opcode.Mod
  | Opcode.And | Opcode.Or | Opcode.Xor | Opcode.Lsl | Opcode.Lsr
  | Opcode.Asr | Opcode.Eq | Opcode.Ne | Opcode.Lt | Opcode.Le | Opcode.Gt
  | Opcode.Ge ->
      binary m op x
  | Opcode.Neg -> push m (Word.word (-pop m))
  (*e: [[Machine.execute()]] cases, arithmetic *)
  (*s: [[Machine.execute()]] cases, jumps *)
  (* (a distance from the instruction, in words) *)
  | Opcode.Jump -> m.pc <- pc + (4 * x)
  | Opcode.Jumpz -> if pop m = 0 then m.pc <- pc + (4 * x)
  | Opcode.Jumpnz -> if pop m <> 0 then m.pc <- pc + (4 * x)
  | Opcode.Jumpi -> m.pc <- pop m
  (*e: [[Machine.execute()]] cases, jumps *)
  (*s: [[Machine.execute()]] cases, calls *)
  (* A call as x86's: CALL pushes the return address, the callee's
   * ENTER and LEAVE make and drop its frame, RET n drops the n words
   * under the return address (machine.md). *)
  | Opcode.Call ->
      let a = second m x in
      push m m.pc;
      m.pc <- a
  | Opcode.Enter ->
      push m m.fp;
      m.fp <- m.sp
  | Opcode.Leave ->
      m.sp <- m.fp;
      m.fp <- pop m
  | Opcode.Ret ->
      m.pc <- pop m;
      m.sp <- m.sp + (4 * x)
  (*e: [[Machine.execute()]] cases, calls *)
  (*s: [[Machine.execute()]] cases, registers *)
  | Opcode.Sp -> push m m.sp
  | Opcode.Setsp -> m.sp <- pop m
  | Opcode.Fp -> push m m.fp
  | Opcode.Setfp -> m.fp <- pop m
  (*e: [[Machine.execute()]] cases, registers *)
(*e: function [[Machine.execute]] *)

(*****************************************************************************)
(* The traps *)
(*****************************************************************************)

(*s: function [[Machine.trap]] *)
(* A trap: the machine leaves its instructions for the kernel's handler,
 * as if they had called it, the cause its argument: the cause, a 0 in
 * the closure's place and pc are pushed, then pc is the handler's. *)
let trap (m : t) (c : cause) (pc : int) : unit =
  m.trapped <- pc;
  m.trapped_sp <- m.sp;
  push m (number c);
  push m 0;
  push m pc;
  m.pc <- m.vector
(*e: function [[Machine.trap]] *)

(*s: function [[Machine.fault]] *)
(* The instruction at pc cannot be done. The handler does not return to
 * it, and the stack may have no room left, so it is given another sp,
 * the one in the word refuge, as x86's TSS gives one. With no handler,
 * or no such sp, the machine stops. *)
let fault (m : t) (pc : int) (c : cause) (msg : string) : unit =
  let stop () : unit =
    m.say ("micro-machine: " ^ msg ^ " at pc " ^ string_of_int m.pc ^ "\n");
    raise (Stop 3) in
  let sp = if m.vector = 0 then 0 else get m m.refuge in
  if sp = 0 then stop ();
  m.sp <- sp;
  try trap m c pc with Fault _ -> stop ()
(*e: function [[Machine.fault]] *)

(*s: function [[Machine.step]] *)
(* [step m]: an instruction, then the timer's trap when it was the last
 * before it: the handler may return, and the next instruction then runs
 * as if there had been no trap. With no handler, none comes. Then a
 * breakpoint's trap, when the next instruction is at one, but the one
 * the handler said to pass (io 1 13), which it returns to. *)
let step (m : t) : unit =
  let pc = m.pc in
  (try execute m with
   | Fault (c, msg) -> fault m pc c msg
   (* (a host's, from its bytes) *)
   | Invalid_argument _ -> fault m pc Address "bad address");
  if m.timer > 0 then begin
    m.timer <- m.timer - 1;
    if m.timer = 0 && m.vector <> 0 then
      try trap m Timer m.pc with Fault (c, msg) -> fault m m.pc c msg
  end;
  if m.breaks <> [] then begin
    if pc = m.passed then m.passed <- -1;
    if m.pc <> m.passed && m.vector <> 0 && List.mem m.pc m.breaks then begin
      m.came <- pc;
      try trap m Break m.pc with Fault (c, msg) -> fault m m.pc c msg
    end
  end
(*e: function [[Machine.step]] *)

(*s: functions [[Machine]] most and ran *)
(* For who runs instructions in step's place (a JIT, micro-cpu):
 * [most m k], how many of k it may run, the timer's last left to step,
 * and none while there is a breakpoint, which step alone sees;
 * [ran m n], n were run. *)
let most (m : t) (k : int) : int =
  if m.breaks <> [] then 0
  else if m.timer > 0 then min k (m.timer - 1) else k
let ran (m : t) (n : int) : unit =
  if m.timer > 0 then m.timer <- m.timer - n
(*e: functions [[Machine]] most and ran *)

(*****************************************************************************)
(* An image, and its run *)
(*****************************************************************************)

(*s: function [[Machine.create]] *)
(* [create megs image trace]: a machine of megs MiB, the image's bytes at
 * address 0, pc where the image says; trace: each instruction said as
 * it runs. The host's fields do nothing until the host sets them. *)
let create (megs : int) (image : string) (trace : bool) : t =
  let size = megs * 1024 * 1024 in
  let mem = Word.make size in
  Word.of_string image 0 mem 0 (String.length image);
  let limit = size - (size / 4) in
  { mem; pc = Word.load mem 4; sp = size; fp = size; limit; trace;
    ops = Array.of_list (List.map fst Opcode.all); disk = Bytes.make 0 '\000';
    put = (fun _ -> ()); get = (fun () -> -1); say = (fun _ -> ());
    written = (fun _ -> ()); show = (fun _ -> ()); wait = (fun _ -> End);
    stopped = (fun () -> false);
    send = (fun _ -> ()); receive = (fun _ -> ""); time = (fun () -> 0);
    hear = (fun _ -> ()); millis = (fun () -> 0); due = 0;
    date = (0, 0); event = End; entry = 0; names = 0; width = 1024;
    height = 768; screen = 0; post = mail;
    floor = limit; vector = 0; refuge = 0; timer = 0; trapped = 0;
    trapped_sp = 0; breaks = []; passed = -1; came = 0 }
(*e: function [[Machine.create]] *)

(*s: functions [[Machine]] state and resume *)
(* The machine as a file, [state m], and the machine of such a file, as
 * it was, [resume s trace]: the 4 registers and the screen's (its size, its
 * address), the table of names, then the memory. The disk is apart, the
 * host's: the same file as then. *)
let registers : int = 12

let state (m : t) : string =
  let r = Word.make (4 * registers) in
  List.iteri (fun i w -> Word.store r (4 * i) w)
    [ m.pc; m.sp; m.fp; m.entry; m.width; m.height; m.screen; m.names;
      m.floor; m.vector; m.refuge; m.timer ];
  Word.sub r 0 (4 * registers) ^ Word.sub m.mem 0 (Word.size m.mem)

let resume (s : string) (trace : bool) : t =
  let n = 4 * registers in
  let r = Word.make n in
  Word.of_string s 0 r 0 n;
  let m = create ((String.length s - n) / (1024 * 1024)) "" trace in
  Word.of_string s n m.mem 0 (String.length s - n);
  { m with pc = Word.load r 0; sp = Word.load r 4; fp = Word.load r 8;
    entry = Word.load r 12; width = Word.load r 16; height = Word.load r 20;
    screen = Word.load r 24; names = Word.load r 28;
    floor = Word.load r 32; vector = Word.load r 36; refuge = Word.load r 40;
    timer = Word.load r 44 }
(*e: functions [[Machine]] state and resume *)

(*s: functions [[Machine]] pixels of the screen *)
(* [pixels m a]: the screen's pixels at the address a. *)
let pixels (m : t) (a : int) : string = Word.sub m.mem a (m.width * m.height)

(* The screen last shown, if any, shown again: by a host on resuming. *)
let show_again (m : t) : unit = if m.screen <> 0 then m.show m.screen
(*e: functions [[Machine]] pixels of the screen *)

(*s: function [[Machine.finish]] *)
let finish (loop : unit -> unit) : int =
  try
    loop ();
    0
  with
  | Stop n -> n
(*e: function [[Machine.finish]] *)

(*s: function [[Machine.run]] *)
(* [run m]: the instructions until the console's exit (the program's
 * status: micro-ml's images exit with 2 on an uncaught
 * exception), or a fault (3, said); the status. *)
let run (m : t) : int = finish (fun () -> while true do step m done)
(*e: function [[Machine.run]] *)

(*s: function [[Machine.run_by]] *)
(* [run_by m native]: run, native first running from pc what it can: the
 * same instructions, run by another (tiny-machine, through t-IX's
 * microcpu call), up to one it leaves to step (a device's call, one
 * that faults, or the end of its own count). *)
let run_by (m : t) (native : t -> unit) : int =
  finish (fun () -> while true do native m; step m done)
(*e: function [[Machine.run_by]] *)

(*s: globals [[Machine]] JIT *)
(* The machine's JIT, when the build has one (jit/arm32/), which sets
 * this: for a machine, and whether to check the code (-jit-check),
 * run_by's native, or None where it cannot make code; and what it did,
 * said (-count). *)
let jit : (t -> bool -> (t -> unit) option) option ref = ref None
let jit_counts : (unit -> string) ref = ref (fun () -> "")
(*e: globals [[Machine]] JIT *)

(*s: function [[Machine.counted]] *)
(* [counted m]: run, and the instructions it ran (the one that stopped it
 * not counted), by opcode (Opcode.code's index). A run is the same each
 * time, to the instruction, when its input is (micro/tests/speed.sh,
 * micro/tests/measure.sh). A loop of its own, so that run pays nothing
 * for the count. *)
let counted (m : t) : int * int array =
  let n = Array.make (Array.length m.ops) 0 in
  let status =
    finish (fun () ->
        while true do
          let w = opcode m m.pc in
          step m;
          n.(w) <- n.(w) + 1
        done)
  in
  (status, n)
(*e: function [[Machine.counted]] *)
(*e: micro/machine/Machine.ml *)
