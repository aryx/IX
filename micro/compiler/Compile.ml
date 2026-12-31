(*s: micro/compiler/Compile.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The code generator: a module's items to the machine's instructions,
 * whole program (the modules one after the other, the library's first,
 * in one state), then the image. It reads the items Types checked: no
 * type is needed, every global name, constructor and field being
 * qualified.
 *
 * The scheme, with micro/docs/machine.md:
 * - a local is a slot of the frame, found by the words the frame has
 *   pushed (env's depth); a let pushes its value and, the body done,
 *   slides the result into its slot (SETLOCAL);
 * - a function is a closure: a code's label, then its free variables;
 *   fun a b -> e has code that takes its two arguments at once, and at
 *   the closure's field 0 code that takes one (one_by_one);
 * - a toplevel function is a static closure in the image; any other
 *   toplevel value is a slot that the module's code fills;
 * - a call pushes the arguments, the last first, then the function;
 *   then, if the function is known (a toplevel one, or a local one
 *   named) and given all its arguments, CALL its code, else one CALL
 *   an argument; in tail position, a jump;
 * - a match keeps the value in a slot and tries the cases in order,
 *   each pattern tests then loads its names; none: Match_failure;
 * - a primitive (an external) is its instructions, inline.
 *
 * Its parts, in order: Emit (the items, the state, what emits them),
 * Prims (the primitives), Expr (the patterns and the expressions); and
 * here, the toplevel's items, then the image.
 *
 * dropped:
 * Against tiny-ml's back end (TinyML's Compile, Machine, Opti and
 * Link): the registers, which hold the top of tiny-ml's stack, and the
 * shadow stack of values beside the machine's; Opti's other
 * optimizations, such as erase, a capability here being passed as the
 * int 0; and separate compilation, a unit and its .tmi then tiny-lk's
 * link.
 *)

(*****************************************************************************)
(* Toplevel *)
(*****************************************************************************)

(*s: function [[Compile.is_fun]] *)
let is_fun (e : Tree.expr) : bool =
  match e with Tree.Fun _ -> true | _ -> false
(*e: function [[Compile.is_fun]] *)

(*s: function [[Compile.static_fun]] *)
(* A toplevel function: a static closure, its slot holding it. *)
let static_fun (st : Emit.state) (x : string) (f : Tree.expr) (l : string)
    (k : Emit.known) : unit =
  let name = st.modname ^ "." ^ x in
  st.current <- name;
  let xs, body = Expr.params f in
  ignore (Expr.lambda st (Emit.nowhere ()) [] xs body (fst k));
  let clo = Emit.block st 247 [ Emit.Lab (Expr.one_by_one st k name []) ] in
  st.globals <- Emit.Word (Emit.Lab clo) :: Emit.Label l :: st.globals
(*e: function [[Compile.static_fun]] *)

(*s: function [[Compile.has_values]] *)
(* [has_values items]: a toplevel name of the module is not a function,
 * so its slot may hold a block of the heap. A function's holds its
 * static closure (static_fun), which no collection moves. *)
let has_values (items : Tree.item list) : bool =
  items |> List.exists (fun (it : Tree.item) ->
      match it with
      | Tree.Ilet (_, bs, _) -> List.exists (fun (_, e) -> not (is_fun e)) bs
      | _ -> false)
(*e: function [[Compile.has_values]] *)

(*s: functions [[Compile]] size of a body *)
(* opti: inline()'s functions, as tiny-ml's but smaller: a body of 8
 * nodes at most (Heap.get, String.length, incr). tiny-ml's 35 made the
 * boot image 45% bigger and the boot 18% slower, compiling all that
 * code; 8 makes it 4% bigger and 2% faster. A function, a match or a
 * handler in a body counts as too many (a match's failure would say
 * the caller's file). *)
let rec nodes (e : Tree.expr) : int =
  match e with
  | Tree.Int _ | Tree.Char _ | Tree.String _ | Tree.Var _ -> 1
  | Tree.Constr (_, es) -> sum es
  | Tree.Tuple es -> sum es
  | Tree.Apply (f, es) -> sum (f :: es)
  | Tree.Let (bs, b) -> sum (b :: List.map snd bs)
  | Tree.If (a, b, c) -> sum [ a; b; c ]
  | Tree.Seq (a, b) -> sum [ a; b ]
  | Tree.While (a, b) -> sum [ a; b ]
  | Tree.For (_, a, b, c) -> sum [ a; b; c ]
  | Tree.Record fs -> sum (List.map snd fs)
  | Tree.With (e, fs) -> sum (e :: List.map snd fs)
  | Tree.Field (e, _) -> sum [ e ]
  | Tree.Setfield (e, _, v) -> sum [ e; v ]
  | Tree.Annot (e, _) -> nodes e
  | _ -> 1000

(* [sum l]: one node, and l's. *)
and sum (l : Tree.expr list) : int = List.fold_left (fun n e -> n + nodes e) 1 l
(*e: functions [[Compile]] size of a body *)

(*s: functions [[Compile]] cost of a body *)
(* e ends by raising: an error's path, rarely run, which made where it
 * is called would only make the callers bigger (tiny-ml's raises) *)
let rec raises (e : Tree.expr) : bool =
  match e with
  | Tree.Apply (Tree.Var f, _) ->
      List.mem f [ "Stdlib.raise"; "Stdlib.failwith"; "Stdlib.invalid_arg" ]
  | Tree.Seq (_, b) -> raises b
  | Tree.Let (_, b) -> raises b
  | Tree.Annot (e, _) -> raises e
  | _ -> false

(* A body's nodes for inline(): a check that raises, if c then raise ...
 * else e, counts as e alone, so that String.get, Bytes.set and
 * Array.get are inlined. opti: Web.wp "OCaml" 2.9% fewer instructions,
 * speed.sh's session 1.2%; the boot image 1.4% bigger, the boot 0.7%
 * slower. The call was not most of String.get's cost: its check is. *)
let cost (e : Tree.expr) : int =
  match e with
  | Tree.If (_, a, b) when raises a -> nodes b
  | Tree.If (_, a, b) when raises b -> nodes a
  | _ -> nodes e
(*e: functions [[Compile]] cost of a body *)

(*s: functions [[Compile]] defining a name *)
let defined (st : Emit.state) (x : string) : bool =
  Hashtbl.mem st.values (st.modname ^ "." ^ x)

(* [define st x v]: the module's x is v. A name defined again: a body
 * inlined from then on would call the new one where its function calls
 * the old, so none is inlined any more (the toplevel's phrases; the
 * system's modules define each name once). *)
let define (st : Emit.state) (x : string) (v : Emit.value) : unit =
  if defined st x then st.inlines <- Hashtbl.create 16;
  (match v with
   | Emit.Gslot (l, Some (code, _)) -> st.exports <- l :: code :: st.exports
   | Emit.Gslot (l, None) -> st.exports <- l :: st.exports
   | Emit.Gprim _ -> ());
  Hashtbl.replace st.values (st.modname ^ "." ^ x) v
(*e: functions [[Compile]] defining a name *)

(*s: function [[Compile.item]] *)
let item (st : Emit.state) (it : Tree.item) : unit =
  match it with
  | Tree.Itype ds -> List.iter (Emit.register_type st) ds
  | Tree.Iexn (c, args) -> Emit.register_exn st c args
  | Tree.Iext (x, t, p) -> define st x (Emit.Gprim (p, Prims.arity t))
  (*s: [[Compile.item()]] cases, functions *)
  | Tree.Ilet (r, bs, _) when List.for_all (fun (_, e) -> is_fun e) bs ->
      let fresh = List.for_all (fun (x, _) -> not (defined st x)) bs in
      let slots =
        List.map
          (fun (x, f) ->
            let k = (Emit.new_label st, List.length (fst (Expr.params f))) in
            (x, f, Emit.new_label st, k))
          bs
      in
      (* without rec, a body sees the name as defined before, if it was
       * (let h x = h x * 2); a new name is defined first, for the
       * calls the compiler makes (Stdlib.match_failure_ in Stdlib) *)
      let early (x, _, _, _) = r || not (defined st x) in
      let late = List.filter (fun s -> not (early s)) slots in
      let def (x, _, l, k) = define st x (Emit.Gslot (l, Some k)) in
      List.iter def (List.filter early slots);
      List.iter (fun (x, f, l, k) -> static_fun st x f l k) slots;
      List.iter def late;
      List.iter
        (fun (x, f) ->
          let xs, body = Expr.params f in
          if fresh && not r && cost body <= 8 && not (raises body) then
            Hashtbl.replace st.inlines (st.modname ^ "." ^ x) (xs, body))
        bs
  (*e: [[Compile.item()]] cases, functions *)
  (*s: [[Compile.item()]] cases, values *)
  | Tree.Ilet (_, bs, _) ->
      List.iter
        (fun (x, e) ->
          st.current <- st.modname ^ "." ^ x;
          Expr.expr st (Emit.nowhere ()) e false;
          if x = "_" then Emit.emit st Opcode.Pop 1
          else
            let l = Emit.new_label st in
            st.globals <-
              Emit.Word (Emit.Num Emit.unit_word) :: Emit.Label l :: st.globals;
            Emit.emit_lab st Opcode.Setglobal l;
            define st x (Emit.Gslot (l, None)))
        bs
  (*e: [[Compile.item()]] cases, values *)
(*e: function [[Compile.item]] *)

(*s: function [[Compile.without]] *)
(* A state apart from st, which stays as it is, without the module m, to
 * load it again. No function is inlined any more: another module's body
 * would call the new m where its function calls the old. *)
let without (st : Emit.state) (m : string) : Emit.state =
  { st with values = Types.drop m st.values;
    constrs = Types.drop m st.constrs; fields = Types.drop m st.fields;
    inlines = Hashtbl.create 256 }
(*e: function [[Compile.without]] *)

(*s: function [[Compile.compile_module]] *)
let compile_module (st : Emit.state) (file : string) (modname : string)
    (items : Tree.item list) : unit =
  st.file <- file;
  st.modname <- modname;
  List.iter (item st) items
(*e: function [[Compile.compile_module]] *)

(*s: function [[Compile.finish]] *)
(* The whole program's items: its code (main first), then its data,
 * then its globals' slots, between the labels globals and globals_end:
 * the collector's roots. It runs under a handler of last resort: an
 * exception no handler of the program catches is said by
 * Stdlib.uncaught_, which exits. Its fp is the handler's own sp, so
 * that the program's local 0 is right above it. *)
let finish (st : Emit.state) : Emit.item list =
  let uncaught = Emit.new_label st in
  Emit.emits st (Emit.exit_code 0);
  Emit.label st uncaught;
  Emit.emit st Opcode.Global Emit.exn_word;
  Expr.call_global st "Stdlib.uncaught_";
  Emit.emits st (Emit.exit_code 2);
  Prims.allocate st;
  let code = List.rev st.code in
  st.code <- [ Emit.Label "main" ];
  (* hl is the machine's limit, and the collector, until the kernel's,
   * says the memory is out *)
  List.iter (fun x -> Emit.emit st Opcode.Const x) [ 1; 2; 0; 0 ];
  Emit.emits st Emit.device;
  Emit.emit st Opcode.Setglobal Prims.hl_word;
  (match Emit.global_value st "Stdlib.out_of_memory_" with
   | Emit.Gslot (l, _) -> Emit.emit_lab st Opcode.Global l
   | Emit.Gprim _ -> ());
  Emit.emit st Opcode.Setglobal Prims.collector_word;
  Emit.push_trap st uncaught;
  Emit.emits st [ (Opcode.Sp, 0); (Opcode.Setfp, 0) ];
  List.rev st.code @ code @ List.rev st.funs @ List.rev st.data
  @ (Emit.Label "globals" :: List.rev st.globals) @ [ Emit.Label "globals_end" ]
(*e: function [[Compile.finish]] *)

(*s: function [[Compile.link]] *)
(* Separate loading, for the loader (Load). [link st]: the items
 * compiled since the last link, as a module to load: its code, its
 * initialization a function of unit whose closure is at the first
 * label returned, then its globals' slots, between the two others. *)
let link (st : Emit.state) : Emit.item list * string * string * string =
  let init = Emit.new_label st and gl = Emit.new_label st in
  let gl_end = Emit.new_label st in
  Emit.emit_int st Opcode.Const 0;
  Emit.return st 2;
  let clo = Emit.block st 247 [ Emit.Lab init ] in
  (*s: [[Compile.link()]] name the initialization *)
  st.names <- (init, st.modname ^ ".(init)") :: st.names;
  (*e: [[Compile.link()]] name the initialization *)
  let items =
    (Emit.Label init :: Emit.Ins (Opcode.Enter, Emit.Num 0) :: List.rev st.code)
    @ List.rev st.funs @ List.rev st.data
    @ (Emit.Label gl :: List.rev st.globals) @ [ Emit.Label gl_end ]
  in
  st.code <- [];
  st.funs <- [];
  st.data <- [];
  st.globals <- [];
  (items, clo, gl, gl_end)
(*e: function [[Compile.link]] *)

(*****************************************************************************)
(* The image *)
(*****************************************************************************)

(*s: functions [[Compile]] size of an item *)
(* An instruction is a word: its opcode in the low 8 bits, its operand
 * in the 23 above, signed. An operand that does not fit, and a label's
 * (an address of the code area, high in memory), comes in an EXT's
 * word first, its top 8 bits, the instruction's then its low 23
 * (machine.md); but a jump's label is its distance, one word
 * (Opcode.relative), 16 MB away at most. Int n is the word 2n+1. *)
let fits (o : Emit.operand) : bool =
  match o with
  | Emit.Num n -> n >= -0x400000 && n < 0x400000
  | Emit.Int n -> n >= -0x200000 && n < 0x200000
  | _ -> false

let size_of (i : Emit.item) : int =
  match i with
  | Emit.Label _ -> 0
  | Emit.Ins (op, o) -> if fits o || Opcode.relative op then 4 else 8
  | Emit.Word _ -> 4
(*e: functions [[Compile]] size of an item *)

(*s: functions [[Compile]] bytes and words *)
let add_byte (b : Buffer.t) (n : int) : unit =
  Buffer.add_char b (Char.chr (n land 0xff))

(* A word w, its low byte first; w a 30-bit int sign-extended on
 * micro-machine, so asr, not lsr, gives its top byte. *)
let add_word (b : Buffer.t) (w : int) : unit =
  for k = 0 to 3 do add_byte b (w asr (8 * k)) done
(*e: functions [[Compile]] bytes and words *)

(*s: function [[Compile.place_labels]] *)
(* The labels of items placed from the address at, in addrs; the
 * address after them. *)
let place_labels (addrs : (string, int) Hashtbl.t) (at : int)
    (items : Emit.item list) : int =
  List.fold_left
    (fun at i ->
      (match i with Emit.Label l -> Hashtbl.replace addrs l at | _ -> ());
      at + size_of i)
    at items
(*e: function [[Compile.place_labels]] *)

(*s: function [[Compile.add_operand]] *)
(* The operand o as a word of data, its labels' addresses in addrs. *)
let add_operand (addrs : (string, int) Hashtbl.t) (b : Buffer.t)
    (o : Emit.operand) : unit =
  match o with
  | Emit.Num n -> add_word b n
  | Emit.Lab l -> add_word b (Hashtbl.find addrs l)
  | Emit.Int n ->
      add_byte b ((n * 2) + 1);
      for k = 1 to 3 do add_byte b (n asr ((8 * k) - 1)) done
  | Emit.Chars s ->
      for k = 0 to 3 do
        add_byte b (if k < String.length s then Char.code s.[k] else 0)
      done
(*e: function [[Compile.add_operand]] *)

(*s: function [[Compile.add_ins]] *)
(* The word of an opcode and 23 bits. *)
let add_ins (b : Buffer.t) (op : Opcode.t) (x : int) : unit =
  add_byte b (Opcode.code op);
  for k = 0 to 2 do add_byte b (x asr (8 * k)) done
(*e: function [[Compile.add_ins]] *)

(*s: function [[Compile.write]] *)
(* The items' bytes, to be written at the address at, their labels'
 * addresses in addrs. *)
let write (addrs : (string, int) Hashtbl.t) (at : int) (b : Buffer.t)
    (items : Emit.item list) : unit =
  items |> List.iter (fun i ->
      match i with
      | Emit.Label _ -> ()
      | Emit.Ins (op, Emit.Lab l) when Opcode.relative op ->
          let x = (Hashtbl.find addrs l - (at + Buffer.length b)) asr 2 in
          if not (fits (Emit.Num x)) then failwith "a jump too far";
          add_ins b op x
      | Emit.Ins (op, o) ->
          (* the operand's top bits, and the word; an Int's 2n+1 has
           * 31 bits, more than micro-machine's ints *)
          let hi, n =
            match o with
            | Emit.Num n -> (n asr 23, n)
            | Emit.Lab l -> (Hashtbl.find addrs l asr 23, Hashtbl.find addrs l)
            | Emit.Int n -> (n asr 22, (n * 2) + 1)
            | Emit.Chars _ -> failwith "Compile.write"
          in
          if fits o then add_ins b op n
          else (add_ins b Opcode.Ext hi; add_ins b op (n land 0x7fffff))
      | Emit.Word o -> add_operand addrs b o)
(*e: function [[Compile.write]] *)

(*s: function [[Compile.at]] *)
(* The address of the label l, 0 if it is not placed. *)
let at (addrs : (string, int) Hashtbl.t) (l : string) : int =
  try Hashtbl.find addrs l with Not_found -> 0
(*e: function [[Compile.at]] *)

(*s: function [[Compile.assemble]] *)
(* The image's bytes: its header (micro/docs/machine.md: its size,
 * where it starts, collector_word, where its globals start and end,
 * trap_word, exn_word, hp_word, the image's end, hl_word, set by
 * finish's code, and allocate_word), then its items, their labels
 * replaced by their addresses. *)
let assemble (items : Emit.item list) : string =
  let addrs = Hashtbl.create 1024 in
  let size = place_labels addrs 40 items in
  let b = Buffer.create size in
  List.iter (add_word b)
    [ size; at addrs "main"; 0; at addrs "globals"; at addrs "globals_end";
      0; 0; size; 0; at addrs "allocate" ];
  write addrs 0 b items;
  Buffer.contents b
(*e: function [[Compile.assemble]] *)

(*s: functions [[Compile]] size and address *)
(* The items' size in bytes. *)
let size (items : Emit.item list) : int =
  List.fold_left (fun n i -> n + size_of i) 0 items

(* A label's address, once placed. *)
let address (st : Emit.state) (l : string) : int = Hashtbl.find st.addrs l
(*e: functions [[Compile]] size and address *)

(*s: function [[Compile.place]] *)
(* [place st at items]: their bytes, to be written at the address at,
 * the labels of the modules placed before resolved. *)
let place (st : Emit.state) (at : int) (items : Emit.item list) : string =
  ignore (place_labels st.addrs at items);
  let b = Buffer.create 4096 in
  write st.addrs at b items;
  Buffer.contents b
(*e: function [[Compile.place]] *)

(*s: function [[Compile.forget]] *)
(* [forget st items]: once the module of items is placed and its labels
 * read, those of its own code and data (a jump's, a string's) forgotten:
 * a module loaded later names only its exports.
 *
 * opti: kept, they were half of the blocks alive in a session, 24,000
 * of 46,600, which each collection copied. *)
let forget (st : Emit.state) (items : Emit.item list) : unit =
  let exports = List.filter (Hashtbl.mem st.addrs) st.exports in
  let kept = List.map (fun l -> (l, address st l)) exports in
  items |> List.iter (fun i ->
      match i with
      | Emit.Label l -> Hashtbl.remove st.addrs l
      | _ -> ());
  List.iter (fun (l, a) -> Hashtbl.replace st.addrs l a) kept;
  st.exports <- []
(*e: function [[Compile.forget]] *)

(*s: function [[Compile.placed_names]] *)
(* The functions placed since the last call, each with its code's
 * address, for a profile (the loader's; micro-ml -map has an image's).
 * A label not placed, of a module whose compilation failed, is left
 * out. *)
let placed_names (st : Emit.state) : (int * string) list =
  let placed =
    List.filter (fun (lab, _) -> Hashtbl.mem st.addrs lab) st.names in
  st.names <- [];
  List.map (fun (lab, n) -> (Hashtbl.find st.addrs lab, n)) placed
(*e: function [[Compile.placed_names]] *)

(*s: function [[Compile.global]] *)
(* [global st name]: the address of the slot of the toplevel name
 * (qualified, "M.x"), once placed. *)
let global (st : Emit.state) (name : string) : int =
  match Hashtbl.find st.values name with
  | Emit.Gslot (l, _) -> address st l
  | Emit.Gprim _ -> raise Not_found
(*e: function [[Compile.global]] *)
(*e: micro/compiler/Compile.ml *)
