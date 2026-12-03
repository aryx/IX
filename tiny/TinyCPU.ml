(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyCPU.mli *)

module CPU = TinyMachineCPU
module M = TinyLibMachine

let usage = "usage: tiny-cpu [-l | -prof file] image [args...]"

(* What -h prints: what tiny-cpu does, and examples *)
let help = usage ^ {|

tiny-cpu runs an image as a program on a CPU of our own (TinyMachineCPU).
Three system calls go to the host, with their arguments in r1-r3 and the
answer in r1: sys 0 exits with r1; sys 1 writes r3 bytes at r2 to r1 (1 or
2); sys 2 reads up to r3 bytes into r2. The image is tiny-ld -raw's: it is
loaded as the memory's first bytes, and the CPU starts at 0.

In tiny/tests/TinyCPU_tests/, for example:
  tiny-as hello.s && tiny-ld -raw -o hello hello.o
  tiny-cpu hello                runs it: Hello, world
  echo hello | tiny-cpu upper                      HELLO
  tiny-cpu -l hello             lists it: 0:  11100001  addi r1, r0, 1 ...
  tiny-cpu -prof p hello        runs it, and writes to p how many times
                                each instruction ran, by its address, for
                                tiny-prof
|}

type caps = < Cap.stdin; Cap.stdout; Cap.stderr >

exception Exited of int
exception Usage

(* coupling: these are the first three of tiny-kernel's calls (KCalls'
 * syscall), with the same numbers (0 exit, 1 write, 2 read), and start.s
 * (runtime/c/) makes them, so a program runs on tiny-cpu and on
 * tiny-kernel alike. *)
let syscall (caps : < caps; .. >) (m : CPU.machine) (n : int) : unit =
  let r = m.r and addr = CPU.addr in
  match n with
  | 0 -> raise (Exited (r.(1) land 0xff))
  | 1 ->
      let s = String.init r.(3) (fun i -> Bytes.get m.mem (addr (r.(2) + i))) in
      if r.(1) = 2 then Console.eprint caps s
      else (Console.print caps s; flush (Console.stdout caps));
      r.(1) <- r.(3)
  | 2 ->
      let b = Bytes.create r.(3) in
      let k = try input (Console.stdin caps) b 0 r.(3) with Sys_error _ -> 0 in
      for i = 0 to k - 1 do
        Bytes.set m.mem (addr (r.(2) + i)) (Bytes.get b i)
      done;
      r.(1) <- k
  | n -> CPU.error "unknown system call %d" n

(* Puts the arguments where start.s expects them (TinyCPU.mli's picture):
 * the strings from the top down, then argv's array and its 0, argv,
 * and argc at sp. *)
let put_args (m : CPU.machine) (args : string list) : unit =
  let top, addrs = List.fold_left (fun (top, addrs) a ->
    let top = top - String.length a - 1 in
    Bytes.blit_string (a ^ "\000") 0 m.mem top (String.length a + 1);
    top, top :: addrs) (!CPU.memsize, []) args in
  let n = List.length args in
  let sp = (top - (4 * (n + 3))) land lnot 7 in
  let put a v = CPU.store m M.W a v in
  put sp n;
  put (sp + 4) (sp + 8);
  List.iteri (fun k s -> put (sp + 8 + (4 * k)) s) (List.rev addrs);
  put (sp + 8 + (4 * n)) 0;
  m.r.(M.sp) <- sp

(* With -prof, every instruction is counted as a user's at base 0:
 * there is no kernel and no window here. *)
let interpret caps (prof : CPU.profile option) (image : Common.blob)
    (args : string list) : int =
  let env : CPU.env = CPU.plain ~sys:(syscall caps) in
  let env =
    match prof with
    | Some p -> CPU.profiled env p (fun _ -> 0, 0)
    | None -> env
  in
  let m : CPU.machine = CPU.boot image in
  put_args m args;
  try
    while true do
      CPU.step env m
    done;
    0
  with Exited n -> n

let main (caps : < caps; Cap.open_in; Cap.open_out; .. >)
    (argv : string array) : Exit.t =
  let args = List.tl (Array.to_list argv) in
  let image f = CPU.image f (FS.read caps (Fpath.v f)) in
  (* tiny-cpu exits with the program's status *)
  let exited n = if n = 0 then Exit.OK else Exit.Code n in
  try
    match args with
    | ("-h" | "--help") :: _ -> Console.print caps help; Exit.OK
    | [ "-l"; f ] ->
        Console.print caps
          (CPU.listing ~show:(fun _ -> None) ~origin:0 (image f));
        Exit.OK
    | "-prof" :: out :: f :: rest ->
        let p = CPU.profile () in
        let status = interpret caps (Some p) (image f) (f :: rest) in
        FS.write caps (Fpath.v out) (CPU.profile_lines p);
        exited status
    | f :: rest when f <> "" && f.[0] <> '-' ->
        exited (interpret caps None (image f) (f :: rest))
    | _ -> raise Usage
  with
  | Usage -> Console.eprint caps (usage ^ "   (-h: how)\n"); Exit.Code 2
  | M.Error e | Sys_error e -> Exit.Err e

let () = TinyLibSystem.main "tiny-cpu" main
