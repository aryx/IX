(* Not a fix of ix's: bugs/kernel.dl's K4 on its own, as mini-9pi's
 * clock found it (bugs/ix.md, 2026-12-06): a frame taken in by the
 * clock's interrupt is answered at once, and the answer's send waits
 * for the device, a sleep in the interrupt *)
let ticks = ref 0
let busy = ref true

let sleep (ms : int) : unit = ticks := !ticks + ms

let send (frame : string) : unit =
  while !busy do sleep 10; busy := false done;
  print_string frame

let receivers : (string -> unit) list ref = ref [ (fun f -> send f) ]

let clock (frames : string list) : unit =
  incr ticks;
  List.iter (fun f -> List.iter (fun r -> r f) !receivers) frames

(* a process's, which may sleep: its closure given to List.iter too,
 * which the interrupt calls, not to be taken for the interrupt's *)
let reader (names : string list) : unit = List.iter (fun _ -> sleep 1) names

let () = clock [ "arp" ]; reader [ "a" ]
