(* ... and as it should be: a device's close's error ignored, as Plan 9's
 * cclose (if(!waserror()) devtab[c->type]->close(c)) *)
exception Error of string

let panic (s : string) : unit = print_string s; failwith s
let guard (f : unit -> unit) : unit =
  try f () with e -> panic (Printexc.to_string e)
let timed (f : unit -> unit) : unit = guard (fun () -> f ())

let stalled = ref false
let device_close (fd : int) : unit =
  if !stalled then raise (Error "stalled") else ignore fd
let close (fd : int) : unit = try device_close fd with Error _ -> ()
let exits (fds : int list) : unit = List.iter close fds
let notify (fds : int list) (note : bool) : unit = if note then exits fds

let call (nr : int) : int = if nr < 0 then raise (Error "bad") else nr
let syscall (nr : int) : unit =
  let r = try call nr with Error _ -> -1 in
  print_int r;
  notify [ 0; 1 ] (r < 0)

let trap () : unit = timed (fun () -> syscall 3)
let () = Callback.register "trap" trap
