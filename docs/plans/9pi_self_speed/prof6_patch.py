# The counts of plan_9pi_self_speed.md's "Past the small fixes"
# (2026-12-24), not in the kernel, applied after the five others to a
# private copy: who reads the 2.3 GB of Pread x, and how much of it a
# second time.
#  - a read of a Kfs file (#x, not a directory): its bytes by the
#    program (a part "x KB NAME": the part's count the reads, its "ms"
#    the KB);
#  - the bytes of a file read for the first time ("x first KB"): a
#    file's furthest byte read is kept by its qid, and only a read past
#    it counts, the part past it;
#  - an exec by the program it starts ("Exec NAME", the account's
#    calls and time).
#   python3 prof6_patch.py TREE
import sys
d = sys.argv[1]

def sub(path, old, new):
    p = d + '/' + path
    s = open(p).read()
    assert s.count(old) == 1, (path, old)
    open(p, 'w').write(s.replace(old, new))

sub('kernels/9pi/processes/Proc.ml', 'let nparts = 80\n', 'let nparts = 160\n')

F = 'kernels/9pi/files/Sysfile.ml'
sub(F, """let syspread (caps : < Kcap.user; .. >) (p : proc) fd buf n off =
""", """let by_prog : (string, int) Hashtbl.t = Hashtbl.create 31
let prog_part name =
  try Hashtbl.find by_prog name
  with Not_found -> let i = Proc.part ("x KB " ^ name) in Hashtbl.add by_prog name i; i
let furthest : (int, int) Hashtbl.t = Hashtbl.create 1024
let x_first = Proc.part "x first KB"
let count_x (p : proc) (c : Types.chan) at len =
  Proc.part_add (prog_part p.text) len;
  let e = try Hashtbl.find furthest c.qid.path with Not_found -> 0 in
  if at + len > e then begin
    Proc.part_add x_first (at + len - max at e);
    Hashtbl.remove furthest c.qid.path;
    Hashtbl.add furthest c.qid.path (at + len)
  end
let syspread (caps : < Kcap.user; .. >) (p : proc) fd buf n off =
""")
# (syspread with Dev.t#read_to, 2026-12-24: its length k, its offset at)
if "Dev.read_to" in open(d + "/" + F).read():
  sub(F, """    if c.dev = 'x' then Proc.part_add pr_x_kb k;
""", """    if c.dev = 'x' then Proc.part_add pr_x_kb k;
    if c.dev = 'x' then count_x p c at k;
""")
else:
  sub(F, """    if c.dev = 'x' then Proc.part_add pr_x_kb (String.length s);
""", """    if c.dev = 'x' then Proc.part_add pr_x_kb (String.length s);
    if c.dev = 'x' then count_x p c (match off with Some o -> o | None -> c.offset) (String.length s);
""")

sub('kernels/9pi/processes/Exec.ml', """  p.text <- Kchan.basename path;
""", """  p.text <- Kchan.basename path;
  Proc.reaccount p (Proc.named_account ("Exec " ^ p.text));
""")
print("patched")
