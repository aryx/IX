(* 70eac651^, kernels/9pi/files/Sysfile.ml: sysopen opened a channel
 * whatever the file's permissions; a file chmod 0 read all the same *)
type chan = { perm : int; mutable opened : bool }

exception Error of string

let open_ (c : chan) (m : int) : chan = ignore m; c.opened <- true; c

let named (name : string) (f : unit -> chan) : chan =
  try f () with Error e -> raise (Error (name ^ ": " ^ e))

let sysopen (c : chan) (name : string) (m : int) : chan =
  named name (fun () -> open_ c m)

let call (c : chan) (k : int) : chan = sysopen c "f" k

let () = ignore (call { perm = 0; opened = false } 4)
