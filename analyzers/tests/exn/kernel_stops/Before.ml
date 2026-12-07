(* Not a fix of ix's: bugs/kernel_exn.dl's stops_machine, as
 * tiny-kernel's (KScheduler.schedule): a call that waits is tried again
 * by the scheduler, out of the call's try; its error there leaves the
 * scheduler's loop, and the machine stops *)
exception Bad

type state = Ready | Waiting of (unit -> bool)
let state = ref Ready
let result = ref 0

let read (fd : int) : bool = if fd < 0 then raise Bad else fd > 3
let call (fd : int) : unit =
  try if not (read fd) then state := Waiting (fun () -> read fd)
  with Bad -> result := -1

let rec schedule (n : int) : unit =
  (match !state with
   | Waiting attempt -> if attempt () then state := Ready
   | Ready -> call n);
  if n > 0 then schedule (n - 1)

let () = schedule 10
