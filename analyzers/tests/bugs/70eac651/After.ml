(* 70eac651, kernels/9pi/files/Sysfile.ml: the permissions checked first
 * (Kchan.permitted, Plan 9's devpermcheck) *)
type chan = { perm : int; mutable opened : bool }

exception Error of string

let open_ (c : chan) (m : int) : chan = ignore m; c.opened <- true; c

let permitted (c : chan) (m : int) : unit =
  if (c.perm lsr 6) land m <> m then raise (Error "permission denied")

let named (name : string) (f : unit -> chan) : chan =
  try f () with Error e -> raise (Error (name ^ ": " ^ e))

let sysopen (c : chan) (name : string) (m : int) : chan =
  named name (fun () -> permitted c m; open_ c m)

let call (c : chan) (k : int) : chan = sysopen c "f" k

let () =
  let c = { perm = 0o600; opened = false } in
  ignore (call c 4)
