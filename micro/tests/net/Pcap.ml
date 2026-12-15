(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * Laws.ml's lines "packet <hex>" (its standard input) to a capture
 * (pcap) in the file given, for tcpdump: a header (the magic, version
 * 2.4, a packet's 65,535 bytes at most, link type 101: raw IP), then
 * each packet after its time and its length twice, all little-endian,
 * as t-IX's KNetwork_tests/Host.ml writes them. OCaml's alone, not
 * u-ML: a test's tool.
 *)

let le n v = String.init n (fun i -> Char.chr ((v lsr (8 * i)) land 255))

let unhex h =
  String.init (String.length h / 2) (fun i ->
      Char.chr (int_of_string ("0x" ^ String.sub h (2 * i) 2)))

let () =
  let out = open_out_bin Sys.argv.(1) in
  output_string out
    (le 4 0xa1b2c3d4 ^ le 2 2 ^ le 2 4 ^ le 4 0 ^ le 4 0 ^ le 4 65535 ^ le 4 101);
  let i = ref 0 in
  (try
     while true do
       let line = input_line stdin in
       if String.length line > 7 && String.sub line 0 7 = "packet " then begin
         let p = unhex (String.sub line 7 (String.length line - 7)) in
         let n = String.length p in
         output_string out (le 4 !i ^ le 4 0 ^ le 4 n ^ le 4 n ^ p);
         incr i
       end
     done
   with End_of_file -> ());
  close_out out
