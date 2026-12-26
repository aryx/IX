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
 * registers; the two modes, the traps and eret; the timer and its
 * interrupts, so a loop that never ends hangs u-IX; base and bound and
 * the pages; the cores; the sound's voices, mixed, the speaker here
 * taking one stream; the network's card, the device carrying IP's
 * packets themselves, to and from the host's end of the wire
 * (peer/Peer); and the front ends in a browser and on a socket, u-IX's
 * window being tiny-machine's (Display).
 *)

(*****************************************************************************)
(* The machine's state *)
(*****************************************************************************)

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

type t = {
  mem : Word.mem;  (* the host's: bytes, or tiny-machine's own memory *)
  mutable pc : int;
  mutable sp : int;
  mutable fp : int;
  limit : int;  (* the stack's bottom, a fourth of the memory up *)
  ops : Opcode.t array;
  trace : bool;
  mutable disk : bytes;  (* its sectors, empty when none *)
  (* The host, which the machine reaches only through these, so that
   * any host can run it (hosts/): *)
  mutable put : char -> unit;  (* a byte to the console *)
  mutable get : unit -> int;  (* the console's next byte, -1 at its end *)
  mutable say : string -> unit;  (* the machine's own messages *)
  mutable written : int -> unit;  (* the disk's sector at that offset *)
  mutable show : int -> unit;  (* the screen's pixels, at that address
                                * (pixels()) until it returns *)
  mutable wait : int -> event;  (* the next event, in ms at most *)
  mutable send : string -> unit;  (* a packet to the network *)
  mutable receive : int -> string;  (* the next one, in ms at most, or "" *)
  mutable time : unit -> int;  (* the seconds since 2000-01-01 UTC *)
  mutable hear : string -> unit;  (* samples to the speaker *)
  mutable millis : unit -> int;  (* the host's clock, in ms *)
  mutable due : int;  (* when the speaker ends what it was given, in
                       * samples of the clock (8 a ms) *)
  mutable date : int * int;  (* the clock's last read: its days, seconds *)
  mutable event : event;  (* the last one *)
  mutable entry : int;  (* the kernel's entry: a word the kernel sets *)
  mutable names : int;  (* the loader's table of names, for a profile *)
  mutable width : int;  (* the screen's, the host's choice (1024 by 768) *)
  mutable height : int;
  mutable screen : int;  (* the address last shown, 0 if none *)
  (* What a store in the mailbox does: mail(), but for a machine whose
   * devices are another's, which stops there (tiny-machine's MicroCPU,
   * -jit-check's twin). *)
  mutable post : t -> int -> unit;
}

(* The machine stopped, its status. *)
exception Stop of int

(* Raised by the host in a device's call (the console's read, the
 * events' wait): the machine stops before the instruction that called
 * it, which runs again when the machine resumes. run raises it. *)
exception Pause

let fail (m : t) (msg : string) : 'a =
  m.say ("micro-machine: " ^ msg ^ " at pc " ^ string_of_int m.pc ^ "\n");
  raise (Stop 3)

(*****************************************************************************)
(* Words, ints and the stack *)
(*****************************************************************************)

(* A word, its address checked (Word does not). *)
let get (m : t) (a : int) : int =
  if a < 0 || a + 4 > Word.size m.mem then fail m "bad address";
  Word.load m.mem a

let set (m : t) (a : int) (w : int) : unit =
  if a < 0 || a + 4 > Word.size m.mem then fail m "bad address";
  Word.store m.mem a w

(* A comparison's result: the word 1 or 0. *)
let of_bool (b : bool) : int = if b then 1 else 0

let push (m : t) (w : int) : unit =
  m.sp <- m.sp - 4;
  if m.sp < m.limit then fail m "stack overflow";
  set m m.sp w

let pop (m : t) : int =
  let w = get m m.sp in
  m.sp <- m.sp + 4;
  w

(*****************************************************************************)
(* The devices *)
(*****************************************************************************)

(* The disk's sectors, in bytes. *)
let sector_size : int = 1024

(* A packet's bytes at most, received. *)
let packet_size : int = 2048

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

(* The sector s, between the disk and the memory at a. *)
let sector (m : t) (s : int) (a : int) (write : bool) : int =
  let n = Bytes.length m.disk / sector_size in
  if s < 0 || s >= n then fail m ("no sector " ^ string_of_int s);
  if a < 0 || a + sector_size > Word.size m.mem then fail m "bad address";
  let d = s * sector_size in
  if write then (Word.to_bytes m.mem a m.disk d sector_size; m.written d)
  else Word.of_bytes m.disk d m.mem a sector_size;
  0

let io (m : t) (dev : int) (op : int) (a : int) (b : int) : int =
  match (dev, op) with
  | 0, 0 -> raise (Stop a)
  | 0, 1 ->
      m.put (Char.chr (a land 0xff));
      0
  | 0, 2 -> m.get ()
  | 1, 2 -> m.limit
  | 1, 3 -> Word.size m.mem
  | 1, 6 -> m.entry
  | 1, 7 ->
      m.entry <- a;
      0
  | 1, 8 -> m.names
  | 1, 9 ->
      m.names <- a;
      0
  | 2, 0 -> sector m a b false
  | 2, 1 -> sector m a b true
  | 2, 2 -> Bytes.length m.disk / sector_size
  | 3, 0 -> m.width
  | 3, 1 -> m.height
  | 3, 2 ->
      if a < 0 || a + (m.width * m.height) > Word.size m.mem then
        fail m "bad address";
      m.screen <- a;
      m.show a;
      0
  | 4, 0 ->
      m.event <- m.wait a;
      kind m.event
  | 4, _ -> field m.event op
  | 5, 0 ->
      if a < 0 || b < 0 || a + b > Word.size m.mem then fail m "bad address";
      m.send (Word.sub m.mem a b);
      0
  | 5, 1 ->
      let p = m.receive b in
      let n = min (String.length p) packet_size in
      if a < 0 || a + n > Word.size m.mem then fail m "bad address";
      Word.of_string p 0 m.mem a n;
      n
  | 6, 0 ->
      let t = m.time () in
      m.date <- (t / 86400, t mod 86400);
      fst m.date
  | 6, 1 -> snd m.date
  (* 29 bits, so that it is an int of u-ML and never below 0 *)
  | 6, 2 -> m.millis () land 0x1fffffff
  | 7, 0 ->
      if a < 0 || b < 0 || a + b > Word.size m.mem then fail m "bad address";
      let now = 8 * m.millis () in
      if b > 0 then (m.hear (Word.sub m.mem a b); m.due <- max now m.due + b);
      max 0 (m.due - now)
  | _ -> fail m ("no device " ^ string_of_int dev ^ ", " ^ string_of_int op)

(* The message at a, given to its device: its four words, from a up, are
 * b, a, the operation and the device, in whose place the answer goes. *)
let mail (m : t) (a : int) : unit =
  let r = io m (get m (a + 12)) (get m (a + 8)) (get m (a + 4)) (get m a) in
  set m (a + 12) (Word.word r)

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

(*****************************************************************************)
(* An instruction *)
(*****************************************************************************)

(* The second operand: the instruction's own, x, or when x is 0 the
 * word on top. *)
let second (m : t) (x : int) : int = if x <> 0 then x else pop m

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
     | Opcode.Div | Opcode.Mod when b = 0 -> fail m "division by zero"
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

(* CMP's: the n bytes at a and at b, as memcmp, the word -1, 0 or 1;
 * unchecked, as FILL. *)
let rec compare_bytes (m : t) (a : int) (b : int) (n : int) : int =
  if n = 0 then 0
  else
    let ca = Word.byte m.mem a in
    let cb = Word.byte m.mem b in
    match () with
    | _ when ca < cb -> -1
    | _ when ca > cb -> 1
    | _ -> compare_bytes m (a + 1) (b + 1) (n - 1)

let ext : int = Opcode.code Opcode.Ext

(* The opcode of the instruction at pc, after its EXT if it has one. *)
let opcode (m : t) (pc : int) : int =
  let w = get m pc land 0xff in
  if w = ext then get m (pc + 4) land 0xff else w

let step (m : t) : unit =
  let pc = m.pc in
  let w = get m pc in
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
  let w = w land 0xff in
  if w >= Array.length m.ops then fail m "bad opcode";
  let op = m.ops.(w) in
  if m.trace then
    m.say
      (string_of_int pc ^ " " ^ Opcode.name op ^ " " ^ string_of_int x ^ "\n");
  m.pc <- next;
  match op with
  | Opcode.Const -> push m x
  | Opcode.Local -> push m (get m (m.fp - (4 * (x + 1))))
  | Opcode.Setlocal -> set m (m.fp - (4 * (x + 1))) (pop m)
  | Opcode.Global -> push m (get m x)
  | Opcode.Setglobal -> store m pc 1 x (pop m)
  | Opcode.Pop -> m.sp <- m.sp + (4 * x)
  | Opcode.Dup -> push m (get m m.sp)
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
  | Opcode.Fill ->
      let c = pop m in
      let n = pop m in
      let i = pop m in
      let s = pop m in
      if n > 0 then Word.fill m.mem (s + i + x) n c
  | Opcode.Cmp ->
      let n = pop m in
      let b = pop m in
      let a = pop m in
      push m (compare_bytes m (a + x) (b + x) n)
  | Opcode.Ext -> fail m "an EXT after an EXT"
  | Opcode.Storeb ->
      let c = pop m in
      let i = pop m in
      let s = pop m in
      Word.set_byte m.mem (s + i + x) c
  | Opcode.Add | Opcode.Sub | Opcode.Mul | Opcode.Div | Opcode.Mod
  | Opcode.And | Opcode.Or | Opcode.Xor | Opcode.Lsl | Opcode.Lsr
  | Opcode.Asr | Opcode.Eq | Opcode.Ne | Opcode.Lt | Opcode.Le | Opcode.Gt
  | Opcode.Ge ->
      binary m op x
  | Opcode.Neg -> push m (Word.word (-pop m))
  (* (a distance from the instruction, in words) *)
  | Opcode.Jump -> m.pc <- pc + (4 * x)
  | Opcode.Jumpz -> if pop m = 0 then m.pc <- pc + (4 * x)
  | Opcode.Jumpnz -> if pop m <> 0 then m.pc <- pc + (4 * x)
  | Opcode.Jumpi -> m.pc <- pop m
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
  | Opcode.Sp -> push m m.sp
  | Opcode.Setsp -> m.sp <- pop m
  | Opcode.Fp -> push m m.fp
  | Opcode.Setfp -> m.fp <- pop m
  | Opcode.Blit ->
      let n = pop m in
      let dst = pop m in
      let src = pop m in
      if src < 0 || dst < 0 || n < 0 || n > Word.size m.mem - max src dst
      then fail m "bad address";
      Word.blit m.mem src dst n

(*****************************************************************************)
(* An image, and its run *)
(*****************************************************************************)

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
    send = (fun _ -> ()); receive = (fun _ -> ""); time = (fun () -> 0);
    hear = (fun _ -> ()); millis = (fun () -> 0); due = 0;
    date = (0, 0); event = End; entry = 0; names = 0; width = 1024;
    height = 768; screen = 0; post = mail }

(* The machine as a file, [state m], and the machine of such a file, as
 * it was, [resume s trace]: the 4 registers and the screen's (its size, its
 * address), the table of names, then the memory. The disk is apart, the
 * host's: the same file as then. *)
let registers : int = 8

let state (m : t) : string =
  let r = Word.make (4 * registers) in
  List.iteri (fun i w -> Word.store r (4 * i) w)
    [ m.pc; m.sp; m.fp; m.entry; m.width; m.height; m.screen; m.names ];
  Word.sub r 0 (4 * registers) ^ Word.sub m.mem 0 (Word.size m.mem)

let resume (s : string) (trace : bool) : t =
  let n = 4 * registers in
  let r = Word.make n in
  Word.of_string s 0 r 0 n;
  let m = create ((String.length s - n) / (1024 * 1024)) "" trace in
  Word.of_string s n m.mem 0 (String.length s - n);
  { m with pc = Word.load r 0; sp = Word.load r 4; fp = Word.load r 8;
    entry = Word.load r 12; width = Word.load r 16; height = Word.load r 20;
    screen = Word.load r 24; names = Word.load r 28 }

(* [pixels m a]: the screen's pixels at the address a. *)
let pixels (m : t) (a : int) : string = Word.sub m.mem a (m.width * m.height)

(* The screen last shown, if any, shown again: by a host on resuming. *)
let show_again (m : t) : unit = if m.screen <> 0 then m.show m.screen

let finish (m : t) (loop : unit -> unit) : int =
  try
    loop ();
    0
  with
  | Stop n -> n
  | Invalid_argument _ -> (try fail m "bad address" with Stop n -> n)

(* [run m]: the instructions until the console's exit (the program's
 * status: micro-ml's images exit with 2 on an uncaught
 * exception), or a fault (3, said); the status. *)
let run (m : t) : int = finish m (fun () -> while true do step m done)

(* [run_by m native]: run, native first running from pc what it can: the
 * same instructions, run by another (tiny-machine, through t-IX's
 * microcpu call), up to one it leaves to step (a device's call, one
 * that faults, or the end of its own count). *)
let run_by (m : t) (native : t -> unit) : int =
  finish m (fun () -> while true do native m; step m done)

(* The machine's JIT, when the build has one (jit/arm32/), which sets
 * this: for a machine, and whether to check the code (-jit-check),
 * run_by's native, or None where it cannot make code; and what it did,
 * said (-count). *)
let jit : (t -> bool -> (t -> unit) option) option ref = ref None
let jit_counts : (unit -> string) ref = ref (fun () -> "")

(* [counted m]: run, and the instructions it ran (the one that stopped it
 * not counted), by opcode (Opcode.code's index). A run is the same each
 * time, to the instruction, when its input is (micro/tests/speed.sh,
 * micro/tests/measure.sh). A loop of its own, so that run pays nothing
 * for the count. *)
let counted (m : t) : int * int array =
  let n = Array.make (Array.length m.ops) 0 in
  let status =
    finish m (fun () ->
        while true do
          let w = opcode m m.pc in
          step m;
          n.(w) <- n.(w) + 1
        done)
  in
  (status, n)
