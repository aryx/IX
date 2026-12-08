(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See TinyC.mli
 *)
open Common
module M = TinyLibMachine
module E = TinyLibExecutable
module TSys = TinyLibSystem

let usage = "usage: tiny-cc [-S | -ir] [-O3] [-I dir]... [-o out.o] file.c"

(* -h: how, by examples, each one as it runs *)
let help = usage ^ {|

A tiny C compiler: a C file to an object of TinyCPU's code, for tiny-lk
and tiny-cpu, with its own libc; -S its assembly instead, -ir its stack
machine's code, on stdout without -o. A fact.c that includes
tiny/runtime/c/libc.h and prints fact(10):
  L=tiny/runtime
  tiny-cc $L/libc.c; tiny-cc fact.c         libc.o, fact.o
  for f in $L/start $L/udivmod; do tiny-as $f.s; done
  tiny-lk -o fact start.o udivmod.o libc.o fact.o
  tiny-cpu fact                            fact 10 = 3628800
  tiny-cc -S fact.c                        fact: addi sp, sp, -8 ...
  tiny-cc -ir fact.c                       fact: param 0, load 4, imm 0, ...
-O3: the optimizations (TinyC/Opti.mli; tiny/'s Buildfiles' CCOPT): unused,
regs, alias, imm, udiv, fuse, each one alone by -O<name> (-Oregs); -O0, the
default: none, the simple compiler (the -S above).
An error names the file and the line: fact.c: line 3: expected ;
|}

(*****************************************************************************)
(* The compiler: its passes *)
(*****************************************************************************)

(* The compiler's passes, a declaration at a time (so that an error in
 * a function's lowering is said at its line):
 *
 *     the file's text      Lexer.tokens (#includes, #defines)
 *        | tokens
 *     Parser.declaration    typed as it is read (Tree)
 *        | defs: a function's tree, a global's data
 *     Lower.lower_function  the tree to the stack machine
 *        | ir list
 *     Opti.unused           (-O3, as the others of Opti.mli, in Machine)
 *        | ir list
 *     Machine.machine       TinyCPU's assembly (Machine.global: data)
 *)

(* a function's stack machine's code (Opti's unused on it), and its
 * variables that registers may keep *)
let lowered body =
  let code, vars = Lower.lower_function body in
  Opti.unused code, vars

(* [compile d]: d's assembly, the code of a function or the data of a
 * global *)
let compile (d : Tree.def) : M.line list * M.line list =
  match d with
  | Tree.Function (f, locals, body) ->
      Machine.machine f locals (lowered body), []
  | Tree.Data (g, n, ds) -> [], Machine.global g n ds

(* -ir: a function's stack machine's code, as text; a global's nothing *)
let show_ir (d : Tree.def) : string =
  match d with
  | Tree.Function (f, _, body) ->
      String.concat ""
        ((f ^ ":\n")
         :: List.map (fun i -> "\t" ^ Lower.show i ^ "\n")
              (fst (lowered body)))
  | Tree.Data _ -> ""

(*****************************************************************************)
(* main *)
(*****************************************************************************)

(* a file that cannot be read or made, said apart from an error in one *)
exception File_error of string

let main (caps : < Cap.open_in; Cap.open_out; Cap.stdout; Cap.stderr; .. >)
    (argv : string array) : Exit.t =
  let output = ref None and file = ref None and ir_only = ref false
  and text = ref false and incl = ref [] and unknown = ref None in
  let rec args l = match l with
    | o :: r when String.length o > 2 && String.sub o 0 2 = "-O" ->
        if not (Opti.select (String.sub o 2 (String.length o - 2))) then
          unknown := Some o;
        args r
    | "-ir" :: r -> ir_only := true; args r
    | "-S" :: r -> text := true; args r
    | "-o" :: o :: r -> output := Some (Fpath.v o); args r
    | "-I" :: d :: r -> incl := !incl @ [ Fpath.v d ]; args r
    | f :: r -> file := Some (Fpath.v f); args r
    | [] -> ()
  in
  let argl = List.tl (Array.to_list argv) in
  if List.mem "-h" argl || List.mem "--help" argl then
    (TSys.print caps help; Exit.OK)
  else begin
    args argl;
    match !file with
    | _ when !unknown <> None ->
        TSys.eprint caps
          ("tiny-cc: no optimization " ^ Option.get !unknown ^ " (-h)\n");
        Exit.Code 2
    | None ->
        TSys.eprint caps (usage ^ "   (-h: how)\n"); Exit.Code 2
    | Some file ->
      Types.unit_name := Fpath.to_string (Fpath.rem_ext (Fpath.base file));
      (* intptr, Plan 9's uintptr's signed twin: an integer as wide as a
       * pointer (runtime/'s values, a word each) *)
      Hashtbl.replace Parser.typedefs "intptr" Types.int_t;
      (* (a file that cannot be opened apart from a Failure of g's, a
       * bug) *)
      let with_file g f =
        let opened = ref false in
        try TSys.with_open_in caps (fun ch -> opened := true; g ch) f
        with Failure m when not !opened -> raise (File_error m) in
      (* an #include's file: the first of its places that is there (beside
       * the file, then -I's), or the first, its error then said by
       * with_file *)
      let find here others =
        match List.find_opt (TSys.exists caps) (here :: others) with
        | Some f -> f
        | None -> here in
      try
        Parser.start
          (with_file
             (Lexer.tokens
                { lx_macros = Hashtbl.create 16; lx_incl = !incl;
                  lx_find = find; lx_open = with_file })
             file);
        (* the functions' lines and the globals', the last first; or
         * the stack machine's code, -ir's *)
        let code = ref [] and data = ref [] and ir = Buffer.create 4096 in
        while not (Parser.at_end ()) do
          List.iter (fun d ->
            if !ir_only then Buffer.add_string ir (show_ir d)
            else begin
              let c, dt = compile d in
              code := List.rev_append c !code;
              data := List.rev_append dt !data
            end)
            (Parser.declaration ())
        done;
        let lines =
          List.rev_append !code (M.Layout M.SectionData :: List.rev !data) in
        (* an object (TinyLibExecutable.assemble()), or a text: -S's lines,
         * -ir's code *)
        let made =
          if !ir_only then Buffer.contents ir
          else if !text then String.concat "" (List.map M.print_line lines)
          else
            (* (its -I's in the object, what reading its source needs) *)
            E.Object.encode
              (List.map (fun d -> "-I" ^ Fpath.to_string d) !incl)
              (E.assemble lines) in
        (match !output with
         | None when !text || !ir_only -> TSys.print caps made
         | o ->
             let o =
               match o with
               | Some o -> o
               | None -> Fpath.set_ext ".o" (Fpath.base file) in
             (try
                TSys.with_open_out caps
                  (fun (ch : Chan.o) -> Out_channel.output_string ch.oc made) o
              with Failure m -> raise (File_error m)));
        Exit.OK
      with
      (* (a Failure is a bug, left uncaught) *)
      | Error m ->
          (* where: the last token read, in its file (an #include's); the
           * lexer's errors have none, their line in their message *)
          (match Parser.last_loc () with
           | None -> TSys.eprint caps (Fpath.to_string file ^ ": " ^ m ^ "\n")
           | Some (f, l) ->
               TSys.eprint caps
                 (f ^ ": line " ^ string_of_int l ^ ": " ^ m ^ "\n"));
          (* (said here, after the file, not the program's name) *)
          Exit.Code 1
      (* a line the compiler made that cannot be encoded (a number too
       * big for its field): the compiler's error, said with the file *)
      | M.Error e ->
          TSys.eprint caps (Fpath.to_string file ^ ": " ^ e ^ "\n"); Exit.Code 1
      | File_error m -> Exit.Err m
  end

let () = TSys.main "tiny-cc" main
