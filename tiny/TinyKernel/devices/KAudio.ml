(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* testing:
 * OCaml builds this file too, on the host, where its sounds are tested
 * without a machine (tests/KAudio_tests/Host.ml)
 *)


let per_ms = 8

(* Fixed point, and no division in a sample (tiny-machine divides by a
 * routine, a hundred instructions): the phase is in 65,536ths of a
 * period, to which a sample adds its step; the step is in 256ths of
 * those (a Hz is 8.192 of them a sample), so that a slide moves it a
 * little at each sample; the amplitude is in 65,536ths, and its first
 * 16 samples rise from nothing (2 ms: a sound that starts at its full
 * volume clicks). A noise is a random value at each period, by a
 * congruential generator. *)
(* a tone: its wave, its pitch from hz to to_hz, its samples, its
 * volume (TinyLibPlayground's names for the waves; t_: the labels are
 * one name space; old: eight ints in a row to mix) *)
type wave = Square | Triangle | Sawtooth | Noise
type tone =
  { t_wave : wave; t_hz : int; t_to_hz : int; t_samples : int;
    t_volume : int }

let mix (caps : < Kcap.sound; .. >) ring size at (t : tone) =
  let n = max 1 t.t_samples and wave = t.t_wave and hz = t.t_hz
  and to_hz = t.t_to_hz and volume = t.t_volume in
  let step0 = hz * 8192 / 1000 * 256 in
  let dstep = ((to_hz * 8192 / 1000 * 256) - step0) / n in
  let damp = volume * 65536 / n in
  let phase = ref 0 and step = ref step0 and amp = ref (volume * 65536)
  and noise = ref 1 in
  (* each sample at ring + (at + i) land (size - 1), within the ring's
   * size bytes: checked once, the samples' bytes not (analyze.dl) *)
  KRaw.inside KRaw.ring_area ring size;
  for i = 0 to n - 1 do
    let v = if i < 16 then ((!amp lsr 16) * i) lsr 4 else !amp lsr 16 in
    let q = !phase land 0xffff in
    let x =
      match wave with
      | Square -> if q < 32768 then v else - v
      | Triangle ->
          let t = (q * 4 * v) lsr 16 in
          if t < 2 * v then t - v else (3 * v) - t
      | Sawtooth -> ((q * 2 * v) lsr 16) - v
      | Noise -> ((((!noise lsr 16) land 255) * 2 * v) lsr 8) - v in
    let r = ring + ((at + i) land (size - 1)) in
    let b = KRaw.unsafe_peekb caps KRaw.ring_area r in
    let y = (if b > 127 then b - 256 else b) + x in
    KRaw.unsafe_pokeb caps KRaw.ring_area r
      ((if y > 127 then 127 else if y < -128 then -128 else y) land 255);
    let next = (!phase + (!step lsr 8)) land 0xffffff in
    if next lsr 16 <> !phase lsr 16 then
      noise := ((!noise * 69069) + 1) land 0xffffff;
    phase := next;
    step := !step + dstep;
    amp := !amp - damp
  done

(* a sound of a message: a tone, or samples *)
type sound = Tone of tone | Samples of string

let sound_length snd =
  match snd with Tone t -> t.t_samples | Samples s -> String.length s

(* samples added to the ring as a tone's are *)
let add_samples caps ring size at s =
  KRaw.inside KRaw.ring_area ring size;     (* as mix's *)
  for i = 0 to String.length s - 1 do
    let r = ring + ((at + i) land (size - 1)) in
    let b = KRaw.unsafe_peekb caps KRaw.ring_area r and x = Char.code s.[i] in
    let y = (if b > 127 then b - 256 else b) + (if x > 127 then x - 256 else x) in
    KRaw.unsafe_pokeb caps KRaw.ring_area r
      ((if y > 127 then 127 else if y < -128 then -128 else y) land 255)
  done

let mix_sound (caps : < Kcap.sound; .. >) ring size at snd =
  match snd with
  | Tone t -> mix caps ring size at t
  | Samples s -> add_samples caps ring size at s

exception Bad_sound

(* a tone's message is 11 bytes: s, then five numbers of 16 bits, the
 * low byte first (TinyLibDraw's); samples' is p, their number, then
 * them *)
let sounds s =
  let num i = Char.code s.[i] + (256 * Char.code s.[i + 1]) in
  let rec from i =
    if i = String.length s then []
    else if i + 3 <= String.length s && s.[i] = 'p'
            && i + 3 + num (i + 1) <= String.length s then
      Samples (String.sub s (i + 3) (num (i + 1))) :: from (i + 3 + num (i + 1))
    else if i + 11 > String.length s || s.[i] <> 's' then raise Bad_sound
    else begin
      let wave = num (i + 1) and hz = num (i + 3) and to_hz = num (i + 5)
      and ms = num (i + 7) and volume = num (i + 9) in
      if wave > 3 || hz > 4000 || to_hz > 4000 || ms > 1000 || volume > 127 then
        raise Bad_sound;

      (* (the wave's number, 0 to 3, a variant here) *)
      Tone { t_wave = (match wave with
                       | 0 -> Square | 1 -> Triangle | 2 -> Sawtooth
                       | _ -> Noise);
             t_hz = hz; t_to_hz = to_hz; t_samples = ms * per_ms;
             t_volume = volume }
      :: from (i + 11)
    end in
  from 0
