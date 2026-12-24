# The counting of plan_9pi_self_speed.md's 2026-12-23 (not in the
# kernel), applied after the three others to a private copy: of the
# pieces Kfs's flush writes to the card, how many lie in blocks the
# bitmap says are free by then (a file removed before its pieces were
# written: Xv6fs.unused), in parts of their own (a part's "ms" the
# pieces): kfs-flush pieces, kfs-flush freed; and the bytes, by 1 KB:
# kfs-flush KB, kfs-flush freed KB.
#   python3 prof4_patch.py TREE
import sys
d = sys.argv[1]

def sub(path, old, new):
    p = d + '/' + path
    s = open(p).read()
    assert s.count(old) == 1, (path, old)
    open(p, 'w').write(s.replace(old, new))

sub('kernels/9pi/processes/Proc.ml', 'let nparts = 64\n', 'let nparts = 72\n')

K = 'kernels/9pi/filesystems/Kfs.ml'
sub(K, """let flush () =
  let bytes k =
    let e = Hashtbl.find pieces k in
    Kpage.read e.page 0 e.len in
""", """let fl_pieces = Proc.part "kfs-flush pieces"
let fl_freed = Proc.part "kfs-flush freed"
let fl_kb = Proc.part "kfs-flush KB"
let fl_freed_kb = Proc.part "kfs-flush freed KB"
let unused_now : (int -> int -> bool) ref = ref (fun _ _ -> false)
let flush () =
  List.iter (fun (k, _) ->
    let e = Hashtbl.find pieces k in
    Proc.part_add fl_pieces 1000;
    Proc.part_add fl_kb (e.len / 1024 * 1000);
    if !unused_now (k * piece) e.len then begin
      Proc.part_add fl_freed 1000;
      Proc.part_add fl_freed_kb (e.len / 1024 * 1000)
    end) !dirty;
  let bytes k =
    let e = Hashtbl.find pieces k in
    Kpage.read e.page 0 e.len in
""")
sub(K, """  incr written;
  if not !cached then write at s
""", """  incr written;
  unused_now := unused;
  if not !cached then write at s
""")
print("patched")
