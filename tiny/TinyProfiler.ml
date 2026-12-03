(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyProfiler.mli *)

module TSys = TinyLibSystem
module E = TinyLibExecutable

let usage = {|usage: tiny-prof [-n count] [-diff base] [-base hex] profile
         [-k file.map...] [-u file.map...]|}

(*****************************************************************************)
(* The profile *)
(*****************************************************************************)

(* Where an instruction ran: in the kernel or in a program, the base of
 * the window the machine ran in (a program's partition), and the
 * instruction's address. A profile's counts are keyed by where. *)
type space = Kernel | User
type spot = { space : space; base : E.address; pc : E.address }
type counts = (spot, int) Hashtbl.t

(* the letter of a space, as the profile and the report write it *)
let letter space = match space with Kernel -> "k" | User -> "u"

(* [add tbl k n] adds n to k's count, which is 0 when k has none (by
 * hand: OCaml's Option.value takes ~default, ix's does not) *)
let add tbl k n =
  Hashtbl.replace tbl k
    (n + (match Hashtbl.find_opt tbl k with Some m -> m | None -> 0))

(* Reads a profile's lines, "k|u base pc count"
 * (TinyMachineCPU.profile_lines()). *)
let read_profile caps (file : Fpath.t) : counts =
  let int_of_hex h = int_of_string ("0x" ^ h) in
  let counts = Hashtbl.create 4096 in
  List.iter (fun line ->
    match String.split_on_char ' ' line with
    | [ m; b; pc; n ] ->
        let space = if m = "k" then Kernel else User in
        add counts { space; base = int_of_hex b; pc = int_of_hex pc }
          (int_of_string n)
    | _ -> ()) (String.split_on_char '\n' (TSys.read_file caps file));
  counts

(* -diff: takes a shorter run's counts off, none going below 0 *)
let subtract (counts : counts) (base : counts) =
  Hashtbl.iter (fun k n ->
      match Hashtbl.find_opt counts k with
      | Some m -> Hashtbl.replace counts k (max 0 (m - n))
      | None -> ())
    base

(* Reads the functions of tiny-ld's maps (-map: "address label" lines),
 * sorted by address, so that find() gives the function an address is
 * in (TinyLibExecutable.find()). *)
let functions caps (files : Fpath.t list) : E.symbols =
  E.labels (String.concat "\n" (List.map (TSys.read_file caps) files))
let find funcs pc =
  match E.find funcs pc with Some (f, _) -> f | None -> "?"

(*****************************************************************************)
(* The report *)
(*****************************************************************************)

(* 1234567 as 1,234,567 *)
let commas n =
  let s = string_of_int n in
  let k = String.length s in
  String.concat "" (List.init k (fun i ->
    (if i > 0 && (k - i) mod 3 = 0 then "," else "") ^ String.make 1 s.[i]))

(* n as a percentage of total, rounded to a tenth. It is computed with
 * integers, which tiny-ml has; with their 31 bits, both are scaled down
 * first when total is large, so that n * 2000 fits. *)
let percent n total =
  if total = 0 then "0.0"
  else
    let g = max 1 (total / 100000) in
    let t = ((n / g * 2000 / (total / g)) + 1) / 2 in
    string_of_int (t / 10) ^ "." ^ string_of_int (t mod 10)

(* Sorts the most first, and equal counts by their keys, since a table's
 * order depends on its library: OCaml's and tiny-ml's differ. *)
let most (a, n) (b, m) = if n <> m then compare m n else compare a b
let sorted tbl = List.sort most (Hashtbl.fold (fun k n acc -> (k, n) :: acc) tbl [])

(* Finds the function each count is in, adds up each function's counts,
 * and sorts them, the most first: see TinyProfiler.mli. *)
let by_function (counts : counts) (kfuncs : E.symbols option)
    (ufuncs : E.symbols option) (named : E.address)
    : ((space * string) * int) list =
  let by = Hashtbl.create 256 in
  Hashtbl.iter (fun (k : spot) n ->
    let name =
      match k.space with
      | Kernel ->
          (match kfuncs with Some fs -> find fs k.pc | None -> "(the kernel)")
      | User when k.base <> named -> "(another program)"
      | User ->
          (match ufuncs with
           | Some fs -> find fs k.pc
           | None -> "(the program)") in
    add by (k.space, name) n) counts;
  sorted by

(*****************************************************************************)
(* The main *)
(*****************************************************************************)

(* The command line's options: the number of rows shown, the profile to
 * take off (-diff), the program's base (-base), the profile, the
 * kernel's maps (-k) and the program's (-u). *)
type options = {
  top : int; diff : Fpath.t option; named : E.address option;
  profile : Fpath.t; kmaps : Fpath.t list; umaps : Fpath.t list;
}

let rec options (o : options) args : options option =
  match args with
  | "-n" :: n :: rest -> options { o with top = int_of_string n } rest
  | "-diff" :: f :: rest -> options { o with diff = Some (Fpath.v f) } rest
  | "-base" :: b :: rest ->
      options { o with named = Some (int_of_string ("0x" ^ b)) } rest
  | file :: rest when file.[0] <> '-' ->
      (* the files after -k are the kernel's, after -u the program's *)
      let rec files k u kernel l =
        match l with
        | "-k" :: rest -> files k u true rest
        | "-u" :: rest -> files k u false rest
        | f :: rest ->
            if kernel then files (f :: k) u kernel rest
            else files k (f :: u) kernel rest
        | [] -> Fpath_.of_strings (List.rev k), Fpath_.of_strings (List.rev u) in
      let kmaps, umaps = files [] [] false rest in
      Some { o with profile = Fpath.v file; kmaps = kmaps; umaps = umaps }
  | _ -> None

let main (caps : < Cap.stdout; Cap.stderr; Cap.open_in; .. >)
    (argv : string array) : Exit.t =
  let print = TSys.print caps in
  let defaults = { top = 20; diff = None; named = None; profile = Fpath.v ".";
               kmaps = []; umaps = [] } in
  match options defaults (List.tl (Array.to_list argv)) with
  | None -> TSys.eprint caps (usage ^ "\n"); Exit.Code 2
  | Some o ->
      let counts = read_profile caps o.profile in
      Option.iter (fun f -> subtract counts (read_profile caps f)) o.diff;
      (* the totals: the kernel's, and each program's by its window's base *)
      let kernel = ref 0 and programs = Hashtbl.create 8 in
      Hashtbl.iter (fun (k : spot) n ->
        match k.space with
        | Kernel -> kernel := !kernel + n
        | User -> add programs k.base n) counts;
      let user = Hashtbl.fold (fun _ n acc -> acc + n) programs 0 in
      let total = !kernel + user in
      (* the program that -u's maps are for: -base's, else the one that
       * ran most *)
      let named = match o.named with
        | Some b -> b
        | None ->
            fst (Hashtbl.fold (fun b n (bb, bn) ->
                if n > bn || (n = bn && b < bb) then (b, n) else (bb, bn))
              programs (0, -1)) in
      let maps fs = if fs = [] then None else Some (functions caps fs) in
      let funcs = by_function counts (maps o.kmaps) (maps o.umaps) named in
      print (Printf.sprintf "%s instructions: the kernel %s%%, programs %s%%\n"
        (commas total) (percent !kernel total) (percent user total));
      let ran = List.filter (fun (_, n) -> n > 0) (sorted programs) in
      if List.length ran > 1 then
        print (Printf.sprintf
          "programs, by their window's base: %s (-u is the one at %x)\n"
          (String.concat ", "
             (List.map (fun (b, n) -> Printf.sprintf "%x %s" b (commas n)) ran))
          named);
      print (Printf.sprintf "%12s %6s     function\n" "count" "%");
      List.iteri (fun i ((space, name), n) ->
        if i < o.top && n > 0 then
          print (Printf.sprintf "%12s %6s  %s  %s\n" (commas n)
            (percent n total) (letter space) name)) funcs;
      Exit.OK

let () = TSys.main "tiny-prof" main
