# The timing of Open, Create and Close of plan_9pi_self_speed.md's
# 2026-11-29 (not in the kernel): accounts by the path's first part,
# failures apart; Open's walk and the device's open timed. Applied to a
# private copy of the tree, whose kernel then gives the 2026-11-29-*
# files of /dev/lockstat (BUILD/lock.txt):
#   python3 open_patch.py KERNEL_9PI_DIR
import sys
d = sys.argv[1]
p = d + '/files/Sysfile.ml'
s = open(p).read()
old_open = """let sysopen (p : proc) name m =
  let mode = Kchan.mode_of_int m in
  let c = Kchan.namec p name in
  let c = Kchan.named name (fun () -> Kchan.open_ (Kchan.permitted c mode)) in
  try Kchan.fdalloc p c with e -> Kchan.close c; raise e

let syscreate (p : proc) name m perm =
  let c = Kchan.create p name (Kchan.mode_of_int (m land lnot 0x1000)) perm in
  try Kchan.fdalloc p c with e -> Kchan.close c; raise e

let sysclose (p : proc) fd =
  let c = Kchan.fdtochan p fd None in
"""
assert old_open in s
new_open = """let path_class name =
  let n = String.length name in
  if n = 0 then "empty"
  else if name.[0] = '#' then String.sub name 0 (min 2 n)
  else if name.[0] <> '/' then "rel"
  else
    let rec slash k = if k >= n then n else if name.[k] = '/' then k else slash (k + 1) in
    String.sub name 0 (slash 1)
let by_class (p : proc) what name f =
  let cls = path_class name in
  let cls = if String.length cls > 12 then "/other" else cls in
  Proc.reaccount p (Proc.named_account (what ^ " " ^ cls));
  try f () with e -> Proc.reaccount p (Proc.named_account (what ^ " " ^ cls ^ " !")); raise e
let open_walk = Proc.part "open-walk"
let open_dev = Proc.part "open-dev"
let since t0 = (Machine.timer_now () - t0) land 0x3fffffff
let sysopen (p : proc) name m = by_class p "Open" name (fun () ->
  let mode = Kchan.mode_of_int m in
  let t0 = Machine.timer_now () in
  let c = Kchan.namec p name in
  Proc.part_add open_walk (since t0);
  let t0 = Machine.timer_now () in
  let c = Kchan.named name (fun () -> Kchan.open_ (Kchan.permitted c mode)) in
  Proc.part_add open_dev (since t0);
  try Kchan.fdalloc p c with e -> Kchan.close c; raise e)

let syscreate (p : proc) name m perm = by_class p "Create" name (fun () ->
  let c = Kchan.create p name (Kchan.mode_of_int (m land lnot 0x1000)) perm in
  try Kchan.fdalloc p c with e -> Kchan.close c; raise e)

let sysclose (p : proc) fd =
  let c = Kchan.fdtochan p fd None in
  Proc.reaccount p (Proc.named_account ("Close " ^ String.make 1 c.dev));
"""
s = s.replace(old_open, new_open)
open(p, 'w').write(s)
p = d + '/processes/Proc.ml'
s = open(p).read()
assert 'let nparts = 16\n' in s
s = s.replace('let nparts = 16\n', 'let nparts = 24\n')
open(p, 'w').write(s)
print("patched")
