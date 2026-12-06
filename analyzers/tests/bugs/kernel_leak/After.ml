(* ... and as it should be: the walked channel given back whatever
 * raises after namec (Plan 9's namec, its waserror's cclose) *)
exception Error of string

type chan = { mutable cref : int; mutable opened : bool; perm : int }

let fids = ref 0
let namec (name : string) : chan =
  if name = "" then raise (Error "no name");
  incr fids;
  { cref = 1; opened = false; perm = 0o600 }
let clunk (c : chan) : unit = c.cref <- c.cref - 1; decr fids
let permitted (c : chan) (m : int) : unit =
  if (c.perm lsr 6) land m <> m then raise (Error "permission denied")
let open_ (c : chan) : chan = c.opened <- true; c
let fds : chan option array = Array.make 4 None
let fdalloc (c : chan) : int =
  let rec free (i : int) : int =
    if i = Array.length fds then raise (Error "no free file descriptors")
    else if fds.(i) = None then (fds.(i) <- Some c; i)
    else free (i + 1) in
  free 0

let sysopen (name : string) (m : int) : int =
  let c = namec name in
  try
    permitted c m;
    fdalloc (open_ c)
  with e -> clunk c; raise e

let () = print_int (try sysopen "f" 1 with Error _ -> -1)
