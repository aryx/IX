(* Not a fix of ix's: bugs/kernel.dl's K5 on its own. A file system
 * takes the disk's lock then the cache's, the pager the cache's then
 * the disk's: two processes, one in each, wait for each other. And a
 * pipe read with the disk's lock held: the disk waits for a writer *)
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
  with_lock cache (fun () -> with_lock disk (fun () -> n - 1))
let read_pipe () : string =
  with_lock disk (fun () ->
    while !pipe = [] do sleep 1 done;
    List.hd !pipe)

let () =
  print_int (read_block 1);
  print_int (evict 1);
  pipe := [ "x" ];
  print_string (read_pipe ())
