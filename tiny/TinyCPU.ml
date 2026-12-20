(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyCPU.mli *)

module CPU = TinyMachineCPU
module M = TinyLibMachine

let usage =
  "usage: tiny-cpu [-l | [-s] [-m megabytes] [-prof file]] image [args...]"

(* What -h prints: what tiny-cpu does, and examples *)
let help = usage ^ {|

tiny-cpu runs an image as a program on a CPU of our own (TinyMachineCPU).
Three system calls go to the host, with their arguments in r1-r3 and the
answer in r1: sys 0 exits with r1; sys 1 writes r3 bytes at r2 to r1 (1 or
2); sys 2 reads up to r3 bytes into r2. The image is tiny-lk -raw's: it is
loaded as the memory's first bytes, and the CPU starts at 0.

In tiny/tests/TinyCPU_tests/, for example:
  tiny-as hello.s && tiny-lk -raw -o hello hello.o
  tiny-cpu hello                runs it: Hello, world
  echo hello | tiny-cpu upper                      HELLO
  tiny-cpu -l hello             lists it: 0:  11100001  addi r1, r0, 1 ...
  tiny-cpu -prof p hello        runs it, and writes to p how many times
                                each instruction ran, by its address, for
                                tiny-prof
  tiny-cpu -s hello             runs it, then says on stderr how many
                                instructions ran: tiny-cpu: 9 instructions
  tiny-cpu -m 16 prog           runs it in 16 MB of memory (1 by default)
|}

type caps = < Cap.stdin; Cap.stdout; Cap.stderr >

exception Exited of int
exception Usage

(* coupling: these are the first three of tiny-kernel's calls (KCalls'
 * syscall), with the same numbers (0 exit, 1 write, 2 read), and start.s
 * (runtime/c/) makes them, so a program runs on tiny-cpu and on
 * tiny-kernel alike. *)
let syscall (caps : < caps; .. >) (m : CPU.machine) (n : int) : unit =
  let r = CPU.reg m and addr = CPU.addr in
  match n with
  | 0 -> raise (Exited (r 1 land 0xff))
  | 1 ->
      let s = String.init (r 3) (fun i -> Bigarray.Array1.get m.mem (addr (r 2 + i))) in
      if r 1 = 2 then TinyLibSystem.eprint caps s
      else (TinyLibSystem.print caps s; TinyLibSystem.flush caps);
      CPU.set_reg m 1 (r 3)
  | 2 ->
      let b = Bytes.create (r 3) in
      let k =
        try input (TinyLibSystem.stdin caps).ic b 0 (r 3)
        with Sys_error _ -> 0 in
      for i = 0 to k - 1 do
        Bigarray.Array1.set m.mem (addr (r 2 + i)) (Bytes.get b i)
      done;
      CPU.set_reg m 1 k
  | n -> CPU.error "unknown system call %d" n

(* Puts the arguments where start.s expects them (TinyCPU.mli's picture):
 * the strings from the top down, then argv's array and its 0, argv,
 * and argc at sp. *)
let put_args (m : CPU.machine) (args : string list) : unit =
  let top, addrs = List.fold_left (fun (top, addrs) a ->
    let top = top - String.length a - 1 in
    CPU.blit_string (a ^ "\000") 0 m.mem top (String.length a + 1);
    top, top :: addrs) (!CPU.memsize, []) args in
  let n = List.length args in
  let sp = (top - (4 * (n + 3))) land lnot 7 in
  let put a v = CPU.store m M.W a v in
  put sp n;
  put (sp + 4) (sp + 8);
  List.iteri (fun k s -> put (sp + 8 + (4 * k)) s) (List.rev addrs);
  put (sp + 8 + (4 * n)) 0;
  CPU.set_reg m M.sp sp

(* With -prof, every instruction is counted as a user's at base 0:
 * there is no kernel and no window here. With -s, the instructions that
 * ran are said on stderr, as mini-5i -s says them. *)
let interpret caps (prof : CPU.profile option) (count : bool)
    (image : Common.blob) (args : string list) : int =
  let n = ref 0 in
  let env : CPU.env = CPU.plain ~sys:(syscall caps) in
  let env =
    match prof with
    | Some p -> CPU.profiled env p (fun _ -> 0, 0)
    | None -> env
  in
  let m : CPU.machine = CPU.boot image in
  put_args m args;
  let status =
    try
      while true do
        CPU.step env m;
        incr n
      done;
      0
    with Exited status -> incr n; status
  in
  if count then
    TinyLibSystem.eprint caps (Printf.sprintf "tiny-cpu: %d instructions\n" !n);
  status

let main (caps : < caps; Cap.open_in; Cap.open_out; .. >)
    (argv : string array) : Exit.t =
  let args = List.tl (Array.to_list argv) in
  let image f = CPU.image f (TinyLibSystem.read_file caps (Fpath.v f)) in
  (* tiny-cpu exits with the program's status *)
  let exited n = if n = 0 then Exit.OK else Exit.Code n in
  try
    match args with
    | ("-h" | "--help") :: _ -> TinyLibSystem.print caps help; Exit.OK
    | [ "-l"; f ] ->
        TinyLibSystem.print caps
          (CPU.listing ~show:(fun _ -> None) ~origin:0 (image f));
        Exit.OK
    | _ ->
        (* the options before the image: -s, -m n, -prof file *)
        let count = ref false and prof = ref None in
        let rec run = function
          | "-s" :: rest -> count := true; run rest
          | "-m" :: mb :: rest ->
              (match int_of_string_opt mb with
               | Some n when n >= 1 && n <= 1024 -> CPU.memsize := n lsl 20
               | _ -> raise Usage);
              run rest
          | "-prof" :: out :: rest -> prof := Some out; run rest
          | f :: rest when f <> "" && f.[0] <> '-' ->
              let p = Option.map (fun _ -> CPU.profile ()) !prof in
              let status =
                interpret caps p !count (image f) (f :: rest) in
              (match !prof, p with
               | Some out, Some p ->
                   TinyLibSystem.write_file caps (Fpath.v out) (CPU.profile_lines p)
               | _ -> ());
              exited status
          | _ -> raise Usage
        in
        run args
  with
  | Usage -> TinyLibSystem.eprint caps (usage ^ "   (-h: how)\n"); Exit.Code 2
  | M.Error e | Failure e -> Exit.Err e

let () = TinyLibSystem.main "tiny-cpu" main
