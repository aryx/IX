(*s: micro/kernel/devices/Speaker.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The speaker's driver, by the machine's device 7: samples of a signed
 * byte each, 8,000 a second, as t-IX's speaker takes them. The host
 * plays them after those given before, and says how many it has not
 * played yet, so that a program keeps the speaker fed a little ahead,
 * and no further: a tenth of a second of sound is 800 samples.
 *
 *     the program   --samples-->  [play]  --device 7-->  the host plays
 *         ^                                                  |
 *         +--------------- how many wait to be played --------+
 *
 * dropped:
 * Against t-IX's speaker (KAudio): its voices, each a program's, mixed
 * by the kernel; and a voice held back when it is a second ahead. u-IX
 * has one program, and a function that plays more than it should only
 * makes its own sound late.
 *)

(*****************************************************************************)
(* The device *)
(*****************************************************************************)

(*s: constant [[Speaker.rate]] *)
(* The samples a second. *)
let rate : int = 8000
(*e: constant [[Speaker.rate]] *)

(*s: function [[Speaker.play]] *)
(* [play a samples]: the samples given to the speaker, after those it
 * has; how many it has not played yet, those included. play a "" only
 * asks. *)
let play (_ : Cap.audio) (samples : string) : int =
  io_ 7 0 (Mem.addr samples + 4) (String.length samples)
(*e: function [[Speaker.play]] *)

(*s: function [[Speaker.tone]] *)
(* [tone a hz ms]: a square wave of hz for ms given to the speaker, as a
 * PC's speaker beeps: a game's sounds, each a tone or a few. *)
let tone (a : Cap.audio) (hz : int) (ms : int) : unit =
  let half = max 1 (rate / (2 * max 1 hz)) in
  let b = Bytes.make (ms * rate / 1000) '\000' in
  for k = 0 to Bytes.length b - 1 do
    Bytes.set b k (if k / half mod 2 = 0 then '\032' else '\224')
  done;
  ignore (play a (Bytes.to_string b))
(*e: function [[Speaker.tone]] *)
(*e: micro/kernel/devices/Speaker.ml *)
