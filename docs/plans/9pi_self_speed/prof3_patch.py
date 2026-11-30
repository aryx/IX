# The timing of plan_9pi_self_speed.md's 2026-12-01 (not in the kernel),
# applied after open_patch.py and prof2_patch.py to a private copy:
#  - Kfs's pieces not in the cache, by who asks: a read (kfs-rmiss), or
#    a write of a whole piece (kfs-wmiss whole), of a block of zeros
#    (Xv6fs.balloc's: kfs-wmiss zeros), of part of a piece (kfs-wmiss
#    part); each timed, the card's read with read-ahead included;
#  - Pread on #x's directories in an account of their own (Pread x dir);
#  - a zero fault: its account by the program (fault-zero NAME), the
#    segment's kind counted (zf-bss, zf-stack, zf-other), fill's time
#    and fault-around's (zf-fill, zf-around) and fault-around's pages
#    (zf-around pages: a part's "ms" the pages).
#   python3 prof3_patch.py TREE
import sys
d = sys.argv[1]

def sub(path, old, new):
    p = d + '/' + path
    s = open(p).read()
    assert s.count(old) == 1, (path, old)
    open(p, 'w').write(s.replace(old, new))

sub('kernels/9pi/processes/Proc.ml', 'let nparts = 48\n', 'let nparts = 64\n')

# Kfs's misses
K = 'kernels/9pi/filesystems/Kfs.ml'
sub(K, """let cache_read (device : int -> int -> string) at n =
""", """let rmiss = Proc.part "kfs-rmiss"
let wmiss_whole = Proc.part "kfs-wmiss whole"
let wmiss_zeros = Proc.part "kfs-wmiss zeros"
let wmiss_part = Proc.part "kfs-wmiss part"
let miss_since t0 = (Machine.timer_now () - t0) land 0x3fffffff
let all_zeros s =
  let rec go i = i >= String.length s || (s.[i] = '\\000' && go (i + 1)) in
  go 0
let timed_piece part device k =
  if Hashtbl.mem pieces k then piece_of device k
  else begin
    let t0 = Machine.timer_now () in
    let e = piece_of device k in
    Proc.part_add part (miss_since t0);
    e
  end
let cache_read (device : int -> int -> string) at n =
""")
sub(K, """      let e = piece_of device k in
      let pa = e.pa and len = e.len in
      let o = pos - (k * piece) in""", """      let e = timed_piece rmiss device k in
      let pa = e.pa and len = e.len in
      let o = pos - (k * piece) in""")
sub(K, """      let e = piece_of device k in
      let pa = e.pa and len = e.len in
      (* the part of s in this piece, and where *)""", """      let n = String.length s in
      let part =
        if at <= k * piece && at + n >= (k + 1) * piece then wmiss_whole
        else if all_zeros s then wmiss_zeros else wmiss_part in
      let e = timed_piece part device k in
      let pa = e.pa and len = e.len in
      (* the part of s in this piece, and where *)""")

# Pread x's directories
sub('kernels/9pi/files/Sysfile.ml', """  by_dev p 0 c;
  if c.qid.typ = Qt_dir then begin
""", """  by_dev p 0 c;
  if c.dev = 'x' && c.qid.typ = Qt_dir then
    Proc.reaccount p (Proc.named_account "Pread x dir");
  if c.qid.typ = Qt_dir then begin
""")

# a zero fault's parts
F = 'kernels/9pi/memory/Fault.ml'
sub(F, """let fault (p : proc) va =
""", """let zf_bss = Proc.part "zf-bss"
let zf_stack = Proc.part "zf-stack"
let zf_other = Proc.part "zf-other"
let zf_fill = Proc.part "zf-fill"
let zf_around = Proc.part "zf-around"
let zf_pages = Proc.part "zf-around pages"
let zf_since t0 = (Machine.timer_now () - t0) land 0x3fffffff
let zf_account (p : proc) =
  let t = p.text in
  let b = try let i = String.rindex t '/' in String.sub t (i + 1) (String.length t - i - 1) with Not_found -> t in
  Proc.named_account ("fault-zero " ^ b)
let fault (p : proc) va =
""")
sub(F, """else if read then Proc.a_fault_read else Proc.a_fault_zero);
        fill p.pgdir s pg;
        if zero then fill_around p.pgdir s pg;
""", """else if read then Proc.a_fault_read else zf_account p);
        let t0 = Machine.timer_now () in
        fill p.pgdir s pg;
        if zero then begin
          Proc.part_add zf_fill (zf_since t0);
          Proc.part_add (match s.kind with Bss -> zf_bss | Stack -> zf_stack | _ -> zf_other) 0;
          let before = Hashtbl.length s.pages in
          let t0 = Machine.timer_now () in
          fill_around p.pgdir s pg;
          Proc.part_add zf_around (zf_since t0);
          Proc.part_add zf_pages ((Hashtbl.length s.pages - before) * 1000)
        end;
""")
print("patched")
