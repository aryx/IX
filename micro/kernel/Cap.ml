(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The capabilities: one type per device. A module reaches a device only
 * if it was handed a value of the device's type, and it cannot make one:
 * a constructor whose name ends in _ is its module's own, which
 * micro-ml checks (language.md). The types are the only protection in
 * u-IX's one address space. They cost nothing at run time: a capability
 * is the int 0.
 *
 * Only the boot calls boot() and hands the capabilities to who needs
 * them (System and Console, as env). Mem gets around all of this, and
 * so would an external of one's own or Stdlib's io_:
 * micro/kernel/analyze.dl's rules, checked by mini-analyze
 * (micro/tests/analyze.sh), keep each to the kernel.
 *)

type disk = Disk_
type screen = Screen_
type input = Input_  (* the keys and the mouse *)

type t = { disk : disk; screen : screen; input : input }

let boot () : t = { disk = Disk_; screen = Screen_; input = Input_ }
