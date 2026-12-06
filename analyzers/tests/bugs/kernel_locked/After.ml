(* ... and as it should be: the cache's lock always after the disk's;
 * the pipe read before the disk is locked *)
type lock = { mutable owner : int }

let ticks = ref 0
let sleep (ms : int) : unit = ticks := !ticks + ms
(* the lock's own wait, Proc.qlock's sched, not a sleep *)
let sched () : unit = incr ticks
let with_lock (l : lock) (f : unit -> 'a) : 'a =
  while l.owner >= 0 do sched () done;
  l.owner <- 1;
  let x = f () in
  l.owner <- -1;
  x

let disk = { owner = -1 }
let cache = { owner = -1 }
let pipe : string list ref = ref []

let read_block (n : int) : int =
  with_lock disk (fun () -> with_lock cache (fun () -> n + 1))
let evict (n : int) : int =
  with_lock disk (fun () -> with_lock cache (fun () -> n - 1))
let read_pipe () : string =
  while !pipe = [] do sleep 1 done;
  let s = List.hd !pipe in
  with_lock disk (fun () -> s)

let () =
  print_int (read_block 1);
  print_int (evict 1);
  pipe := [ "x" ];
  print_string (read_pipe ())
