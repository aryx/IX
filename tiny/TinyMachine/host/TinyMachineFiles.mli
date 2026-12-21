(* The peer's documents and kept files, from a directory of the host's
 * (tiny-machine -net dir): what TinyMachinePeer's [document] and
 * [store] are given by a front end whose host has files, Unix's
 * (TinyMachineMain) and m-IX's (TinyMachineMix). The web page's host
 * has none: its documents come from the page's own (TinyMachineWeb).
 *
 * A name the machine gives (get's, put's) has no / and no . first, so
 * the machine reaches nothing outside the directory.
 *)

(* [document caps dir helper out line messages] answers [line]:
 * - "GET address HTTP/1.0": the page, fetched by [helper] when [out]
 *   (-net-out), else, or when the fetch fails, a kept copy in dir
 *   (TinyMachinePeer.www_kept);
 * - "img w h address": the picture, decoded by [helper] (the address's
 *   with [out], or a kept copy's); with no helper, as on m-IX, the
 *   empty picture;
 * - the empty line: Gopher's menu, dir's files, a name a line;
 * - a name: the file's text, or "get: no name".
 * [helper] is tiny-machine-fetch, its arguments given (TinyMachineMain's
 * fetch): Error with the line saying why it could not. *)
val document :
  < Cap.open_in; Cap.readdir; .. > -> Fpath.t ->
  (string list -> (string, string) result) option -> bool ->
  string -> (string list -> unit) -> unit

(* [store caps dir name bytes]: put's file kept in dir, so that it
 * outlives the machine; "" when it was, else why not *)
val store : < Cap.open_out; .. > -> Fpath.t -> string -> string -> string
