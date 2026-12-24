(* tiny-mkfs makes a disk of tiny-kernel's file system on the host,
 * filled with files of the host, for tiny-machine -d. Its usage and
 * examples are in [help], which is what tiny-mkfs -h prints.
 *
 * The disk is written by the kernel's own file system code,
 * TinyKernel/files/KFS.ml, compiled by OCaml for the host (as are its test
 * and tests/KFS_tests/Cat.ml, which reads a disk back). The disk is
 * first mounted blank, so it is formatted exactly as the kernel
 * formats it at its first boot. Then each file is created and written
 * as a program's write would do it. A disk is therefore right by
 * construction: there is no second writer of the format to keep in
 * step with the kernel.
 *
 * tiny/Makefile uses it to make two disks: disk.img holds the
 * system (/bin, /lib, /examples) and src.img holds the sources (/src).
 * This keeps them out of boot.img, whose files must fit in 10 MB, below
 * where the file system's buffers start. m-ix's machine has the same
 * split between its boot.img and its card.img.
 *
 * twin:
 * mini-mkfs, m-ix's version of xv6's mkfs.c. This one follows its
 * command line: -m, name=file, and directory/. We dropped -b and -i,
 * because here a block is always 1 KB, and the inodes are a file of
 * their own (see KFS.mli). *)

(* What goes on the disk, from the command line: File (name, file) is
 * the host's file under name on the disk (name=file), and Dir name an
 * empty directory (name/). A name with / makes the directories on its
 * way. *)
type spec = File of string * Fpath.t | Dir of string

(* [spec arg]: name=file or name/; Failure otherwise *)
val spec : string -> spec

(* [make caps kcaps megabytes specs]: the bytes of a disk of that size, with
 * the files and directories of specs. The disk is mounted blank by
 * KFS and each file written by it, the dates 0, so that the same files
 * make the same disk. Host files that are one (hard links, as
 * install's ln makes) are one on the disk, by a link. Raises
 * KFS.Disk_full, and Failure on a name given twice or a file where a
 * directory goes. *)
val make :
  < Cap.open_in; .. > -> < Kcap.fs; .. > -> int -> spec list -> Common.blob

(* [files kcaps disk]: a disk read back, each file's path and size and each
 * directory's path and a /, a line each (tiny-mkfs -l) *)
val files : < Kcap.fs; .. > -> Common.blob -> string list

(* [main kcaps caps argv] runs tiny-mkfs's command line. *)
val main :
  < Kcap.fs; .. > ->
  < Cap.open_in; Cap.open_out; Cap.stdout; Cap.stderr; .. > ->
  string array -> Exit.t
