(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* Picture.ml on the host, by OCaml: the font's bits put in KRaw's
 * array, the picture drawn there, the screen written as tiny-machine
 * -screen writes it.
 * usage: Host.exe font1.bin out.ppm (or grey.font) *)
let () =
  Kcap.main @@ fun caps ->
  let font = In_channel.with_open_bin Sys.argv.(1) In_channel.input_all in
  Bytes.blit_string font 0 KRaw.mem 0x1000 (String.length font);
  Picture.picture caps 0x1000 (String.length font);
  Out_channel.with_open_bin Sys.argv.(2) (fun oc ->
      output_string oc (KRaw.ppm 1024 768))

