# The timing of plan_9pi_self_speed.md's 2026-12-23, later (not in the
# kernel), applied after the four others to a private copy: a file's
# Pread split in two, the device's read (pread-dev, of #x: pread-dev x)
# and the copy into the process's memory (pread-user), each timed;
# the bytes read from #x by 1 KB (pread-x KB: a part's "ms" the KB),
# and Kfs's cache_read calls, their bytes and time (kfs-read calls,
# kfs-read KB, kfs-read time).
#   python3 prof5_patch.py TREE
import sys
d = sys.argv[1]

def sub(path, old, new):
    p = d + '/' + path
    s = open(p).read()
    assert s.count(old) == 1, (path, old)
    open(p, 'w').write(s.replace(old, new))

sub('kernels/9pi/processes/Proc.ml', 'let nparts = 72\n', 'let nparts = 80\n')
# (the accounts by name past the first 64: "others" was 225 s of the
# lock in the whole build, the programs' accounts of prof2 and prof3)
sub('kernels/9pi/processes/Proc.ml', 'let naccounts = 128\n', 'let naccounts = 512\n')

F = 'kernels/9pi/files/Sysfile.ml'
sub(F, """let syspread (caps : < Kcap.user; .. >) (p : proc) fd buf n off =
""", """let pr_dev = Proc.part "pread-dev"
let pr_dev_x = Proc.part "pread-dev x"
let pr_user = Proc.part "pread-user"
let pr_x_kb = Proc.part "pread-x KB"
let pr_since t0 = (Machine.timer_now () - t0) land 0x3fffffff
let syspread (caps : < Kcap.user; .. >) (p : proc) fd buf n off =
""")
# (syspread with Dev.t#read_to, 2026-12-24: the copy into the process's
# memory counted with the device's read)
if "Dev.read_to" in open(d + "/" + F).read():
  sub(F, """    let k = match d.Dev.read_to c n at room copy with
      | Some k -> k
      | None ->
          let s = d.Dev.read c n at in
          user_write caps p buf s;
          String.length s in""", """    let t0 = Machine.timer_now () in
    let k = match d.Dev.read_to c n at room copy with
      | Some k -> k
      | None ->
          let s = d.Dev.read c n at in
          user_write caps p buf s;
          String.length s in
    Proc.part_add (if c.dev = 'x' then pr_dev_x else pr_dev) (pr_since t0);
    if c.dev = 'x' then Proc.part_add pr_x_kb k;
    Proc.part_add pr_user 0;""")
else:
 sub(F, """    let s = (Dev.find c.dev).Dev.read c n (match off with Some o -> o | None -> c.offset) in
    user_write caps p buf s;
    if off = None""", """    let t0 = Machine.timer_now () in
    let s = (Dev.find c.dev).Dev.read c n (match off with Some o -> o | None -> c.offset) in
    Proc.part_add (if c.dev = 'x' then pr_dev_x else pr_dev) (pr_since t0);
    if c.dev = 'x' then Proc.part_add pr_x_kb (String.length s);
    let t0 = Machine.timer_now () in
    user_write caps p buf s;
    Proc.part_add pr_user (pr_since t0);
    if off = None""")

K = 'kernels/9pi/filesystems/Kfs.ml'
sub(K, """let cache_read caps (device : int -> int -> string) at n =
""", """let kr_calls = Proc.part "kfs-read calls"
let kr_kb = Proc.part "kfs-read KB"
let kr_time = Proc.part "kfs-read time"
let cache_read_ caps (device : int -> int -> string) at n =
  Proc.part_add kr_calls 1000;
  Proc.part_add kr_kb n;
""")
sub(K, """    Buffer.contents b
  end

(* old: the device written at once""", """    Buffer.contents b
  end
let cache_read caps device at n =
  let t0 = Machine.timer_now () in
  let s = cache_read_ caps device at n in
  Proc.part_add kr_time ((Machine.timer_now () - t0) land 0x3fffffff);
  s

(* old: the device written at once""")
print("patched")
