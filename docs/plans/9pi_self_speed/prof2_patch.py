# The timing of plan_9pi_self_speed.md's 2026-11-30 (not in the kernel),
# applied after open_patch.py to a private copy of the tree:
#  - Rfork accounted by the forking program's name, its parts timed
#    (Mmu.create, Fault.dup by the segment's kind, the groups) and the
#    pages of each program's segments counted (a part's "ms": pages),
#    rc's by the segment's kind;
#  - the walk's parts: the device's walk on Kfs and on the others, a
#    union's member missed, domount;
#  - lib_core's Plan 9 Unix says each update that writes (ENVU: the
#    program, a(ll, /env's version moved) or d(iffering), how many,
#    the first names) and each read of /env at a start (ENVR: the
#    program, the variables, the bytes), on its standard error.
#   python3 prof2_patch.py TREE
import sys
d = sys.argv[1]

def sub(path, old, new):
    p = d + '/' + path
    s = open(p).read()
    assert s.count(old) == 1, (path, old)
    open(p, 'w').write(s.replace(old, new))

sub('kernels/9pi/processes/Proc.ml', 'let nparts = 24\n', 'let nparts = 48\n')

# Rfork
sub('kernels/9pi/processes/Sysproc.ml', """let sysrfork (caps : < Kcap.user; Kcap.procs; .. >) (p : proc) flag =
""", """let rf_since t0 = (Machine.timer_now () - t0) land 0x3fffffff
let rf_mmu = Proc.part "rfork-mmu"
let rf_groups = Proc.part "rfork-groups"
let rf_text = Proc.part "rfork-dup-text"
let rf_data = Proc.part "rfork-dup-data"
let rf_bss = Proc.part "rfork-dup-bss"
let rf_stack = Proc.part "rfork-dup-stack"
let rf_other = Proc.part "rfork-dup-other"
let pg_rc = Proc.part "pages rc"
let pg_mk = Proc.part "pages mk"
let pg_ml = Proc.part "pages ml"
let pg_other = Proc.part "pages other"
let rc_text = Proc.part "rc pages text"
let rc_bss = Proc.part "rc pages bss"
let rc_rest = Proc.part "rc pages data, stack"
let rf_kind k = match k with
  | Text -> rf_text | Data -> rf_data | Bss -> rf_bss | Stack -> rf_stack
  | Attached _ | Physical _ -> rf_other
let rf_name (p : proc) = Kchan.basename p.text
let rf_pages (p : proc) = match rf_name p with
  | "rc" | "mini-rc" -> pg_rc | "mk" | "mini-mk" -> pg_mk
  | "ml" | "mini-ml" | "ocamlc" | "ocamlopt" -> pg_ml | _ -> pg_other
let sysrfork (caps : < Kcap.user; Kcap.procs; .. >) (p : proc) flag =
  if flag land rfproc <> 0 then
    Proc.reaccount p (Proc.named_account ("Rfork " ^ rf_name p));
""")
sub('kernels/9pi/processes/Sysproc.ml', """    let pgdir = match Mmu.create () with Some d -> d | None -> raise (Error enovmem) in
""", """    let t0 = Machine.timer_now () in
    let pgdir = match Mmu.create () with Some d -> d | None -> raise (Error enovmem) in
    Proc.part_add rf_mmu (rf_since t0);
""")
sub('kernels/9pi/processes/Sysproc.ml', """      | Some l -> (try Some (Fault.dup caps s p.pgdir pgdir (share s) :: l) with Error _ -> Fault.release pgdir l; None)) (Some []) p.segs in
""", """      | Some l ->
          let t0 = Machine.timer_now () in
          Proc.part_add (rf_pages p) (Hashtbl.length s.pages * 1000);
          if rf_pages p = pg_rc then
            Proc.part_add (match s.kind with Text -> rc_text | Bss -> rc_bss | _ -> rc_rest)
              (Hashtbl.length s.pages * 1000);
          let r = (try Some (Fault.dup caps s p.pgdir pgdir (share s) :: l) with Error _ -> Fault.release pgdir l; None) in
          Proc.part_add (rf_kind s.kind) (rf_since t0);
          r) (Some []) p.segs in
""")
sub('kernels/9pi/processes/Sysproc.ml', """    let segs = match segs with Some l -> List.rev l | None -> raise (Error enovmem) in
    let fg, pg, eg = groups p flag in
""", """    let segs = match segs with Some l -> List.rev l | None -> raise (Error enovmem) in
    let t0 = Machine.timer_now () in
    let fg, pg, eg = groups p flag in
    Proc.part_add rf_groups (rf_since t0);
""")

# the walk
sub('kernels/9pi/files/Kchan.ml', """let findmount (pg : pgrp) c =""", """let wk_since t0 = (Machine.timer_now () - t0) land 0x3fffffff
let wk_kfs = Proc.part "walk-dev x"
let wk_dev = Proc.part "walk-dev other"
let wk_miss = Proc.part "walk-miss"
let wk_mount = Proc.part "walk-mount"
let findmount (pg : pgrp) c =""")
sub('kernels/9pi/files/Kchan.ml', """let domount (pg : pgrp) c =
  match findmount pg c with""", """let domount (pg : pgrp) c =
  let t0 = Machine.timer_now () in
  let r = findmount pg c in
  Proc.part_add wk_mount (wk_since t0);
  match r with""")
sub('kernels/9pi/files/Kchan.ml', """          let nc = copy m in
          nc.qid <- (Dev.find m.dev).Dev.walk m nc e;
          nc.cname <- join c.cname e;
          nc
        with Error err -> try_ rest (Some err)) in""", """          let nc = copy m in
          let t0 = Machine.timer_now () in
          (try nc.qid <- (Dev.find m.dev).Dev.walk m nc e
           with ex -> Proc.part_add wk_miss (wk_since t0); raise ex);
          Proc.part_add (if m.dev = 'x' then wk_kfs else wk_dev) (wk_since t0);
          nc.cname <- join c.cname e;
          nc
        with Error err -> try_ rest (Some err)) in""")

# the environment's log
sub('lib_core/system/plan9/Unix.ml', """  known := List.filter_map entry (List.sort compare names);
""", """  known := List.filter_map entry (List.sort compare names);
  prerr_endline ("ENVR " ^ Sys.argv.(0) ^ " " ^ string_of_int (List.length !known) ^ " "
    ^ string_of_int (List.fold_left (fun a (_, kv) -> a + String.length kv) 0 !known));
""")
sub('lib_core/system/plan9/Unix.ml', """    let wrote = ref false in
""", """    let wrote = ref false and names = ref [] in
""")
sub('lib_core/system/plan9/Unix.ml', """            wrote := true;
""", """            wrote := true;
            names := name :: !names;
""")
sub('lib_core/system/plan9/Unix.ml', """    last_given := env;
""", """    last_given := env;
    if !names <> [] then begin
      let ns = List.rev !names in
      prerr_endline ("ENVU " ^ Sys.argv.(0) ^ (if trusted then " d " else " a ")
        ^ string_of_int (List.length ns) ^ " "
        ^ String.concat "," (List.filteri (fun i _ -> i < 6) ns))
    end;
""")
print("patched")
