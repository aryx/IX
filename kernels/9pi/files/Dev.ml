(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Dev.mli *)

open Types
open Errors

type t = {
  dc : char;
  drune : int;
  name : string;
  attach : string -> chan;
  walk : chan -> chan -> string -> qid;
  clone : chan -> chan -> unit;
  clunk : chan -> unit;
  stat : chan -> dir;
  dirs : chan -> dir list;
  open_ : chan -> mode -> chan;
  create : chan -> string -> mode -> int -> unit;
  read : chan -> int -> int -> string;
  read_to : chan -> int -> int -> int -> (int -> int -> int -> unit) -> int option;
  write : chan -> string -> int -> int;
  remove : chan -> unit;
  wstat : chan -> dir -> unit;
  close : chan -> unit;
}

let perm () = raise (Error eperm)

let default dc name = {
  dc = dc;
  drune = Char.code dc;
  name = name;
  attach = (fun _ -> perm ());
  walk = (fun _ _ _ -> perm ());
  clone = (fun _ _ -> ());
  clunk = (fun _ -> ());
  stat = (fun _ -> perm ());
  dirs = (fun _ -> perm ());
  open_ = (fun _ _ -> perm ());
  create = (fun _ _ _ _ -> perm ());
  read = (fun _ _ _ -> perm ());
  read_to = (fun _ _ _ _ _ -> None);
  write = (fun _ _ _ -> perm ());
  remove = (fun _ -> perm ());
  wstat = (fun _ _ -> perm ());
  close = (fun _ -> ());
}

let devtab = ref []

(* opti: the devices by their letter too, an array: find is called
 * several times for each name a path walks (Kchan's step, copy,
 * clunk), and the list's search was 8% of the kernel's instructions in
 * a walk (plan_9pi_self_speed.md, 2026-12-24).
 * old: find searched devtab alone *)
let by_letter : t option array = Array.make 256 None
let index () =
  Array.fill by_letter 0 256 None;
  List.iter (fun d -> by_letter.(Char.code d.dc) <- Some d) (List.rev !devtab)

let register d = devtab := !devtab @ [ d ]; index ()

let set_rune dc r =
  devtab := List.map (fun d -> if d.dc = dc then { d with drune = r } else d) !devtab;
  index ()

let all () = !devtab

let find dc =
  match by_letter.(Char.code dc) with
  | Some d -> d
  | None -> raise (Error ebadsharp)

(* a rune in UTF-8 *)
let utf8 r =
  let b v = String.make 1 (Char.chr v) in
  if r < 0x80 then b r
  else if r < 0x800 then b (0xc0 lor (r lsr 6)) ^ b (0x80 lor (r land 0x3f))
  else if r < 0x10000 then b (0xe0 lor (r lsr 12)) ^ b (0x80 lor ((r lsr 6) land 0x3f)) ^ b (0x80 lor (r land 0x3f))
  else b (0xf0 lor (r lsr 18)) ^ b (0x80 lor ((r lsr 12) land 0x3f)) ^ b (0x80 lor ((r lsr 6) land 0x3f)) ^ b (0x80 lor (r land 0x3f))

let rune_of dc =
  match by_letter.(Char.code dc) with Some d -> d.drune | None -> Char.code dc

let find_rune r =
  try List.find (fun d -> d.drune = r) !devtab
  with Not_found -> raise (Error ebadsharp)

let attach dc devno qid =
  { dev = dc; devno = devno; qid = qid; offset = 0; opened = None; cname = "#" ^ utf8 (rune_of dc);
    umh = []; dri = 0; snap = []; cref = 1; fid = 0 }

let eve = ref ""
let kerndate = ref 0
let seconds = ref (fun () -> 0)
(* the clock: the seconds since 1970 when the kernel started. 0 until
 * someone says (a write to /dev/time: ix's boot.rc), as 9pi's on a
 * board with no clock chip: its time is then the seconds since the
 * start. The time a file system writes is the kernel's date's until then. *)
let epoch = ref 0
let now () = (if !epoch = 0 then !kerndate else !epoch) + !seconds ()

let mkdir (c : chan) name qid length perm =
  { d_name = name; d_qid = qid; d_perm = perm; d_length = length; d_lenhi = 0; d_atime = !seconds (); d_mtime = !kerndate;
    d_uid = !eve; d_gid = !eve; d_muid = !eve; d_type = c.dev; d_dev = c.devno }

(*****************************************************************************)
(* A fixed tree *)
(*****************************************************************************)

type dirtab = { dname : string; dqid : qid; dlength : int; dperm : int }

let tab_walk entries parent (c : chan) (_ : chan) name =
  if c.qid.typ <> Qt_dir then raise (Error enotdir)
  else if name = ".." then parent c.qid.path
  else
    try (List.find (fun d -> d.dname = name) (entries c.qid.path)).dqid
    with Not_found -> raise (Error enonexist)

let tab_stat root entries parent (c : chan) =
  let q = parent c.qid.path in
  if q.path = c.qid.path then mkdir c root c.qid 0 0o555
  else
    try
      let d = List.find (fun d -> d.dqid.path = c.qid.path) (entries q.path) in
      mkdir c d.dname d.dqid d.dlength d.dperm
    with Not_found -> raise (Error enonexist)

let tab_dirs entries (c : chan) = List.map (fun d -> mkdir c d.dname d.dqid d.dlength d.dperm) (entries c.qid.path)

let tab_open (c : chan) m =
  if c.qid.typ = Qt_dir && m.access <> Oread then raise (Error eisdir);
  c

let perm_check (perm : int) (m : mode) =
  let want =
    match m.access with Oread -> 4 | Owrite -> 2 | Ordwr -> 6 | Oexec -> 0 in
  let want = if m.trunc then want lor 2 else want in
  if (perm lsr 6) land want <> want then raise (Error eperm)

let perm_of (c : chan) : int option =
  if c.dev = 'M' then None else
  match (find c.dev).stat c with d -> Some d.d_perm | exception Error _ -> None

(*****************************************************************************)
(* The machine-independent entry *)
(*****************************************************************************)

let byte v = String.make 1 (Char.chr (v land 0xff))
let le16 v = byte v ^ byte (v lsr 8)
let le32 v = Machine.le32 v
(* (old: le64 v, an int as 8 bytes, and str s, a string after its
 * length: encode's, below, which writes them itself) *)

(* a 32-bit unsigned field kept as its low 31 bits (a time, past 2^30
 * since 2004: the Pi1's ints; 2^31, in 2038, is out of reach), bit 31
 * written 0; -1 (~0: wstat's unchanged) all ones *)
let u31 v =
  if v = -1 then le32 (-1) else byte v ^ byte (v lsr 8) ^ byte (v lsr 16) ^ byte ((v lsr 24) land 0x7f)

(* wstat's "unchanged" fields (-1) written back as all ones.
 * opti: the bytes into one buffer, the same as byte, le16, le32, u31
 * and str say: an entry was some forty strings of a byte or two joined,
 * each join a copy of all after it, 83 µs an entry under QEMU, 1.3
 * million entries in make self (plan_9pi_self_speed.md, 2026-11-28).
 * old: le16 (rune_of d.d_type) ^ u31 d.d_dev ^ ... ^ str d.d_muid,
 * then le16 (String.length body) ^ body *)
let encode d =
  let dir = d.d_qid.typ = Qt_dir in
  let b = Buffer.create 96 in
  let b8 v = Buffer.add_char b (Char.chr (v land 0xff)) in
  let b16 v = b8 v; b8 (v lsr 8) in
  (* (le32's: by asr, as Machine's) *)
  let b32 v = b16 (v land 0xffff); b16 ((v asr 16) land 0xffff) in
  let b31 v =
    if v = -1 then b32 (-1)
    else begin
      b8 v; b8 (v lsr 8); b8 (v lsr 16); b8 ((v lsr 24) land 0x7f)
    end in
  let bstr s = b16 (String.length s); Buffer.add_string b s in
  b16 (rune_of d.d_type); b31 d.d_dev;
  b8 (if dir then 0x80 else 0); b31 d.d_qid.vers; b31 d.d_qid.path; b32 0;
  (* the mode: DMDIR the top byte's bit *)
  if d.d_perm = -1 then b32 (-1)
  else begin
    b8 d.d_perm; b8 (d.d_perm lsr 8); b8 (d.d_perm lsr 16);
    b8 ((d.d_perm lsr 24) lor (if dir then 0x80 else 0))
  end;
  b31 d.d_atime; b31 d.d_mtime;
  (* the length: d_lenhi's 2^30s over d_length's 30 bits *)
  if d.d_length = -1 then begin b32 (-1); b32 (-1) end
  else begin
    b8 d.d_length; b8 (d.d_length lsr 8); b8 (d.d_length lsr 16);
    b8 (((d.d_length lsr 24) land 0x3f) lor ((d.d_lenhi land 3) lsl 6));
    b32 (d.d_lenhi lsr 2)
  end;
  bstr d.d_name; bstr d.d_uid; bstr d.d_gid; bstr d.d_muid;
  le16 (Buffer.length b) ^ Buffer.contents b

let get8 s o = Char.code s.[o]
let get16 s o = get8 s o lor (get8 s (o + 1) lsl 8)
(* a 32-bit field as C's int: ~0, wstat's "unchanged", is -1 *)
let get32 s o = Machine.get_le32 s o

(* u31's reading: a 32-bit field's low 31 bits (~0: -1) *)
let getu31 s o =
  if get32 s o = -1 then -1 else get16 s o lor (get8 s (o + 2) lsl 16) lor ((get8 s (o + 3) land 0x7f) lsl 24)
let getstr s o =
  let n = get16 s o in
  if o + 2 + n > String.length s then raise (Error ebadstat);
  String.sub s (o + 2) n, o + 2 + n

let decode s =
  if String.length s < 49 || get16 s 0 + 2 > String.length s then raise (Error ebadstat);
  let name, o = getstr s 41 in
  let uid, o = getstr s o in
  let gid, o = getstr s o in
  let muid, _ = getstr s o in
  (* the mode's bits but DMDIR (the qid's type), or -1 (~0) *)
  let mode = if get32 s 21 = -1 then -1 else get8 s 21 lor (get8 s 22 lsl 8) lor (get8 s 23 lsl 16) lor ((get8 s 24 land 0x3f) lsl 24) in
  { d_type = Char.chr (get8 s 2); d_dev = getu31 s 4;
    d_qid = { typ = (if get8 s 8 land 0x80 <> 0 then Qt_dir else Qt_file); vers = getu31 s 9; path = getu31 s 13 };
    d_perm = mode; d_atime = getu31 s 25; d_mtime = getu31 s 29;
    (* ~0 (wstat's unchanged): -1 *)
    d_length = (if get32 s 33 = -1 then -1 else get16 s 33 lor (get8 s 35 lsl 16) lor ((get8 s 36 land 0x3f) lsl 24));
    d_lenhi = (if get32 s 33 = -1 then -1 else (get8 s 36 lsr 6) lor (get16 s 37 lsl 2));
    d_name = name; d_uid = uid; d_gid = gid; d_muid = muid }

let rec drop n l = if n <= 0 then l else match l with [] -> [] | _ :: r -> drop (n - 1) r

let dirread dirs dri n =
  let b = Buffer.create n in
  let rec go l k =
    match l with
    | [] -> k
    | d :: rest ->
        let e = encode d in
        if Buffer.length b + String.length e > n then k else begin Buffer.add_string b e; go rest (k + 1) end in
  let k = go (drop dri dirs) 0 in
  if k = 0 && drop dri dirs <> [] then raise (Error "i/o count too small");
  Buffer.contents b, k

let quote s =
  let special c = try ignore (String.index " \t\n'`^#*[]=|&;()<>{}$\"" c); true with Not_found -> false in
  let needs = s = "" || (let r = ref false in for i = 0 to String.length s - 1 do if special s.[i] then r := true done; !r) in
  if not needs then s
  else begin
    let b = Buffer.create (String.length s + 2) in
    Buffer.add_char b '\'';
    for i = 0 to String.length s - 1 do
      if s.[i] = '\'' then Buffer.add_char b '\'';
      Buffer.add_char b s.[i]
    done;
    Buffer.add_char b '\'';
    Buffer.contents b
  end

