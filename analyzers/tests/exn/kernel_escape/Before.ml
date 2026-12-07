(* Not a fix of ix's: bugs/kernel_exn.dl's K7 on its own, as mini-9pi's
 * system calls are (bugs/ix.md, 2026-12-06): the call's try answers the
 * kernel's error, but a note delivered after it ends the process, whose
 * files' closes may raise it (a TCP close's frame, a USB stall): out of
 * the trap, to guard's panic *)
exception Error of string

let panic (s : string) : unit = print_string s; failwith s
let guard (f : unit -> unit) : unit =
  try f () with e -> panic (Printexc.to_string e)
let timed (f : unit -> unit) : unit = guard (fun () -> f ())

let stalled = ref false
let device_close (fd : int) : unit =
  if !stalled then raise (Error "stalled") else ignore fd
let close (fd : int) : unit = device_close fd
let exits (fds : int list) : unit = List.iter close fds
let notify (fds : int list) (note : bool) : unit = if note then exits fds

let call (nr : int) : int = if nr < 0 then raise (Error "bad") else nr
let syscall (nr : int) : unit =
  let r = try call nr with Error _ -> -1 in
  print_int r;
  notify [ 0; 1 ] (r < 0)

let trap () : unit = timed (fun () -> syscall 3)
let () = Callback.register "trap" trap
