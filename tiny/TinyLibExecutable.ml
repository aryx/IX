(*s: tiny/TinyLibExecutable.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyLibExecutable.mli *)

module M = TinyLibMachine

(*****************************************************************************)
(* The objects *)
(*****************************************************************************)

(*s: function [[TinyLibExecutable.show_item]] *)
(* (for tiny-ml, which leaves the attributes out; through mlpp, under
 * OCaml or mini-ml, the derived one after it replaces it) *)
let show_item _ = "NO DERIVING"
[@@warning "-32"]
(*e: function [[TinyLibExecutable.show_item]] *)

(*s: type [[TinyLibExecutable.label]] *)
(* See TinyLibExecutable.mli *)
type label = M.sym
[@@deriving show]
(*e: type [[TinyLibExecutable.label]] *)

(*s: type [[TinyLibExecutable.reloc]] *)
type reloc = int * M.place * M.target
[@@deriving show]
(*e: type [[TinyLibExecutable.reloc]] *)

(*s: type [[TinyLibExecutable.item]] *)
type item =
  | Chunk of string * reloc list
  | Layout of M.layout
[@@deriving show]
(*e: type [[TinyLibExecutable.item]] *)

type obj = [%mli]


(*s: function [[TinyLibExecutable.word_bytes]] *)
(* a word's bytes, low byte first: the memory's order *)
let word_bytes (w : M.word) : string =
  String.init 4 (fun i ->
    Char.chr
      (Int32.to_int
         (Int32.logand (Int32.shift_right_logical w (8 * i))
            (Int32.of_int 0xff))))
(*e: function [[TinyLibExecutable.word_bytes]] *)

(*s: function [[TinyLibExecutable.code]] *)
(* a chunk of the instructions' words, with the places in them that the
 * link fills *)
let code (is : M.instr list) (relocs : reloc list) : item =
  Chunk
    (String.concat ""
       (List.map (fun i -> word_bytes (Int32.of_int (M.encode i))) is),
     relocs)
(*e: function [[TinyLibExecutable.code]] *)

(*s: function [[TinyLibExecutable.small]] *)
(* li takes one instruction for a number that fits in 16 bits, two
 * otherwise, one per half. A word is signed, so a compiler's 0xfffffff0
 * is -16, which takes one instruction. *)
let small (v : M.word) : bool =
  Int32.compare v (Int32.of_int (-32768)) >= 0
  && Int32.compare v (Int32.of_int 32767) <= 0
(*e: function [[TinyLibExecutable.small]] *)
(*s: function [[TinyLibExecutable.half]] *)
let half (v : M.word) (shift : int) : int =
  Int32.to_int
    (Int32.logand (Int32.shift_right_logical v shift) (Int32.of_int 0xffff))
(*e: function [[TinyLibExecutable.half]] *)

(*s: function [[TinyLibExecutable.assemble_line]] *)
let assemble_line (l : M.line) : item =
  let to_ s k = [ (0, k, M.Name s) ] in
  match l with
  | M.Instr i -> code [ i ] []
  | M.Instr_at (i, k, t) -> code [ i ] [ (0, k, t) ]
  | M.Machine m ->
      Chunk (word_bytes (Int32.of_int (M.encode_machine m)), [])
  | M.Li (d, v) when small v ->
      code [ M.Alui (M.Add, d, 0, Int32.to_int v) ] []
  | M.Li (d, v) ->
      code [ M.Lui (d, half v 16); M.Alui (M.Or, d, d, half v 0) ] []
  | M.La (d, s) ->
      code [ M.Lui (d, 0); M.Alui (M.Or, d, d, 0) ]
        [ (0, M.Hi, M.Name s); (4, M.Lo, M.Name s) ]
  | M.Mov (d, a) -> code [ M.Alui (M.Add, d, a, 0) ] []
  | M.Call s -> code [ M.Jal (M.lr, 0) ] (to_ s M.Pc)
  | M.Jump s -> code [ M.Jal (0, 0) ] (to_ s M.Pc)
  | M.Branch_to (c, d, a, s) -> code [ M.Branch (c, d, a, 0) ] (to_ s M.Pc)
  | M.Ret -> code [ M.Jalr (0, M.lr, 0) ] []
  | M.Bytes bs ->
      Chunk
        (String.concat "" (List.map (fun b -> String.make 1 (Char.chr b)) bs),
         [])
  | M.Ascii s -> Chunk (s, [])
  | M.Word v -> Chunk (word_bytes v, [])
  | M.Word_sym s -> Chunk (word_bytes Int32.zero, to_ s M.Full)
  (* (the lines the link uses to place things, passed on as they are) *)
  | M.Layout l -> Layout l
(*e: function [[TinyLibExecutable.assemble_line]] *)

(*s: function [[TinyLibExecutable.of_items]] *)
(* Each file starts on a word's boundary: one may end with bytes and
 * the next begin with code. *)
let of_items (items : item list) : obj = Layout (M.Align 4) :: items
(*e: function [[TinyLibExecutable.of_items]] *)

(*s: function [[TinyLibExecutable.assemble]] *)
let assemble (lines : M.line list) : obj =
  of_items (List.map assemble_line lines)
(*e: function [[TinyLibExecutable.assemble]] *)

(*****************************************************************************)
(* The files *)
(*****************************************************************************)

(*s: function [[TinyLibExecutable.starts]] *)
(* does s start with m *)
let starts (s : string) (m : string) : bool =
  String.length s >= String.length m
  && String.sub s 0 (String.length m) = m
(*e: function [[TinyLibExecutable.starts]] *)

(*s: constant [[TinyLibExecutable.magic]] *)
(* (Marshal's bytes follow it. tiny-ml's Marshal stops the program on
 * bytes it cannot read, so a file that is not an object must be found
 * out first. Version 5: an object holds items, no longer the assembly's
 * lines. Version 6: the items that lay out memory are one Layout; an
 * older object is refused, not misread.) *)
let magic = "tiny-object 6\n"
(*e: constant [[TinyLibExecutable.magic]] *)

(*s: function [[TinyLibExecutable.coloured]] *)
(* A marshalled value's bytes, the same whichever Marshal wrote them.
 * OCaml 5's sets two bits, a block's colour for its collector, in the
 * header of a block of 8 fields or more, or of a tag of 16 or more;
 * OCaml 4's and tiny-ml's leave them clear, and a reader ignores them.
 * But a file's bytes must not say which OCaml compiled the tool that
 * wrote it: the library the host makes is compared with the one
 * tiny-ml makes on the machine. So plain() clears the two bits in
 * each such header, which it finds by reading the value's codes, after
 * Marshal's 20 bytes of header (there must be no float and no
 * closure). coloured() asks the Marshal at hand, by marshalling an
 * array of 8: with tiny-ml's and OCaml 4's there is nothing to clear,
 * and the bytes are not read. *)
let coloured () : bool =
  let probe = Marshal.to_string (Array.make 8 0) [ Marshal.No_sharing ] in
  Char.code probe.[23] land 3 <> 0
(*e: function [[TinyLibExecutable.coloured]] *)

(*s: function [[TinyLibExecutable.plain]] *)
let plain (s : Common.blob) : Common.blob =
  if not (coloured ()) then s
  else begin
    let b = Bytes.of_string s in
    let byte k = Char.code s.[k] in
    let i = ref 20 and values = ref 1 in
    while !values > 0 do
      let c = byte !i in
      incr i;
      decr values;
      if c >= 0x80 then values := !values + ((c lsr 4) land 7)
      else if c >= 0x40 then ()
      else if c >= 0x20 then i := !i + c - 0x20
      else if c <= 0x03 then i := !i + (1 lsl c)
      else if c <= 0x06 then i := !i + (1 lsl (c - 4))
      else if c = 0x08 then begin
        Bytes.set b (!i + 2) (Char.chr (byte (!i + 2) land 0xfc));
        values :=
          !values + (byte !i lsl 14) + (byte (!i + 1) lsl 6)
          + (byte (!i + 2) lsr 2);
        i := !i + 4
      end
      else if c = 0x09 then i := !i + 1 + byte !i
      else if c = 0x0A then
        i := !i + 4 + (byte !i lsl 24) + (byte (!i + 1) lsl 16)
             + (byte (!i + 2) lsl 8) + byte (!i + 3)
      else M.error "a marshalled value with a float or a closure"
    done;
    Bytes.to_string b
  end
(*e: function [[TinyLibExecutable.plain]] *)

(*s: module [[TinyLibExecutable.Object]] *)
(* checks the magic, and returns where the line of the compile's flags
 * ends *)
let flags_line (s : string) : int =
  if not (starts s magic) then
    M.error "not an object of this tiny-as's (tiny-object 6): rebuild it";
  match String.index_from_opt s (String.length magic) '\n' with
  | Some i -> i
  | None -> M.error "an object cut short"

module Object = struct
  (* (the compile's flags are on the line after the magic one, a word
   * each: their names have no blank) *)
  let encode (flags : string list) (items : obj) : Common.blob =
    magic ^ String.concat " " flags ^ "\n"
    ^ plain (Marshal.to_string items [ Marshal.No_sharing ])
  let decode (s : Common.blob) : obj =
    Marshal.from_string s (flags_line s + 1)
  let flags (s : Common.blob) : string list =
    let n = String.length magic in
    List.filter (fun w -> w <> "")
      (String.split_on_char ' ' (String.sub s n (flags_line s - n)))
end
(*e: module [[TinyLibExecutable.Object]] *)

type archive = [%mli]

(*s: module [[TinyLibExecutable.Archive]] *)
(* An archive is its magic line, then for each member a line with its
 * name and size, followed by its bytes. This is Unix's ar header before
 * each member, whose 60 bytes hold a name, a date, an owner, a mode and
 * a size; only the name and the size are kept here. *)
let archive_magic = "tiny-archive 1\n"
module Archive = struct
  let is (s : Common.blob) : bool = starts s archive_magic
  let encode (members : archive) : Common.blob =
    archive_magic
    ^ String.concat ""
        (List.map (fun (name, o) ->
           if not (starts o magic) then M.error (name ^ ": not an object");
           if String.contains name ' ' || String.contains name '\n' then
             M.error (name ^ ": a member's name has no blank");
           name ^ " " ^ string_of_int (String.length o) ^ "\n" ^ o)
           members)
  let decode (s : Common.blob) : archive =
    if not (starts s archive_magic) then M.error "not an archive";
    let rec from i =
      if i >= String.length s then []
      else
        let nl =
          match String.index_from_opt s i '\n' with
          | Some nl -> nl
          | None -> M.error "a damaged archive" in
        match String.split_on_char ' ' (String.sub s i (nl - i)) with
        | [ name; size ] ->
            let n =
              match int_of_string_opt size with
              | Some n when n >= 0 && nl + 1 + n <= String.length s -> n
              | _ -> M.error "a damaged archive" in
            (name, String.sub s (nl + 1) n) :: from (nl + 1 + n)
        | _ -> M.error "a damaged archive" in
    from (String.length archive_magic)
end
(*e: module [[TinyLibExecutable.Archive]] *)

(*****************************************************************************)
(* The symbols *)
(*****************************************************************************)

type address = [%mli]
type symbols = [%mli]

(*s: function [[TinyLibExecutable.local]] *)
(* a compiler's local label ends with a dot, an L and digits *)
let local (name : label) : bool =
  match String.rindex_opt name '.' with
  | Some i when i + 2 < String.length name && name.[i + 1] = 'L' ->
      String.for_all (fun c -> c >= '0' && c <= '9')
        (String.sub name (i + 2) (String.length name - i - 2))
  | _ -> false
(*e: function [[TinyLibExecutable.local]] *)

(*s: function [[TinyLibExecutable.clean]] *)
(* shortens a tiny-ml function's label, <unit>.f<number>_<name>, to
 * <name> (but not fun, an anonymous function's) *)
let clean (name : label) : string =
  let n = String.length name in
  let digit c = c >= '0' && c <= '9' in
  let rec find i =
    if i + 2 >= n then None
    else if name.[i] = '.' && name.[i + 1] = 'f' && digit name.[i + 2] then
      Some i
    else find (i + 1) in
  match find 0 with
  | Some i ->
      let rec skip j = if j < n && digit name.[j] then skip (j + 1) else j in
      let j = skip (i + 2) in
      if j < n && name.[j] = '_' then
        (let short = String.sub name (j + 1) (n - j - 1) in
         if short = "fun" then name else short)
      else name
  | None -> name
(*e: function [[TinyLibExecutable.clean]] *)

(*s: function [[TinyLibExecutable.labels]] *)
let labels (text : string) : symbols =
  let l =
    text
    |> String.split_on_char '\n'
    |> List.filter_map (fun line ->
      match String.split_on_char ' ' line with
      | [ a; l ] when not (local l) ->
          (match int_of_string_opt ("0x" ^ a) with
           | Some a -> Some (l, a)
           | None -> None)
      | _ -> None) in
  l |> List.sort (fun (_, a) (_, b) -> compare a b) |> Array.of_list
(*e: function [[TinyLibExecutable.labels]] *)

(*s: function [[TinyLibExecutable.find]] *)
(* finds the function that pc is in, by halving the search *)
let find (funcs : symbols) (pc : address) : (string * address) option =
  let rec go lo hi =
    if hi - lo <= 1 then lo
    else
      let mid = (lo + hi) / 2 in
      if snd funcs.(mid) <= pc then go mid hi else go lo mid in
  if Array.length funcs = 0 || pc < snd funcs.(0) then None
  else
    let name, a = funcs.(go 0 (Array.length funcs)) in
    Some (clean name, a)
(*e: function [[TinyLibExecutable.find]] *)

(*s: function [[TinyLibExecutable.address]] *)
let address (funcs : symbols) (name : string) : address option =
  let rec go i =
    if i >= Array.length funcs then None
    else
      let l, a = funcs.(i) in
      if l = name || clean l = name then Some a else go (i + 1) in
  go 0
(*e: function [[TinyLibExecutable.address]] *)

(*****************************************************************************)
(* The manifests *)
(*****************************************************************************)

(*s: type [[TinyLibExecutable.taken]] *)
type taken = Command_line | Archive_member of string
(*e: type [[TinyLibExecutable.taken]] *)
type ppath = [%mli]
type linked = [%mli]
(*s: type [[TinyLibExecutable.manifest]] *)
type manifest = { m_program : string; m_units : linked list }
(*e: type [[TinyLibExecutable.manifest]] *)

(*s: function [[TinyLibExecutable.manifest]] *)
let manifest (program : string) (objects : (string * taken * string list) list)
    (source : string -> taken -> string option) : manifest =
  { m_program = program;
    m_units =
      List.map (fun (o, t, flags) ->
        { l_object = o;
          l_source = Option.map (fun s -> Ppath s) (source o t);
          l_flags = flags;
          l_taken = t })
        objects }
(*e: function [[TinyLibExecutable.manifest]] *)

(*s: module [[TinyLibExecutable.Manifest]] *)
(* (as with an object's magic, 3 is the format's version: a source is a
 * ppath since 2, and the flags it was read with are there since 3) *)
let manifest_magic = "tiny-manifest 3\n"
module Manifest = struct
  let encode (m : manifest) : Common.blob =
    manifest_magic ^ plain (Marshal.to_string m [ Marshal.No_sharing ])
end
(*e: module [[TinyLibExecutable.Manifest]] *)
(*e: tiny/TinyLibExecutable.ml *)
