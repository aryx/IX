(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Machine.mli
 *)

(* What the user does, as the host gives it: a key's byte, the mouse
 * at x y with its buttons (1 left, 2 middle, 4 right), nothing in the
 * time waited, or the end of the input. *)
type event = Key of int | Mouse of int * int * int | Timeout | End

type t = {
  mem : bytes;
  mutable pc : int;
  mutable sp : int;
  mutable fp : int;
  mutable trap : int;
  mutable hp : int;
  mutable hl : int;
  limit : int;
  hook : int;
  mutable in_hook : bool;
  ops : Opcode.t array;
  trace : bool;
  mutable disk : bytes;  (* its sectors, empty when none *)
  (* The host, which the machine reaches only through these, so that
   * any host can run it (unix/, tiny/): *)
  mutable put : char -> unit;  (* a byte to the console *)
  mutable get : unit -> int;  (* the console's next byte, -1 at its end *)
  mutable say : string -> unit;  (* the machine's own messages *)
  mutable written : int -> unit;  (* the disk's sector at that offset *)
  mutable show : string -> unit;  (* a screen's pixels *)
  mutable wait : int -> event;  (* the next event, in ms at most *)
  mutable event : event;  (* the last one *)
  mutable entry : int;  (* the kernel's entry: a word the kernel sets *)
  mutable width : int;  (* the screen's, the host's choice (1024 by 768) *)
  mutable height : int;
  mutable screen : int;  (* the address last shown, 0 if none *)
}

exception Stop of int
exception Pause

let fail (m : t) (msg : string) : 'a =
  m.say ("micro-machine: " ^ msg ^ " at pc " ^ string_of_int m.pc ^ "\n");
  raise (Stop 3)

(*****************************************************************************)
(* Words, ints and the stack *)
(*****************************************************************************)

(* A word, its address checked (Word does not). *)
let get (m : t) (a : int) : int =
  if a < 0 || a + 4 > Bytes.length m.mem then fail m "bad address";
  Word.load m.mem a

let set (m : t) (a : int) (w : int) : unit =
  if a < 0 || a + 4 > Bytes.length m.mem then fail m "bad address";
  Word.store m.mem a w

(* The word of the int n, n kept to 30 bits. *)
let of_int (n : int) : int = Word.word ((n lsl 1) lor 1)

let to_int (w : int) : int = w asr 1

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

let pop_int (m : t) : int = to_int (pop m)

(*****************************************************************************)
(* Blocks *)
(*****************************************************************************)

let header (size : int) (tag : int) : int = (size lsl 10) lor tag

(* f, the closure at the address a, called with the int n as by CALL,
 * and run to its return; its result dropped. The return address 1 is
 * no instruction's: RET to it ends the run. No handler of the caller's
 * catches what f raises. *)
let callback (m : t) (step : t -> unit) (a : int) (n : int) : unit =
  let pc = m.pc and trap = m.trap in
  m.trap <- 0;
  push m (of_int n);
  push m (get m a);
  push m 1;
  push m m.fp;
  m.fp <- m.sp;
  m.pc <- get m (get m a);
  while m.pc <> 1 do step m done;
  m.sp <- m.sp + 4;
  m.pc <- pc;
  m.trap <- trap

(* A block of size fields after its header, at hp. When it does not fit
 * under hl, the collector's refill (the image's hook) is called with
 * the words wanted; it collects or moves hp and hl to a free range. The
 * values the block will hold are still on the stack then, so the
 * collector sees them. The collector itself must not allocate. *)
let alloc (m : t) (step : t -> unit) (size : int) (tag : int) : int =
  let words = size + 1 in
  if m.in_hook then fail m "the collector allocated";
  if m.hp + (4 * words) > m.hl && m.hook <> 0 then begin
    m.in_hook <- true;
    callback m step m.hook words;
    m.in_hook <- false
  end;
  if m.hp + (4 * words) > m.hl then
    fail m ("out of memory, for " ^ string_of_int words ^ " words");
  let b = m.hp in
  m.hp <- m.hp + (4 * words);
  set m b (header size tag);
  b + 4

let size_of (m : t) (v : int) : int = (get m (v - 4) lsr 10) land 0xfffff
let tag_of (m : t) (v : int) : int = get m (v - 4) land 0xff

let string_of (m : t) (s : int) : string =
  String.init (to_int (get m s)) (fun i -> Bytes.get m.mem (s + 4 + i))

(*****************************************************************************)
(* The devices *)
(*****************************************************************************)

let sector_size : int = 1024

(* The event's kind for IO, and its numbers. *)
let kind (e : event) : int =
  match e with Timeout -> 0 | Key _ -> 1 | Mouse _ -> 2 | End -> -1

let field (e : event) (op : int) : int =
  match (e, op) with
  | Key k, 1 -> k
  | Mouse (x, _, _), 2 -> x
  | Mouse (_, y, _), 3 -> y
  | Mouse (_, _, b), 4 -> b
  | _ -> 0

(* The sector s, between the disk and the memory at a. *)
let sector (m : t) (s : int) (a : int) (write : bool) : int =
  let n = Bytes.length m.disk / sector_size in
  if s < 0 || s >= n then fail m ("no sector " ^ string_of_int s);
  if a < 0 || a + sector_size > Bytes.length m.mem then fail m "bad address";
  let d = s * sector_size in
  if write then begin
    Bytes.blit m.mem a m.disk d sector_size;
    m.written d
  end
  else Bytes.blit m.disk d m.mem a sector_size;
  0

let io (m : t) (dev : int) (op : int) (a : int) (b : int) : int =
  match (dev, op) with
  | 0, 0 -> raise (Stop a)
  | 0, 1 ->
      m.put (Char.chr (a land 0xff));
      0
  | 0, 2 -> m.get ()
  | 1, 0 -> m.hp
  | 1, 1 -> m.hl
  | 1, 2 -> m.limit
  | 1, 3 -> Bytes.length m.mem
  | 1, 4 ->
      m.hp <- a;
      0
  | 1, 5 ->
      m.hl <- a;
      0
  | 1, 6 -> m.entry
  | 1, 7 ->
      m.entry <- a;
      0
  | 2, 0 -> sector m a b false
  | 2, 1 -> sector m a b true
  | 2, 2 -> Bytes.length m.disk / sector_size
  | 3, 0 -> m.width
  | 3, 1 -> m.height
  | 3, 2 ->
      if a < 0 || a + (m.width * m.height) > Bytes.length m.mem then
        fail m "bad address";
      m.screen <- a;
      m.show (Bytes.sub_string m.mem a (m.width * m.height));
      0
  | 4, 0 ->
      m.event <- m.wait a;
      kind m.event
  | 4, _ -> field m.event op
  | _ -> fail m ("no device " ^ string_of_int dev ^ ", " ^ string_of_int op)

(*****************************************************************************)
(* An instruction *)
(*****************************************************************************)

(* Words, not ints: micro-ml tags and untags (machine.md). *)
let arith (m : t) (f : int -> int -> int) : unit =
  let b = pop m in
  let a = pop m in
  push m (Word.word (f a b))

let compare_words (m : t) (f : int -> int -> bool) : unit =
  let b = pop m in
  let a = pop m in
  push m (of_bool (f a b))

let call (m : t) : unit =
  let clo = get m m.sp in
  push m m.pc;
  push m m.fp;
  m.fp <- m.sp;
  m.pc <- get m clo

let raise_ (m : t) (e : int) : unit =
  if m.trap = 0 then begin
    m.say ("uncaught exception " ^ string_of m (get m e) ^ "\n");
    raise (Stop 2)
  end;
  m.sp <- m.trap;
  m.trap <- pop m;
  m.fp <- pop m;
  m.pc <- pop m;
  push m e

let rec step (m : t) : unit =
  let pc = m.pc in
  let w = get m pc in
  if w < 0 || w >= Array.length m.ops then fail m "bad opcode";
  let op = m.ops.(w) in
  let x = get m (pc + 4) in
  if m.trace then
    m.say
      (string_of_int pc ^ " " ^ Opcode.name op ^ " " ^ string_of_int x ^ "\n");
  m.pc <- pc + 8;
  match op with
  | Opcode.Halt -> raise (Stop (pop_int m))
  | Opcode.Const -> push m x
  | Opcode.Local -> push m (get m (m.fp - (4 * (x + 1))))
  | Opcode.Setlocal -> set m (m.fp - (4 * (x + 1))) (pop m)
  | Opcode.Arg -> push m (get m (m.fp + 12))
  | Opcode.Clo -> push m (get m (m.fp + 8))
  | Opcode.Env -> push m (get m (get m (m.fp + 8) + (4 * x)))
  | Opcode.Global -> push m (get m x)
  | Opcode.Setglobal -> set m x (pop m)
  | Opcode.Pop -> m.sp <- m.sp + (4 * x)
  | Opcode.Dup -> push m (get m m.sp)
  | Opcode.Field -> push m (get m (pop m + (4 * x)))
  | Opcode.Setfield ->
      let v = pop m in
      let b = pop m in
      set m (b + (4 * x)) v
  | Opcode.Getidx ->
      let i = pop_int m in
      let b = pop m in
      push m (get m (b + (4 * i)))
  | Opcode.Setidx ->
      let v = pop m in
      let i = pop_int m in
      let b = pop m in
      set m (b + (4 * i)) v
  | Opcode.Getbyte ->
      let i = pop_int m in
      let s = pop m in
      push m (of_int (Char.code (Bytes.get m.mem (s + 4 + i))))
  | Opcode.Fill ->
      let c = pop_int m in
      let n = pop_int m in
      let i = pop_int m in
      let s = pop m in
      for k = s + 4 + i to s + 3 + i + n do
        Bytes.set m.mem k (Char.chr (c land 0xff))
      done (* tiny-ml's Bytes has no fill *)
  | Opcode.Setbyte ->
      let c = pop_int m in
      let i = pop_int m in
      let s = pop m in
      Bytes.set m.mem (s + 4 + i) (Char.chr (c land 0xff))
  | Opcode.Alloc ->
      let n = x lsr 8 in
      let b = alloc m step n (x land 0xff) in
      for i = n - 1 downto 0 do set m (b + (4 * i)) (pop m) done;
      push m b
  | Opcode.Make ->
      let n = to_int (get m (m.sp + 4)) in
      if n < 0 then fail m "a block of negative size";
      let b = alloc m step n x in
      let v = pop m in
      ignore (pop m);
      for i = 0 to n - 1 do set m (b + (4 * i)) v done;
      push m b
  | Opcode.Makestr ->
      let n = to_int (get m m.sp) in
      if n < 0 then fail m "a string of negative length";
      let b = alloc m step (1 + ((n + 3) / 4)) 252 in
      ignore (pop m);
      set m b (of_int n);
      for k = b + 4 to b + 3 + (4 * ((n + 3) / 4)) do
        Bytes.set m.mem k '\000'
      done;
      push m b
  | Opcode.Tag -> push m (of_int (tag_of m (pop m)))
  | Opcode.Size -> push m (of_int (size_of m (pop m)))
  | Opcode.Isint -> push m (pop m land 1)
  | Opcode.Add -> arith m ( + )
  | Opcode.Sub -> arith m ( - )
  | Opcode.Mul -> arith m ( * )
  | Opcode.Div ->
      arith m (fun a b -> if b = 0 then fail m "division by zero" else a / b)
  | Opcode.Mod ->
      arith m (fun a b -> if b = 0 then fail m "division by zero" else a mod b)
  | Opcode.Neg -> push m (Word.word (-pop m))
  | Opcode.And -> arith m ( land )
  | Opcode.Or -> arith m ( lor )
  | Opcode.Xor -> arith m ( lxor )
  | Opcode.Lsl -> arith m (fun a b -> a lsl b)
  | Opcode.Lsr ->
      (* a's 31 bits, unsigned: 1 lsl 30, as Word.word, is a host's int *)
      arith m (fun a b -> ((a land 0x3fffffff) lor (a land (1 lsl 30))) lsr b)
  | Opcode.Asr -> arith m (fun a b -> a asr b)
  | Opcode.Eq -> push m (of_bool (pop m = pop m))
  | Opcode.Ne -> push m (of_bool (pop m <> pop m))
  | Opcode.Lt -> compare_words m ( < )
  | Opcode.Le -> compare_words m ( <= )
  | Opcode.Gt -> compare_words m ( > )
  | Opcode.Ge -> compare_words m ( >= )
  | Opcode.Jump -> m.pc <- x
  | Opcode.Jumpz -> if pop m = 0 then m.pc <- x
  | Opcode.Jumpnz -> if pop m <> 0 then m.pc <- x
  | Opcode.Call -> call m
  | Opcode.Tailcall ->
      let clo = pop m in
      let arg = pop m in
      set m (m.fp + 12) arg;
      set m (m.fp + 8) clo;
      m.sp <- m.fp;
      m.pc <- get m clo
  | Opcode.Ret ->
      let r = pop m in
      m.sp <- m.fp;
      m.fp <- pop m;
      m.pc <- pop m;
      m.sp <- m.sp + 8;
      push m r
  | Opcode.Pushtrap ->
      push m x;
      push m m.fp;
      push m m.trap;
      m.trap <- m.sp
  | Opcode.Poptrap ->
      let r = pop m in
      m.trap <- pop m;
      m.sp <- m.sp + 8;
      push m r
  | Opcode.Raise -> raise_ m (pop m)
  | Opcode.Io ->
      let b = pop_int m in
      let a = pop_int m in
      let op = pop_int m in
      let dev = pop_int m in
      let r =
        try io m dev op a b
        with Pause ->
          (* back to before this instruction: its operands are still
           * there, above sp *)
          m.sp <- m.sp - 16;
          m.pc <- pc;
          raise Pause
      in
      push m (of_int r)
  | Opcode.Peek -> push m (of_int (get m (pop_int m)))
  | Opcode.Poke ->
      let w = pop_int m in
      set m (pop_int m) w
  | Opcode.Peekb -> push m (of_int (Char.code (Bytes.get m.mem (pop_int m))))
  | Opcode.Pokeb ->
      let b = pop_int m in
      Bytes.set m.mem (pop_int m) (Char.chr (b land 0xff))
  | Opcode.Sp -> push m (of_int m.sp)
  | Opcode.Obj -> push m (pop_int m)
  | Opcode.Addr -> push m (of_int (pop m))
  | Opcode.Blit ->
      let n = pop_int m in
      let dst = pop_int m in
      let src = pop_int m in
      if src < 0 || dst < 0 || n < 0 || 4 * n > Bytes.length m.mem - max src dst
      then fail m "bad address";
      Bytes.blit m.mem src m.mem dst (4 * n)

(*****************************************************************************)
(* An image, and its run *)
(*****************************************************************************)

let create (megs : int) (image : string) (trace : bool) : t =
  let size = megs * 1024 * 1024 in
  let mem = Bytes.make size '\000' in
  Bytes.blit_string image 0 mem 0 (String.length image);
  let get0 a = Word.load mem a in
  let limit = size - (size / 4) in
  { mem; pc = get0 4; sp = size; fp = size; trap = 0; hp = get0 0;
    hl = limit; limit; hook = get0 8; in_hook = false; trace;
    ops = Array.of_list (List.map fst Opcode.all); disk = Bytes.make 0 '\000';
    put = (fun _ -> ()); get = (fun () -> -1); say = (fun _ -> ());
    written = (fun _ -> ()); show = (fun _ -> ()); wait = (fun _ -> End);
    event = End; entry = 0; width = 1024; height = 768;
    screen = 0 }

(* A state: the 7 registers and the screen's (its size, its address),
 * then the memory. *)
let registers : int = 10

let state (m : t) : string =
  let r = Bytes.make (4 * registers) '\000' in
  List.iteri (fun i w -> Word.store r (4 * i) w)
    [ m.pc; m.sp; m.fp; m.trap; m.hp; m.hl; m.entry; m.width; m.height;
      m.screen ];
  Bytes.to_string r ^ Bytes.to_string m.mem

let resume (s : string) (trace : bool) : t =
  let n = 4 * registers in
  let r = Bytes.make n '\000' in
  Bytes.blit_string s 0 r 0 n;
  let reg i = Word.load r (4 * i) in
  let m = create ((String.length s - n) / (1024 * 1024)) "" trace in
  Bytes.blit_string s n m.mem 0 (String.length s - n);
  { m with pc = reg 0; sp = reg 1; fp = reg 2; trap = reg 3; hp = reg 4;
    hl = reg 5; entry = reg 6; width = reg 7; height = reg 8;
    screen = reg 9;
    hook = Word.load m.mem 8 }

let shown (m : t) : string =
  if m.screen = 0 then ""
  else Bytes.sub_string m.mem m.screen (m.width * m.height)

let finish (m : t) (loop : unit -> unit) : int =
  try
    loop ();
    0
  with
  | Stop n -> n
  | Invalid_argument _ -> (try fail m "bad address" with Stop n -> n)

let run (m : t) : int = finish m (fun () -> while true do step m done)

(* A loop of its own, so that run pays nothing for the count *)
let counted (m : t) : int * int array =
  let n = Array.make (Array.length m.ops) 0 in
  let status =
    finish m (fun () ->
        while true do
          let w = get m m.pc in
          step m;
          n.(w) <- n.(w) + 1
        done)
  in
  (status, n)
