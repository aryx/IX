(*s: micro/kernel/devices/Clock.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The date and the time, by the machine's device 6: the host's clock,
 * in UTC. The device gives it as two numbers, the days since
 * 2000-01-01 and the seconds into the day, since u-ML's ints (30 bits)
 * cannot hold the seconds since 1970, nor those since 2000 after 2017.
 * Operation 0 reads the clock and gives the days; operation 1 gives
 * the seconds of that same read, so that a read at midnight cannot take
 * the day before and the seconds after.
 *
 * Operation 2 gives the milliseconds of another clock of the host's,
 * for what must come at a regular pace (millis(), Desktop's tick).
 *
 * Thread.now() is a third clock: the time u-IX spent waiting, which
 * runs only while it waits. All are read with Cap.clock.
 *
 * dropped:
 * Against t-IX's TinyLibSystem.time, a number of seconds: a date apart
 * from its fields; time zones; setting the clock.
 *)

(*****************************************************************************)
(* The date *)
(*****************************************************************************)

(*s: type [[Clock.date]] *)
type date = {
  year : int;
  month : int;  (* 1 to 12 *)
  day : int;  (* 1 to 31 *)
  hour : int;
  minute : int;
  second : int;
}
(*e: type [[Clock.date]] *)

(*s: function [[Clock.now]] *)
(* The date now. The days become a year, a month and a day by Howard
 * Hinnant's civil_from_days: its years start on March 1st, so that the
 * 29th of February, when there is one, is a year's last day, and the
 * months' lengths, from March, follow (153 * m + 2) / 5. *)
let now (_ : Cap.clock) : date =
  let days = io_ 6 0 0 0 in
  let secs = io_ 6 1 0 0 in
  (* the days since 0000-03-01, and the 400 years' era *)
  let z = days + 730425 in
  let era = z / 146097 in
  let doe = z - (era * 146097) in
  let yoe = (doe - (doe / 1460) + (doe / 36524) - (doe / 146096)) / 365 in
  let doy = doe - ((365 * yoe) + (yoe / 4) - (yoe / 100)) in
  let mp = ((5 * doy) + 2) / 153 in
  let month = if mp < 10 then mp + 3 else mp - 9 in
  { year = yoe + (era * 400) + (if month <= 2 then 1 else 0);
    month = month;
    day = doy - (((153 * mp) + 2) / 5) + 1;
    hour = secs / 3600;
    minute = (secs / 60) mod 60;
    second = secs mod 60 }
(*e: function [[Clock.now]] *)

(*s: function [[Clock.millis]] *)
(* [millis c]: a number of milliseconds that goes up with the time. Only
 * the difference of two reads means something: the clock starts where
 * the host wants, and goes back to 0 every six days. *)
let millis (_ : Cap.clock) : int = io_ 6 2 0 0
(*e: function [[Clock.millis]] *)

(*****************************************************************************)
(* Shown *)
(*****************************************************************************)

(*s: function [[Clock.show]] *)
(* The date as 2026-12-19 14:03:07 (UTC). *)
let show (d : date) : string =
  let two (n : int) : string =
    if n < 10 then "0" ^ string_of_int n else string_of_int n
  in
  string_of_int d.year ^ "-" ^ two d.month ^ "-" ^ two d.day ^ " "
  ^ two d.hour ^ ":" ^ two d.minute ^ ":" ^ two d.second
(*e: function [[Clock.show]] *)
(*e: micro/kernel/devices/Clock.ml *)
