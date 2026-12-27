(*s: tiny/TinyLibSystem.mli *)
(* The system interface for the programs that run on two systems, the
 * host (Linux, macOS) and tiny-machine. The tools use it: the shell,
 * the utilities, the compilers, the assembler and the linker, the build system,
 * the version control, the database, the line editor and the profiler.
 * The window's programs use it too, through TinyLibGUI: the editor, the
 * office, the browser, the games. Such a program's files use only this
 * module and the pure functions of the standard library.
 *
 * The interface has four implementations, one per directory under TinyLibSystem/
 * (its README.md says more):
 *
 *        TinyShell.ml, ...                 user/office.ml, ...
 *               |                          on TinyLibGUI
 *               `------ TinyLibSystem.mli -------'
 *                 /          |          \          \
 *             unix/     tinykernel/     sdl/      teststub/
 *
 * - unix/ is over OCaml's Unix and lib_core (Cap, FS, Procs), on Linux
 *   and macOS, built by dune or mini-mk;
 * - tinykernel/ is over tiny-kernel's calls, built by tiny-ml on
 *   TinyLibCore/;
 * - sdl/ is unix/ plus a window on the host, for the window's programs;
 * - teststub/ gives nothing (no key, a still clock, no file), for the
 *   tests of the window's programs.
 *
 * So the interface is what both systems can give, which means what the
 * smaller one, tiny-kernel, gives:
 * - a descriptor is a number;
 * - a call that fails raises Failure with the reason (on the host,
 *   the system's message; tiny-kernel has no reason to give);
 * - a child's status is already a string, as rc shows it.
 * What tiny-kernel lacks is simply not offered: there is no
 * environment except a PATH and a HOME, no signal, and no terminal to
 * query.
 *
 * m-ix has the same seam one level lower. Its tools (mini-rc,
 * mini-cat...) stand on lib_core (Cap, FS, Procs) over OCaml's Unix,
 * and lib_core/system/ implements that Unix twice, with Linux's system
 * calls and with Plan 9's (lib_core/system/plan9/), so one tool runs on
 * Linux and on mini-9pi. Here the seam is the tools' own interface, cut
 * down to what tiny-kernel gives, so that a tool cannot ask the host
 * for something the other system lacks.
 *
 * The capabilities matter on the host: there, a function that reaches
 * the system takes the object that allows it, and OCaml checks it.
 * tiny-ml reads the capability types and ignores them.
 *
 * A file's name is an Fpath.t, not a string. A tool decides once where
 * a word becomes a path, and the empty word is refused at that point
 * (Fpath.v "" raises) instead of being given to the system as a name.
 * The names in a directory (readdir) are segments, plain strings.
 *
 * design:
 * Why a module of its own, and not Sys.ml and Unix.ml in TinyLibCore/
 * next to List.ml and Hashtbl.ml? TinyLibCore is a subset of OCaml's
 * own modules, with the same names, types and results, so that a file
 * using List compiles unchanged by OCaml on the host and by tiny-ml on
 * TinyLibCore. That works because those modules are pure: one file
 * serves tiny-kernel, and OCaml's own serves the host. The system
 * cannot be split that way. On the host it is Unix, Cap, FS and Procs;
 * on tiny-kernel it is the kernel's calls. A TinyLibCore Unix.ml would
 * have to be a subset of OCaml's Unix, an interface far larger than
 * what tiny-kernel gives, built on strings and Unix_error, without
 * capabilities or Fpath.t. So this is a new interface, cut to the
 * smaller system, with one .mli and one implementation per system (a
 * virtual library in dune: TinyLibSystem/).
 * The other road, subsets of Sys and Unix, would let the tools use the
 * names OCaml programmers know, and a tool asking for a name that
 * tiny-kernel lacks would fail to compile there. But a tool relying on
 * what tiny-kernel can only fake would still compile: a stat's 12
 * fields of which it has 4, Unix_error's codes where it gives no
 * reason, an emulated dup2 or wait for one child. Here a type promises
 * only what both systems give. And a clean slate lets the interface be
 * the tools' own: a path is an Fpath.t, not a string; a function that
 * reaches the system takes the capability that allows it; and the
 * system is one module, not split between Sys and Unix as in OCaml.
 *)

(*****************************************************************************)
(* System types *)
(*****************************************************************************)

(*s: types [[TinyLibSystem]] of the interface *)
type pid = int

(* A file descriptor is a number. OCaml hides it (Unix.file_descr is
 * abstract: on Windows it is a handle), and most programs use channels.
 * Here tiny-kernel's calls take the number, and on the host it is
 * Unix's own number (unix/'s fd, through Obj.magic). Tools need the
 * number for two things: the shell's plumbing (dup2, pipe), where 2>
 * names fd 2 and a child finds its input at 0, and reading a
 * file at offsets (as tiny-db does). A file read whole or piece by
 * piece uses a channel (with_open_in), as in OCaml. The cost is that
 * the type checker does not catch an fd passed where a count was
 * meant. *)
type fd = int

(* A status is shown as rc shows it: "" for success, otherwise the exit
 * code, or "signal: " followed by the signal's name. *)
type status = string

(* The st_ prefix comes from Unix; it is needed because tiny-ml's labels
 * share one name space. *)
type stat = { st_dir : bool; st_size : int }

(* A date is in seconds since 2000-01-01 UTC. *)
type seconds = int
type milliseconds = int
(*e: types [[TinyLibSystem]] of the interface *)

(*****************************************************************************)
(* main() and other initialization helpers *)
(*****************************************************************************)

(*s: signature [[TinyLibSystem.main]] *)
(* [main name f] calls f with every capability and the arguments (name
 * first). For Err msg, or a Failure that escapes f, msg is printed after
 * name and the status is 1; for Code n, or ExitCode n raised, it is n.
 * name also prefixes the host's logs. Host-only programs (tiny-cpu,
 * tiny-machine, tiny-mkfat, Mkfont) use it too, so that they print
 * errors the same way. *)
val main : string -> (Cap.all_caps -> string array -> Exit.t) -> unit
(*e: signature [[TinyLibSystem.main]] *)

(* [logging args] removes -v, -debug and -quiet from args and sets Logs'
 * level from them (info, debug, none; warnings by default), as m-ix's
 * Logging.flags does. It is not done for every program, since grep has
 * its own -v. Messages go to stderr after the name given to [main]. *)
val logging : string list -> string list

(* The environment's variables, as names and values. On tiny-kernel
 * there are only PATH and HOME. *)
val environment : < Cap.env; .. > -> (string * string) list

(* The process's own pid. It takes Cap.env, as lib_core's
 * CapUnix.getpid() does: the pid is part of what a process knows about
 * where it runs. *)
val getpid : < Cap.env; .. > -> pid

(* [seed] is the machine's seed, or the clock when there is none. *)
val seed : < Cap.random; .. > -> int

(*****************************************************************************)
(* The terminal *)
(*****************************************************************************)

(* [print] is buffered until [flush]; [eprint] writes at once. *)
val print : < Cap.stdout; .. > -> string -> unit
val eprint : < Cap.stderr; .. > -> string -> unit
val flush : < Cap.stdout; Cap.stderr; .. > -> unit

(* A line without its newline; None at the end of the input. *)
val read_line : < Cap.stdin; .. > -> string option

(* stdin as a channel. Do not mix it with read_line(), which keeps what
 * it read past a line. *)
val stdin : < Cap.stdin; .. > -> Chan.i

(* Whether stdin is a terminal: a person typing, to prompt (tiny-db,
 * the shell), not a file or a pipe. Always on tiny-kernel, whose
 * console is its one terminal. *)
val isatty : < Cap.stdin; .. > -> bool

(* From now on, a typed interrupt ends the program being run, not this
 * one, which is only told (a shell at its prompt, which stops its
 * loop): interrupted() says whether one came since its last call. On
 * tiny-kernel, its call interrupted. *)
val catch_interrupt : < Cap.signal; .. > -> unit
val interrupted : < Cap.signal; .. > -> bool

(* In raw mode each key comes as it is typed, and ^C is a key, not an
 * interrupt, which is what an editor or a game wants. *)
val raw_console : < Cap.keyboard; .. > -> bool -> unit

(*****************************************************************************)
(* Files *)
(*****************************************************************************)

(* The functions on files raise Failure with the reason, unless said
 * otherwise. open_out creates or empties the file. *)
val open_in : < Cap.open_in; .. > -> Fpath.t -> fd
val open_out : < Cap.open_out; .. > -> Fpath.t -> fd
val open_append : < Cap.open_out; .. > -> Fpath.t -> fd
val close : fd -> unit

(* [open_rw] opens a file to read and write anywhere in it (a database's
 * file), and creates it if needed. *)
val open_rw : < Cap.open_in; Cap.open_out; .. > -> Fpath.t -> fd

(* [seek fd off] moves to the offset off from the file's start.
 * [seek_end] moves to the end and returns its offset. *)
val seek : fd -> int -> unit
val seek_end : fd -> int

val read_file : < Cap.open_in; .. > -> Fpath.t -> string
val write_file : < Cap.open_out; .. > -> Fpath.t -> string -> unit

(* [with_open_in caps f file] closes the channel when f returns or
 * raises. A failed open's Failure gives the file and the reason on both
 * systems ("f: No such file or directory", "f: cannot open"), as
 * FS.with_open_in's Sys_error does on the host. *)
val with_open_in : < Cap.open_in; .. > -> (Chan.i -> 'a) -> Fpath.t -> 'a

(* with_open_out creates or empties the file; with_open_append adds. *)
val with_open_out :
  < Cap.open_out; .. > -> (Chan.o -> 'a) -> Fpath.t -> 'a
val with_open_append :
  < Cap.open_out; .. > -> (Chan.o -> 'a) -> Fpath.t -> 'a

(* [readdir] gives the names in no particular order, and [] when it
 * cannot read the directory. *)
val readdir : < Cap.readdir; .. > -> Fpath.t -> string list
val is_directory : < Cap.readdir; .. > -> Fpath.t -> bool

val chdir : < Cap.chdir; .. > -> Fpath.t -> unit
val stat : < Cap.open_in; .. > -> Fpath.t -> stat
val exists : < Cap.open_in; .. > -> Fpath.t -> bool

(* How many names (hard links) the file has. *)
val links : < Cap.open_in; .. > -> Fpath.t -> int

(* [mtime] is the time of the last write; it is 0 for the boot image's
 * files on tiny-kernel. *)
val mtime : < Cap.open_in; .. > -> Fpath.t -> seconds

(* [remove] removes a file or an empty directory. *)
val mkdir : < Cap.open_out; .. > -> Fpath.t -> unit
val remove : < Cap.open_out; .. > -> Fpath.t -> unit

(* [link caps old new] does not work for a directory. *)
val link : < Cap.open_out; .. > -> Fpath.t -> Fpath.t -> unit
val rename : < Cap.open_out; .. > -> Fpath.t -> Fpath.t -> unit

(* [is_executable] looks at the owner's x bit. tiny-kernel has no modes,
 * so there no file is executable, and set_executable does nothing. *)
val is_executable : < Cap.open_in; .. > -> Fpath.t -> bool
val set_executable : < Cap.open_out; .. > -> Fpath.t -> bool -> unit

(* Sets an existing file's time to now, or creates it empty. *)
val touch : < Cap.open_in; Cap.open_out; .. > -> Fpath.t -> unit

(* Returns the current directory. It takes Cap.cwd, the pair of
 * chdir()'s Cap.chdir. *)
val getcwd : < Cap.cwd; .. > -> Fpath.t

(*****************************************************************************)
(* Time *)
(*****************************************************************************)

(* [time] counts from 2000 on both systems. tiny-ml's 31-bit integers
 * can hold the seconds since 2000 until 2034, but the seconds since 1970
 * would not fit. *)
val time : < Cap.clock; .. > -> seconds

val sleep : < Cap.clock; .. > -> milliseconds -> unit

(* [millis] is for durations; it counts from some start (on tiny-kernel,
 * from the boot, by ticks of 2.5 ms). *)
val millis : < Cap.clock; .. > -> milliseconds

(*****************************************************************************)
(* Descriptors *)
(*****************************************************************************)

(* A window's three descriptors. fd_stdin gives its keys, fd_draw takes
 * drawing messages (see KGraphics.mli), and fd_mouse is a box that
 * holds x, y and the buttons, each in a word, low byte first. They come
 * from a window, either tiny-kernel's or the host's
 * (TinyLibSystem/sdl/); without a window they are not open.
 *
 * Each is given by its capability, so that a function that draws or
 * reads keys says so in its type (old: constants); the descriptor given
 * is then held, as any open file's. The keys are the descriptor of
 * stdin, read as a window's keys under Cap.keyboard, as m-ix's Keyboard
 * reads /dev/cons; stdin() and read_line() read the same descriptor as
 * lines, under Cap.stdin. *)
val fd_stdin : < Cap.keyboard; .. > -> fd
val fd_draw : < Cap.draw; .. > -> fd
val fd_mouse : < Cap.mouse; .. > -> fd

(* A voice of the speaker, /dev/audio: messages written to it are sounds
 * (KAudio.mli). It takes Cap.audio, not Cap.open_out, which would let a
 * game write any file. Failure when there is no speaker (plain Unix,
 * the tests' stub). *)
val open_audio : < Cap.audio; .. > -> fd

(* fd_stdout and fd_stderr take Cap.stdout and Cap.stderr, as print()
 * and eprint() do (old: constants, the number written without a
 * capability). They are for a child's plumbing, its output made a
 * pipe's by dup2(), and for an unbuffered byte; text goes through
 * print() and eprint(). *)
val fd_stdout : < Cap.stdout; .. > -> fd
val fd_stderr : < Cap.stderr; .. > -> fd

(*s: signature [[TinyLibSystem.ready]] *)
(* [ready fds until] returns the first of fds that can be read without
 * waiting, or None once [millis] reaches until (never when until is
 * None). A window's loop waits this way for a key, the mouse, the wire,
 * or the next frame.
 *
 * It is a small select(): reads only, one descriptor returned, and a
 * deadline rather than a timeout. Plan 9 has no select, and m-ix does
 * it Plan 9's way, in lib_core's Source: a process blocked in a read
 * for each thing waited for, and channels to choose among them. t-IX
 * has no threads nor channels, so tiny-kernel gives the call instead,
 * and a window's program writes its loop of events itself. Each
 * implementation does it its own way:
 * - tinykernel/ makes the kernel's call ready, KCalls.sys_ready(),
 *   which blocks the process until one descriptor is readable or the
 *   clock reaches until, by an alarm;
 * - sdl/ shows the window, reads SDL's events and feeds the speaker,
 *   then polls its descriptors every 5 ms;
 * - unix/ has no window and raises Failure, and teststub/ answers at
 *   once with the keys' descriptor. *)
val ready : fd list -> milliseconds option -> fd option
(*e: signature [[TinyLibSystem.ready]] *)

(* [read fd max] does not wait for more than what comes next, as cat at
 * the console needs; "" at the end. *)
val read : fd -> int -> string

val read_all : fd -> string
val write : fd -> string -> unit

(* [save n] copies n to a descriptor away from the low numbers, which is
 * not passed on to the programs that are run; it is None when n is not
 * open. *)
val save : fd -> fd option

val dup2 : fd -> fd -> unit

(* [pipe] returns the read end and the write end, which are not passed
 * on to the programs that are run. *)
val pipe : < Cap.pipe; .. > -> fd * fd

(* [box] exists on tiny-kernel only. It is a pipe that keeps only what
 * was last written, and that can be read once, like the mouse on
 * descriptor 4 (tiny-windows gives each window a box). *)
val box : < Cap.pipe; .. > -> fd * fd

(*****************************************************************************)
(* Processes *)
(*****************************************************************************)

(*s: signatures [[TinyLibSystem]] processes *)
(* [fork] returns None in the child. It raises Failure when it cannot
 * fork ("try again" on tiny-kernel, when all the process slots are
 * taken). *)
val fork : < Cap.fork; .. > -> pid option

(* [kill] sends SIGKILL on the host. It returns false when there is no
 * such process, or when it is not ours to end. *)
val kill : < Cap.kill; .. > -> pid -> bool

(* [exec caps file argv env], with env given as name=value, returns only
 * when it fails, and then it returns the reason (always "not found" on
 * tiny-kernel). *)
val exec :
  < Cap.exec; .. > -> Fpath.t -> string list -> string list -> string

(* When there is no such child, the host raises Failure, as any call
 * that fails does (old: Unix's error), and tiny-kernel returns "", a
 * success: the kernel says only that no child is left. *)
val wait : < Cap.wait; .. > -> pid -> status

(* [wait_any] returns None when there is no child. *)
val wait_any : < Cap.wait; .. > -> (pid * status) option
(*e: signatures [[TinyLibSystem]] processes *)

(* [shell caps vars script] flushes, then starts rc -e on script with
 * vars (lists of words) set. On the host rc is tiny-shell from the
 * PATH, and vars go in its environment. On tiny-kernel, rc is /bin/rc,
 * vars become assignments, and the script goes in a file (an argument
 * has 64 bytes at most), which rc reads whole and removes first. *)
val shell :
  < Cap.fork; Cap.exec; Cap.env; Cap.open_out; Cap.stdout; Cap.stderr; .. > ->
  (string * string list) list -> string -> pid option

(* [spawn caps file argv] (argv with the name first) copies nothing of
 * this process, whereas fork copies it whole; it does not wait. The
 * browser's player and pager use it. *)
val spawn : < Cap.fork; Cap.exec; .. > -> Fpath.t -> string list -> pid option

(* Nothing is flushed. For Err msg, msg is printed on stderr first. *)
val exit : < Cap.exit; Cap.stderr; .. > -> Exit.t -> 'a

(*****************************************************************************)
(* The network *)
(*****************************************************************************)

(* [dial] raises Failure when it cannot dial. On the host it works
 * only in a window, which plays the wire's other end (port 70 of
 * 10.0.0.1, which gives a web page or a picture), as tiny-machine
 * does. *)
val dial : < Cap.network; .. > -> string -> int -> fd
(*e: tiny/TinyLibSystem.mli *)
