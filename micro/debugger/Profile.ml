(*s: micro/debugger/Profile.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * Where the time goes, in the modules loaded: a sampling profiler. While
 * it is on, each trap of the timer notes the pc of the code it stopped
 * (Trap.samples), and the timer comes more often, so that a short
 * function is seen too. The pcs are then given the names of their
 * functions, which the loader keeps in memory (Load.name). The IDE shows
 * the result in the code itself (Ide.heat).
 *
 *     Profile.start ()          the samples from now on
 *     Mandelbrot.view           some work
 *     Profile.stop ()           - : int = 812, the samples
 *     Profile.report ()         ["31% Mandelbrot.iterate"; ...]
 *
 * dropped:
 * Against micro-machine -profile, which counts each instruction from
 * outside: these are samples, of what runs under the timer only
 * (commands, the applications' functions, the threads), and the
 * collector and the image's functions (the compiler's) are not seen.
 *)

(*****************************************************************************)
(* Sampling *)
(*****************************************************************************)

(*s: variables [[Profile]] *)
(* The samples kept at most, and the instructions between two: some
 * 6 s of work at micro-machine's speed. *)
let most : int = 16384
let period : int = 50_000

(* Each stop's number, so that the IDE colors its modules again. *)
let generation_ : int ref = ref 0
let generation () : int = !generation_
(*e: variables [[Profile]] *)

(*s: functions [[Profile]] start and stop *)
(* [start ()]: the samples from now on, the old ones forgotten. *)
let start () : unit =
  Trap.samples := Array.make most 0;
  Trap.sampled := 0;
  Trap.tick := period

(* [stop ()]: the samples kept, and their number. *)
let stop () : int =
  Trap.tick := 1_000_000;
  incr generation_;
  !Trap.sampled
(*e: functions [[Profile]] start and stop *)

(*****************************************************************************)
(* Names *)
(*****************************************************************************)

(*s: function [[Profile.names]] *)
(* The functions of the modules loaded, by the address of their code:
 * the loader's records, from the last (Load.name). *)
let names () : (int * string) array =
  let read (a : int) (n : int) : string =
    String.init n (fun i -> Char.chr (Mem.peek_byte (a + i))) in
  let rec walk (r : int) (acc : (int * string) list) : (int * string) list =
    if r = 0 then acc
    else
      let f = (Mem.peek (r + 4), read (r + 12) (Mem.peek (r + 8))) in
      walk (Mem.peek r) (f :: acc)
  in
  Array.of_list (List.sort compare (walk (Mem.names ()) []))
(*e: function [[Profile.names]] *)

(*s: function [[Profile.find]] *)
(* The function whose code holds pc: the last that starts before it,
 * found by halves in names, between lo and hi. *)
let rec find (names : (int * string) array) (pc : int) (lo : int) (hi : int)
    : string =
  if hi - lo <= 1 then
    if lo < Array.length names && fst names.(lo) <= pc then snd names.(lo)
    else "(the image)"
  else
    let mid = (lo + hi) / 2 in
    if fst names.(mid) <= pc then find names pc mid hi
    else find names pc lo mid
(*e: function [[Profile.find]] *)

(*****************************************************************************)
(* Results *)
(*****************************************************************************)

(*s: function [[Profile.counts]] *)
(* Each function's samples, the most first. *)
let counts () : (string * int) list =
  let names = names () and t = Hashtbl.create 64 in
  for i = 0 to !Trap.sampled - 1 do
    let f = find names (!Trap.samples).(i) 0 (Array.length names) in
    let n = match Hashtbl.find_opt t f with Some n -> n | None -> 0 in
    Hashtbl.replace t f (n + 1)
  done;
  Hashtbl.fold (fun f n acc -> (f, n) :: acc) t []
  |> List.sort (fun (_, a) (_, b) -> compare b a)
(*e: function [[Profile.counts]] *)

(*s: function [[Profile.report]] *)
(* [report ()]: the functions that took 1% of the samples or more, each
 * with its share. *)
let report () : string list =
  let total = max 1 !Trap.sampled in
  counts ()
  |> List.filter (fun (_, n) -> n * 100 >= total)
  |> List.map (fun (f, n) -> string_of_int (n * 100 / total) ^ "% " ^ f)
(*e: function [[Profile.report]] *)

(*s: function [[Profile.shares]] *)
(* The share of the samples of each function, in percent, the most
 * first: the IDE's heat (Ide.heat). *)
let shares () : (string * int) list =
  let total = max 1 !Trap.sampled in
  List.map (fun (f, n) -> (f, n * 100 / total)) (counts ())
(*e: function [[Profile.shares]] *)
(*e: micro/debugger/Profile.ml *)
