(*s: micro/kernel/Mem.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The machine's memory, word by word and byte by byte, and its heap's
 * words: the one module through which u-IX reads and writes memory
 * without the types' help. Only the kernel's modules use it: the
 * collector (Heap), the loader (Load), the drivers (Disk, Screen).
 *
 * peek, poke, peek_byte, poke_byte, sp, obj and addr are primitives
 * micro-ml compiles to the machine's loads and stores and its SP
 * (Stdlib says what an external is); blit asks its copier, devices 8
 * and 9. The heap's words are the image's header's, its limit device
 * 1's (micro/docs/machine.md). Each of those functions takes one argument,
 * so that the collector can call them without allocating (Heap).
 *
 * A word has 31 bits and an int 30 (one bit is the int's tag). So
 * peek() gives the word's low 30 bits, read as a signed int, and
 * poke() writes an int sign-extended. That is enough for the collector:
 * an address is under 512 MiB, a header's 30 bits are read with lsr
 * and land, and of a word that is not an address only bit 0 is looked
 * at.
 *
 * Stage 1's trial, removed since, wrote the same module for the host,
 * its memory a Bytes.
 *)

(*****************************************************************************)
(* The primitives *)
(*****************************************************************************)

(*s: externals [[Mem]] peek and poke *)
(* [peek a]: the word at the address a, a multiple of 4. *)
external peek : int -> int = "peek"

(* [poke a w]: w written at a. *)
external poke : int -> int -> unit = "poke"
external peek_byte : int -> int = "peekb"
external poke_byte : int -> int -> unit = "pokeb"
(*e: externals [[Mem]] peek and poke *)

(*s: external [[Mem.sp]] *)
(* The stack pointer: the stack's words are from there to size(). *)
external sp : unit -> int = "sp"
(*e: external [[Mem.sp]] *)

(*s: external [[Mem.switch]] *)
(* [switch sp]: the machine goes on with the stack whose sp is the
 * argument, where a switch() left it (Thread), and returns the sp of
 * the stack it left, which a switch to it later resumes: that switch()
 * returns there. Each stack keeps its fp and its innermost exception
 * handler (Compile's switch, a few instructions):
 *
 *     the stack left            the stack taken
 *     | ...         |           | ...         |
 *     | sp taken    |           | (its sp)    |
 *     | fp          |           | fp          |  -> fp
 *     | handler     | <- sp     | handler     |  -> the innermost handler
 *       returned                  sp, the argument
 *)
external switch : int -> int = "switch"
(*e: external [[Mem.switch]] *)

(*s: externals [[Mem]] obj and addr *)
(* [obj a]: the value at the address a, a block's first field; [addr v]:
 * the address of the block v. The loader calls a module it has just
 * written by obj; nothing checks that a block is there. *)
external obj : int -> 'a = "obj"
external addr : 'a -> int = "addr"
(*e: externals [[Mem]] obj and addr *)

(*s: function [[Mem.blit]] *)
(* [blit a b n]: the n bytes at a copied to b, where the two may overlap,
 * by the machine's copier: a copy by peek and poke would lose each
 * word's bit 30. *)
let blit (a : int) (b : int) (n : int) : unit =
  let _ = io_ 8 n a b in ()
(*e: function [[Mem.blit]] *)

(*****************************************************************************)
(* The machine's words *)
(*****************************************************************************)

(*s: functions [[Mem]] heap words *)
(* The heap's words, in the image's header (Prims.hp_word, hl_word,
 * collector_word): micro-ml's code allocates at hp, up to hl, and past
 * hl calls the collector, a closure of the bytes wanted
 * (micro/docs/machine.md). limit, the machine's, is the end of the range
 * the heap may use, and the stack's bottom. *)
let hp () : int = peek 28
let hl () : int = peek 32
let set_hp (a : int) : unit = poke 28 a
let set_hl (a : int) : unit = poke 32 a
let set_collector (f : int -> unit) : unit = poke 8 (addr f)
let limit () : int = io_ 1 2 0 0
(*e: functions [[Mem]] heap words *)

(*s: function [[Mem.size]] *)
(* The memory's size in bytes. *)
let size () : int = io_ 1 3 0 0
(*e: function [[Mem.size]] *)

(*s: functions [[Mem]] kernel entry *)
(* The kernel's entry: a word the machine keeps for the kernel, the
 * address where the boot left what the modules it loads must reach,
 * since they do not see the image's (Command). 0 until set. *)
let entry () : int = io_ 1 6 0 0
let set_entry (a : int) : unit = ignore (io_ 1 7 a 0)
(*e: functions [[Mem]] kernel entry *)

(*s: functions [[Mem]] table of names *)
(* The loader's table of names (Load), another word the machine keeps,
 * for micro-machine -profile. 0 until set. *)
let names () : int = io_ 1 8 0 0
let set_names (a : int) : unit = ignore (io_ 1 9 a 0)

(* The pc that the last trap left, where the code it stopped was. *)
let trapped () : int = io_ 1 10 0 0
(* And its sp, the top of the stack the code it stopped had. *)
let trapped_sp () : int = io_ 1 14 0 0

(* The machine's breakpoints (machine.md): [break a] adds one at a,
 * [unbreak a] removes it, [pass a] has the next trap's return pass the
 * one at a once. *)
let break (a : int) : unit = ignore (io_ 1 11 a 0)
let unbreak (a : int) : unit = ignore (io_ 1 12 a 0)
let pass (a : int) : unit = ignore (io_ 1 13 a 0)

(* The instruction run just before the last breakpoint's trap: the CALL
 * before its return address, or a tail call's jump. *)
let came () : int = io_ 1 15 0 0
(*e: functions [[Mem]] table of names *)

(*****************************************************************************)
(* The threads' table *)
(*****************************************************************************)

(*s: functions [[Mem]] threads table *)
(* The threads' table (Thread), which the collector (Heap) reads to
 * scan each stack: at the stack's area's bottom, under the threads'
 * stacks, where the image's modules and the loaded ones, which do not
 * see each other, both find it. Two words a slot, its sp while it
 * sleeps and its top (0: the slot is free), then the slot that runs.
 * Slot 0 is the first thread, on the machine's own stack. *)
let max_threads : int = 16
let stack_sp (i : int) : int = peek (limit () + (8 * i))
let stack_top (i : int) : int = peek (limit () + (8 * i) + 4)
let set_stack (i : int) (sp : int) (top : int) : unit =
  poke (limit () + (8 * i)) sp;
  poke (limit () + (8 * i) + 4) top
let running () : int = peek (limit () + (8 * max_threads))
let set_running (i : int) : unit = poke (limit () + (8 * max_threads)) i

(* After it and the word of held(), below: the collections made since the
 * boot, which the image's collector counts and a loaded module reads
 * (Usage). *)
let collections () : int = peek (limit () + (8 * max_threads) + 8)
let set_collections (n : int) : unit =
  poke (limit () + (8 * max_threads) + 8) n
(*e: functions [[Mem]] threads table *)

(*s: function [[Mem.top]] *)
(* The stacks. Slot 0's is the upper half of the stack's area; the
 * others' are cut from the lower half, above the table (Thread). The top
 * of slot i's, for i from 1, slot 0's being the memory's end. *)
let top (i : int) : int =
  let bottom = limit () + (8 * (max_threads + 2)) in
  let half = limit () + ((size () - limit ()) / 2) in
  let each = (((half - bottom) / (max_threads - 1)) / 4) * 4 in
  bottom + (i * each)
(*e: function [[Mem.top]] *)

(*****************************************************************************)
(* The traps *)
(*****************************************************************************)

(* What Trap asks of the machine (micro/docs/machine.md). *)

(*s: function [[Mem.floor]] *)
(* The lowest address the stack may reach, past which the machine traps;
 * the answer, the one before. *)
let floor (a : int) : int = io_ 1 4 a 0
(*e: function [[Mem.floor]] *)

(*s: constant [[Mem.reserve]] *)
(* The bytes kept under each stack's floor, for the collector, which
 * may be called when a stack is nearly full (Heap.refill). *)
let reserve : int = 1024
(*e: constant [[Mem.reserve]] *)

(*s: function [[Mem.floor_of]] *)
(* Slot i's floor. *)
let floor_of (i : int) : int =
  (if i = 0 then limit () + ((size () - limit ()) / 2) else top (i - 1))
  + reserve
(*e: function [[Mem.floor_of]] *)

(*s: functions [[Mem]] trap handler *)
(* [set_handler f]: the traps call f, given their cause, whose word is
 * not an int's: addr gives it. A fault's stack is cut first to the
 * innermost exception handler (word 20, Emit.trap_word). *)
let set_handler (f : 'a -> unit) : unit =
  ignore (io_ 1 5 (peek (addr f)) 20)

(* [resume ()] ends the function set_handler was given: the code
 * interrupted goes on. *)
external resume : unit -> 'a = "resume"
(*e: functions [[Mem]] trap handler *)

(*s: functions [[Mem]] critical sections *)
(* How many critical sections there are around the code that runs (Trap):
 * the word after the threads' table, which the image's modules and
 * the loaded ones both find. *)
let held () : int = peek (limit () + (8 * max_threads) + 4)
let set_held (n : int) : unit = poke (limit () + (8 * max_threads) + 4) n
(*e: functions [[Mem]] critical sections *)
(*e: micro/kernel/Mem.ml *)
