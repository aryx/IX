(* ... and as it should be: the interrupt queues the answer, a process
 * of the kernel's sends it, and may sleep *)
let ticks = ref 0
let busy = ref true
let out : string Queue.t = Queue.create ()

let sleep (ms : int) : unit = ticks := !ticks + ms

let send (frame : string) : unit =
  while !busy do sleep 10; busy := false done;
  print_string frame

let receivers : (string -> unit) list ref = ref [ (fun f -> Queue.add f out) ]

let clock (frames : string list) : unit =
  incr ticks;
  List.iter (fun f -> List.iter (fun r -> r f) !receivers) frames

let sender () : unit =
  while not (Queue.is_empty out) do send (Queue.pop out) done

let () = clock [ "arp" ]; sender ()
