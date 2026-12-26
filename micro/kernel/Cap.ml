(*s: micro/kernel/Cap.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The capabilities: one type per device. A module reaches a device only
 * if it was handed a value of the device's type, and it cannot make one:
 * a name that ends in _, as Disk_, is its module's own, which
 * micro-ml checks (language.md). The types are the only protection in
 * u-IX's one address space. They cost nothing at run time: a capability
 * is the int 0.
 *
 * Only the boot calls boot() and hands the capabilities to who needs
 * them (Desktop and Console, as env). Mem gets around all of this, and
 * so would an external of one's own or Stdlib's io_:
 * micro/kernel/analyze.dl's rules, checked by mini-analyze
 * (micro/tests/analyze.sh), keep each to the kernel.
 *
 * A capability can also be a part of a device: read is the disk's
 * reading only, so a function that takes it, like cat or ls, cannot
 * change a file, and its type says so. Who holds the disk makes one
 * with read(), as Plan 9 opens a file OREAD. That is all the combining
 * u-IX needs: a function that reaches two devices takes two
 * capabilities, where t-IX gives one object with the methods of both.
 * t, all of them, is for who hands them on (Desktop, Console, the
 * shell).
 *)

(*****************************************************************************)
(* The devices' types *)
(*****************************************************************************)

(*s: types [[Cap]] of the devices *)
type disk = Disk_
type read = Read_
type screen = Screen_
type input = Input_  (* the keys and the mouse *)
type net = Net_
type clock = Clock_
type audio = Audio_  (* the speaker *)
(*e: types [[Cap]] of the devices *)

(*s: type [[Cap.t]] *)
type t = {
  disk : disk; read : read; screen : screen; input : input; net : net;
  clock : clock; audio : audio }
(*e: type [[Cap.t]] *)

(*****************************************************************************)
(* Made *)
(*****************************************************************************)

(*s: function [[Cap.read]] *)
(* The disk's reading, from the disk. *)
let read (_ : disk) : read = Read_
(*e: function [[Cap.read]] *)

(*s: constant [[Cap.booted_]] *)
(* Whether boot() was called. The image and the system it loads each
 * have a Cap of their own (Load), so each may call boot() once: Boot
 * the image's, then Desktop or Console the system's. Any call after
 * that fails, a phrase's (which kernel/analyze.dl's rule 4 cannot see,
 * running on the host) or a module's loaded later; and since the name
 * ends in _, no other module can set it back. *)
let booted_ : bool ref = ref false
(*e: constant [[Cap.booted_]] *)

(*s: function [[Cap.boot]] *)
let boot () : t =
  if !booted_ then failwith "Cap.boot: the capabilities are given already";
  booted_ := true;
  { disk = Disk_; read = Read_; screen = Screen_; input = Input_;
    net = Net_; clock = Clock_; audio = Audio_ }
(*e: function [[Cap.boot]] *)
(*e: micro/kernel/Cap.ml *)
