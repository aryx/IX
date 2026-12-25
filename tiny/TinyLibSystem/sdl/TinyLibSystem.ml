(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* TinyLibSystem in a window of SDL's (../../TinyLibSystem.mli). It is
 * what tiny-office, tiny-emacs, tiny-www, tiny-calc, tiny-tetris and
 * tiny-play run on, on the host (../../user/sdl/). Its files and
 * processes are the host's: ../unix/'s code, as TinyLibSystemUnix, a
 * copy of ../unix/TinyLibSystem.ml that dune makes (one source, two
 * modules). What tiny-kernel gives a window's program is made here, as
 * tiny-machine makes it.
 *
 * The screen. What a program writes to fd_draw is drawn by
 * tiny-kernel's own drawing, KGraphics.ml, in a screen of KRaw's. The
 * screen is shown in the window (TinyMachineSDL, with tiny-machine's
 * palette) when the program next waits.
 *
 * The keys and the mouse. The window's mouse is the box of fd_mouse,
 * and its keys are the bytes of fd_stdin, made as tiny-machine's window
 * makes them: Alt, or a Mac's Command, is a key's Escape, a key held is
 * typed again, and the wheel gives the arrows. An ENQ written to the
 * console is answered in the box with the window's size, as
 * tiny-windows answers it.
 *
 * The speaker. /dev/audio is the window's sound, as tiny-kernel and
 * tiny-machine make it. Each open is a voice, whose sounds KAudio.ml
 * mixes into a ring, and the clock plays the ring to SDL's queue
 * (TinyMachineSDL's play), as tiny-machine's speaker plays its ring.
 *
 * The wire. A dial to port 70 of 10.0.0.1, tiny-machine's peer
 * (TinyMachinePeer.ml), is answered here as tiny-machine answers it. A
 * request "GET address HTTP/1.0" gets a web page, as HTTP's response,
 * and "img w h address" a picture in the machine's colours; both are
 * fetched by tiny-machine-fetch, with ix's own HTTP and TLS. With
 * TINY_WWW=dir, a copy kept in dir is given when the fetch fails, as
 * tiny-machine -net dir does. The answer's messages are read one at a
 * time, as a link's are. *)

(* The rest of the interface is the host's own: unix/'s calls, as they
 * are, by name in alphabetical order.
 *
 * Each one is named here rather than by include TinyLibSystemUnix
 * because neither mini-ml nor tiny-ml has include, and mini-analyze
 * reads ML with mini-ml's front end. An include would make this file,
 * and with it every window's program as dune links it, unreadable to
 * the analyses (their manifests, Dune_manifest). This file is the
 * host's alone, built by OCaml, but it keeps to their dialect for that.
 * (old: include TinyLibSystemUnix) *)
module U = TinyLibSystemUnix

type pid = int
type fd = int
type status = string
type stat = U.stat = { st_dir : bool; st_size : int }
type seconds = int
type milliseconds = int

let box = U.box
let chdir = U.chdir
let dup2 = U.dup2
let environment = U.environment
let eprint = U.eprint
let exec = U.exec
let exists = U.exists
let exit = U.exit
let fd_draw = U.fd_draw
let fd_mouse = U.fd_mouse
let fd_stderr = U.fd_stderr
let fd_stdin = U.fd_stdin
let fd_stdout = U.fd_stdout
let flush = U.flush
let fork = U.fork
let getcwd = U.getcwd
let getpid = U.getpid
let catch_interrupt = U.catch_interrupt
let interrupted = U.interrupted
let isatty = U.isatty
let is_directory = U.is_directory
let is_executable = U.is_executable
let kill = U.kill
let link = U.link
let links = U.links
let logging = U.logging
let main = U.main
let millis = U.millis
let mkdir = U.mkdir
let mtime = U.mtime
let open_append = U.open_append
let open_in = U.open_in
let open_out = U.open_out
let open_rw = U.open_rw
let pipe = U.pipe
let print = U.print
let read_all = U.read_all
let readdir = U.readdir
let read_file = U.read_file
let read_line = U.read_line
let remove = U.remove
let rename = U.rename
let save = U.save
let seek = U.seek
let seek_end = U.seek_end
let set_executable = U.set_executable
let shell = U.shell
let sleep = U.sleep
let stat = U.stat
let stdin = U.stdin
let time = U.time
let touch = U.touch
let wait = U.wait
let wait_any = U.wait_any
let with_open_append = U.with_open_append
let with_open_in = U.with_open_in
let with_open_out = U.with_open_out
let write_file = U.write_file

module G = KGraphics
module Audio = KAudio
module Peer = TinyMachinePeer
module SDL = TinyMachineSDL

(*****************************************************************************)
(* Descriptors *)
(*****************************************************************************)

(* The window's numbers, fd_stdin's included, for the functions on
 * descriptors below, which are given a number. *)
let n_stdin = 0
let n_draw = 3
let n_mouse = 4

(* What a program writes to its console to ask for its window's size.
 * The size is answered in its mouse's box, as tiny-windows answers
 * it. *)
let enq = "\005"

(* A descriptor that the window makes (the speaker's, a dial's) is a
 * real one of the host's, opened on /dev/null, so that a file opened
 * after it never gets its number. 3 and 4, the drawing's and the
 * mouse's, are taken so at the start. *)
let reserve () : fd = U.number (Unix.openfile "/dev/null" [ Unix.O_RDWR ] 0)
let () =
  let rec take () =
    let n = reserve () in
    if n <= n_mouse then take () else Unix.close (U.fd n) in
  take ()

(*****************************************************************************)
(* The screen *)
(*****************************************************************************)

(* the screen and the sound's ring are this system's memory, as the
 * kernel's: the caps from Kcap.main() once, as the kernel's boot has
 * them, those two alone kept *)
let kcaps = Kcap.main (fun caps -> (caps :> < Kcap.screen; Kcap.sound >))

let width = 1024
let height = 768
let screen_at = 0xf00000
(* The connection to the drawing, made as tiny-kernel makes it: the
 * font at 0x1000 (KDevices' font), and the images' memory in the 2 MB
 * below the screen and after it. A page of www's may have 1 MB of
 * pictures (old: only after the screen, 720 KB then, and Mars' article
 * ended www).
 *
 * The font is tiny-kernel's (plan9.font, Plan 9's), or the file that
 * TINY_FONT names. For example, TINY_FONT=tiny/TinyKernel/fonts/
 * grey.font is Ubuntu Mono with grey edges, and tiny.font the same
 * with each pixel set or not; TINY_FONT=kernels/lib_machine/font1.bin
 * makes the bold and the large of its one face, as before tiny.font.
 *
 * The connection is made at its first use, as the window is. It is a
 * ref, not a lazy value, which mini-ml's dialect lacks, so that
 * mini-analyze reads this file. *)
let made_conn : G.conn option ref = ref None
let conn () : G.conn =
  match !made_conn with
  | Some c -> c
  | None ->
      let font =
        match Sys.getenv_opt "TINY_FONT" with
        | Some file -> In_channel.with_open_bin file In_channel.input_all
        | None -> TinyFont.bits
      in
      Bytes.blit_string font 0 KRaw.mem 0x1000 (String.length font);
      G.arena 0xd00000 0x200000;
      G.free 0xfc0000 0x3f000;
      let (screen : G.image) =
        { r = G.rect 0 0 width height; at = screen_at; repl = false } in
      let c =
        G.connect screen
          (G.font_mask kcaps 0x1000 (String.length font)
             (G.alloc 16384)) in
      made_conn := Some c;
      c

let made_display : SDL.t option ref = ref None
let display () : SDL.t =
  match !made_display with
  | Some d -> d
  | None ->
      let d = SDL.create ~title:(Filename.basename Sys.argv.(0)) in
      made_display := Some d;
      d

(* With TINY_SCREEN=file, the screen is written there as a PPM when the
 * program ends, and a TERM signal ends it, as tiny-machine -screen
 * does. It gives a look without a window, with SDL_VIDEODRIVER=dummy. *)
let () =
  match Sys.getenv_opt "TINY_SCREEN" with
  | Some file ->
      Sys.set_signal Sys.sigterm (Sys.Signal_handle (fun _ -> Stdlib.exit 0));
      at_exit (fun () ->
        Out_channel.with_open_bin file (fun oc ->
          output_string oc (KRaw.ppm width height)))
  | None -> ()

(* Whether the screen was drawn on since it was last shown. *)
let dirty = ref false

(* Shows the screen in the window, if it was drawn on since. *)
let show () =
  if !dirty then begin
    dirty := false;
    let rgb = Bytes.create (3 * width * height) in
    for i = 0 to (width * height) - 1 do
      Bytes.blit_string TinyMachineDevices.colours
        (3 * Char.code (Bytes.get KRaw.mem (screen_at + i)))
        rgb (3 * i) 3
    done;
    (display ()).present width height (Bytes.unsafe_to_string rgb)
  end

(* Does the drawing's messages. A message refused is printed, and the
 * program goes on, as after tiny-kernel's write of /dev/draw, which
 * returns -1 there. *)
let draw s =
  match G.messages kcaps (conn ()) s with
  | () -> dirty := true
  | exception KGraphics.Graphics why ->
      prerr_string ("draw: " ^ why ^ "\n"); dirty := true

(*****************************************************************************)
(* The speaker *)
(*****************************************************************************)

(* The speaker works as tiny-kernel's (TinyKernel.ml's voices) and
 * tiny-machine's (its ring played, then silenced). It is a ring of
 * 8,192 samples in KRaw's memory, where the voices' sounds are added,
 * each from where it stopped or, when the speaker passed that point,
 * from where the speaker is. The host's clock plays the ring, 8,000
 * samples a second, a fifth of a second ahead (fed counts the samples
 * given to SDL so far). A write waits while its sounds would be more
 * than a ring ahead. *)
let ring_at = 0xc00000
let ring = 8192
let fed = ref 0
(* When the speaker started, at the first open of /dev/audio. *)
let started : float option ref = ref None

let feed () =
  match !started with
  | None -> ()
  | Some t0 ->
      let due = int_of_float ((Unix.gettimeofday () -. t0) *. 8000.) + 1600 in
      if due > !fed then begin
        let n = min (due - !fed) ring in
        let b = Bytes.create n in
        for i = 0 to n - 1 do
          let a = ring_at + ((!fed + i) land (ring - 1)) in
          Bytes.set b i (Bytes.get KRaw.mem a);
          Bytes.set KRaw.mem a '\000'
        done;
        fed := due;
        (display ()).play (Bytes.unsafe_to_string b)
      end

let speak (ahead : int ref) s =
  match Audio.sounds s with
  | sounds ->
      let total =
        List.fold_left
          (fun n snd -> n + Audio.sound_length snd) 0 sounds in
      let rec room () =
        feed ();
        if !ahead < !fed then ahead := !fed;
        if total > ring - (!ahead - !fed) then (Unix.sleepf 0.01; room ()) in
      if total <= ring then begin
        room ();
        List.iter
          (fun snd ->
            Audio.mix_sound kcaps ring_at ring !ahead snd;
            ahead := !ahead + Audio.sound_length snd)
          sounds
      end
  | exception Audio.Bad_sound -> ()

(*****************************************************************************)
(* The clock *)
(*****************************************************************************)

(* The machine's seed, as tiny-kernel's is when the machine has none:
 * the clock's ticks, 400 a second, since the program started. *)
let start = Unix.gettimeofday ()
let seed (_ : < Cap.random; .. >) =
  int_of_float ((Unix.gettimeofday () -. start) *. 400.)

(* Returns now, in the milliseconds of millis(). *)
let now () = int_of_float (Unix.gettimeofday () *. 1000.0)

(*****************************************************************************)
(* The keys and the mouse *)
(*****************************************************************************)

(* The mouse, as its box says it: where it is, and its buttons held, a
 * bit each. *)
type pointer = { p_x : int; p_y : int; p_buttons : int }

(* The keys typed and not yet read; the mouse, and whether it changed
 * since it was read; whether the window's size was asked, by an ENQ
 * written. *)
let typed = ref ""
let mouse = ref { p_x = 0; p_y = 0; p_buttons = 0 }
let fresh = ref false
let size_asked = ref false
let keys = SDL.keyboard ()

(* Turns the window's events into keys and the mouse. *)
let pump () =
  if !made_display <> None then begin
    let key byte = typed := !typed ^ String.make 1 (Char.chr byte) in
    let now = Unix.gettimeofday () in
    List.iter (function
      | SDL.Quit -> Stdlib.exit 0
      | SDL.At (x, y) ->
          mouse := { !mouse with p_x = x; p_y = y };
          fresh := true
      | SDL.Button (b, down) ->
          let m = !mouse in
          let held =
            if down then m.p_buttons lor b else m.p_buttons land lnot b in
          mouse := { m with p_buttons = held };
          fresh := true
      | e -> List.iter key (SDL.typed keys now e))
      ((display ()).poll ());
    Option.iter key (SDL.repeated keys now)
  end

(* A word as tiny-kernel writes one, in the mouse's box or a directory
 * entry: 4 bytes, the low one first. *)
let word v = String.init 4 (fun k -> Char.chr ((v asr (8 * k)) land 255))

(*****************************************************************************)
(* The window's descriptors *)
(*****************************************************************************)

(* The descriptors that the window makes: a dial's question, its
 * answer, and a voice of the speaker. *)
type made =
  | Asking of Buffer.t
  | Answer of string list ref
  | Speaker of int ref
let made : (fd, made) Hashtbl.t = Hashtbl.create 8

(* Makes a descriptor, with a reserved number. *)
let opened (m : made) : fd =
  let n = reserve () in
  Hashtbl.replace made n m;
  n

(* Whether n can be read without waiting: a key, the mouse, an answer.
 * A file's descriptor always can. *)
let can_read n =
  (n = n_stdin && !typed <> "")
  || (n = n_mouse && (!fresh || !size_asked))
  || (match Hashtbl.find_opt made n with
      | Some (Asking _) -> false
      | Some _ -> true
      | None -> n > n_mouse)

(*****************************************************************************)
(* The wire's port 70 *)
(*****************************************************************************)

(* Returns tiny-machine-fetch's output for its arguments, or why it
 * failed. The helper is beside this program, as tiny-machine finds it,
 * or in dune's _build, seen from tiny/user/sdl/. *)
let fetch args =
  let dir = Filename.dirname Sys.executable_name in
  let helper =
    if Filename.check_suffix Sys.executable_name ".exe" then
      Filename.concat dir "../../TinyMachine/hosts/unix/TinyMachineFetch.exe"
    else Filename.concat dir "tiny-machine-fetch" in
  (* old: Unix.open_process_args_in, which lib_core's Unix lacks, and
   * mini-analyze reads this file over lib_core. *)
  let r, w = Unix.pipe ~cloexec:true () in
  let pid =
    Unix.create_process helper (Array.of_list (helper :: args)) Unix.stdin w
      Unix.stderr in
  Unix.close w;
  let ic = Unix.in_channel_of_descr r in
  let out = In_channel.input_all ic in
  close_in ic;
  match Unix.waitpid [] pid with _, Unix.WEXITED 0 -> Ok out | _ -> Error out

(* Returns the copy kept in TINY_WWW's directory under name, if any. *)
let kept name = match Sys.getenv_opt "TINY_WWW", name with
  | Some dir, Some n when Sys.file_exists (Filename.concat dir n) ->
      Some (Filename.concat dir n)
  | _ -> None

(* Returns the answer to a line asked of port 70, as its messages. *)
let answer line =
  match String.split_on_char ' ' (String.trim line) with
  | "GET" :: _ when Peer.www_request line <> None ->
      let url = Option.get (Peer.www_request line) in
      Peer.messages (match fetch [ url ] with
        | Ok answer -> answer
        | Error why -> (
            match kept (Peer.www_kept url) with
            | Some f ->
                Peer.www_kept_response f
                  (In_channel.with_open_bin f In_channel.input_all)
            | None -> Peer.www_failed why))
  | "img" :: _ ->
      let w, h, url =
        Option.get (Peer.www_picture_request (String.trim line)) in
      let decode source =
        match
          fetch [ "-picture"; string_of_int w; string_of_int h; source ]
        with
        | Ok pixels when String.length pixels = w * h ->
            Some (Peer.picture "" w h pixels)
        | _ -> None in
      (match if w = 0 then None else decode url with
       | Some l -> l
       | None -> (
           match
             Option.bind (kept (Peer.www_picture_kept url)) decode
           with
           | Some l -> l
           | None -> Peer.picture "" 0 0 ""))
  | _ -> []

(*****************************************************************************)
(* The calls the window changes *)
(*****************************************************************************)

(* These replace unix/'s calls for the window's descriptors, and fall
 * back to unix/'s for the others. *)

(* At each wait the window is shown, its events read and its sound
 * fed. *)
let rec ready (fds : fd list) (until : milliseconds option) : fd option =
  show ();
  pump ();
  feed ();
  match List.find_opt can_read fds with
  | Some n -> Some n
  | None ->
      (match until with
       | Some t when now () >= t -> None
       | _ -> Unix.sleepf 0.005; ready fds until)

let read (n : fd) (max : int) : string =
  if n = n_stdin then begin
    ignore (ready [ n_stdin ] None);
    let k = min max (String.length !typed) in
    let s = String.sub !typed 0 k in
    typed := String.sub !typed k (String.length !typed - k);
    s
  end
  else if n = n_mouse then begin
    if !size_asked then (
      size_asked := false;
      word width ^ word height ^ word (-1))
    else (
      let m = !mouse in
      fresh := false;
      word m.p_x ^ word m.p_y ^ word m.p_buttons)
  end
  else
    match Hashtbl.find_opt made n with
    | Some (Answer ({ contents = m :: rest } as left)) ->
        if String.length m <= max then (left := rest; m)
        else (
          left := String.sub m max (String.length m - max) :: rest;
          String.sub m 0 max)
    | Some _ -> ""
    | None -> TinyLibSystemUnix.read n max

let write (n : fd) (s : string) : unit =
  if n = n_draw then draw s
  else if n = 1 (* stdout *) && s = enq then size_asked := true
  else
    match Hashtbl.find_opt made n with
    | Some (Speaker ahead) -> speak ahead s
    | Some (Asking b) ->
        Buffer.add_string b s;
        let asked = Buffer.contents b in
        (match String.index_opt asked '\n' with
         | Some i ->
             Hashtbl.replace made n
               (Answer (ref (answer (String.sub asked 0 i))))
         | None -> ())
    | Some (Answer _) -> ()
    | None -> TinyLibSystemUnix.write n s

let close (n : fd) : unit =
  if Hashtbl.mem made n then (Hashtbl.remove made n; Unix.close (U.fd n))
  else TinyLibSystemUnix.close n

(* Opens a voice of /dev/audio. The speaker starts at the first open,
 * and what was written is heard to its end when the program ends, as
 * tiny-kernel's speaker plays on (old: open_out's, when its file was
 * "/dev/audio"). *)
let open_audio (_ : < Cap.audio; .. >) : fd =
  if !started = None then begin
    started := Some (Unix.gettimeofday ());
    at_exit (fun () ->
      let last =
        Hashtbl.fold
          (fun _ m k -> match m with Speaker a -> max k !a | _ -> k)
          made 0 in
      while !fed < last + 1600 do feed (); Unix.sleepf 0.02 done;
      while (display ()).queued () > 0 do Unix.sleepf 0.02 done)
  end;
  opened (Speaker (ref 0))

(* The window's keys are raw already: ^C is a key. *)
let raw_console (_ : < Cap.keyboard; .. >) (_ : bool) = ()

(* /bin/play is tiny-play, else m-ix's mini-play, and /bin/page is
 * mini-page, since there is no tiny-page. The program is looked for in
 * the bin/ this program was run from, beside its executable (dune's
 * _build, where tiny-play is play.exe), or on the PATH. *)
let spawn (_ : < Cap.fork; Cap.exec; .. >) (file : Fpath.t)
    (argv : string list) : pid option =
  let name = Filename.basename (Fpath.to_string file)
  and exe = Sys.executable_name and argv0 = Sys.argv.(0) in
  let dirs =
    (if String.contains argv0 '/' then [ Filename.dirname argv0 ] else [])
    @ [ Filename.dirname exe ]
    @ String.split_on_char ':'
        (match Sys.getenv_opt "PATH" with Some p -> p | None -> "") in
  let names = [ "tiny-" ^ name; "mini-" ^ name ] in
  let found =
    List.find_opt Sys.file_exists
      (Filename.concat (Filename.dirname exe) (name ^ ".exe")
       :: List.concat_map
            (fun d -> List.map (Filename.concat d) names)
            (List.filter (( <> ) "") dirs)) in
  match found with
  | None -> None
  | Some prog -> (
      let args = match argv with _ :: rest -> rest | [] -> [] in
      flush_all ();
      try
        Some
          (Unix.create_process prog (Array.of_list (prog :: args)) Unix.stdin
             Unix.stdout Unix.stderr)
      with Unix.Unix_error _ -> None)

let dial (_ : < Cap.network; .. >) (address : string) (port : int) : fd =
  if address = "10.0.0.1" && port = 70 then opened (Asking (Buffer.create 64))
  else failwith ("no wire on the host to " ^ address ^ ": the window answers \
                  port 70 of 10.0.0.1 alone")
