(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See KDevices.mli *)

(*****************************************************************************)
(* The screen and the mouse (KGraphics.ml draws) *)
(*****************************************************************************)

(* The screen is tiny-machine's 1024 by 768 bytes. The images live in the
 * two megabytes below it, and in what the screen leaves of its own
 * megabyte. (Most of the 3 MB below those, from 10 MB, is unused; it could be
 * the images' too. Trying it once changed the recorded paint session's
 * screen, which was taken for a bug: it was paint's ball, which moves
 * with the clock, ending elsewhere because the kernel's work took
 * another time.) The font is the machine's
 * (kfont.s, in the image: fonts/plan9.font), its first face made a mask
 * at the boot. A program opens
 * /dev/draw for a connection, whose image 0 is the screen, and writes
 * messages; no pixel is in its partition. *)
let screen : KGraphics.image =
  { r = KGraphics.rect 0 0 1024 768; at = 0xf00000; repl = false }
(* the font, made by init, which has the caps (old: when the module was
 * loaded, before any cap) *)
let made_font : KGraphics.image option ref = ref None
let font () = Option.get !made_font
(* the mouse's look a program asks for (www, over a link) is written to
 * the machine's mouse word, which the host shows *)
let init (caps : < Kcap.device; Kcap.screen; .. >) =
  KGraphics.cursor_hook :=
    (fun kind -> KMachine.dev_set caps KMachine.mouse_dev 0 kind);
  KGraphics.arena 0xd00000 0x200000;
  (* old: 0xf4b000 0xb4000, after 640 by 480 *)
  KGraphics.free 0xfc0000 0x3f000;
  made_font :=
    Some
      (KGraphics.font_mask caps (KMachine.k_font ()) (KMachine.k_font_size ())
         (KGraphics.alloc 16384))

(* the mouse: a box the kernel writes (x, y, the buttons, a word each)
 * when the machine's word changed; the clock: the timer's interrupts
 * counted *)
let mouse : KFiles.box = { last = ""; fresh = false; posters = 1 }
let ticks = ref 0

(* the date: the boot's, and the seconds since, 400 ticks each *)
let date caps = KMachine.dev_get caps KMachine.date_dev 0 + (!ticks / 400)

(* the earliest time a waiting process asked to be told of (0: none) *)
let alarm = ref 0

(* the machine's time (k_clock's 30 bits) at the last tick counted *)
let counted = ref 0

(* The speaker (plan_tiny_audio.md): tiny-machine plays the ring, 8,192
 * samples, 8,000 a second, and silences what it played. Each open of
 * /dev/audio is a voice: a program writes messages, each a sound or
 * samples (KAudio.mli), which the kernel makes into the ring,
 * added to what is there already, so two programs are heard at once and
 * neither waits for the other. A voice's sounds follow one another: the
 * next one goes where the last ended, or, when the speaker passed it, a
 * little ahead of the speaker ([lead], 5 ms, more than a write takes to
 * start); a write waits until all its sounds fit, a ring (a second)
 * ahead of the speaker at most. *)
let ring = 8192
let lead = 40
let played caps = KMachine.dev_get caps KMachine.speaker_dev 0
let speak caps (v : KFiles.voice) sounds =
  let now = played caps in
  if (v.ahead - now) land 0x3fffffff > ring then
    v.ahead <- (now + lead) land 0x3fffffff;
  let total =
    List.fold_left (fun acc snd -> acc + KAudio.sound_length snd) 0 sounds in
  let missing = total - (ring - ((v.ahead - now) land 0x3fffffff)) in
  if missing > 0 then missing
  else begin
    List.iter (fun snd ->
      KAudio.mix_sound caps KMachine.ring_at ring v.ahead snd;
      v.ahead <- (v.ahead + KAudio.sound_length snd) land 0x3fffffff) sounds;
    0
  end
