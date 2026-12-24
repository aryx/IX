(* A tiny kernel, written in ML, for tiny-machine (TinyMachineMain.ml). It
 * contains the essentials of an operating system and borrows nothing
 * from an existing kernel except ideas. Its programs are in ML (most of
 * them) or in C (sh, mltests and the network's):
 *
 *     ./tiny-machine tiny-kernel   (at the top of ix; or make run in TinyKernel/)
 *     $ echo hello | wc; mkdir d; cd d; echo x > f; cd ..; cat d/f; ls
 *     $ ls /; ls /dump                          the next boot: f is still there
 *     $ mltests
 *     ./tiny-machine -window tiny-kernel      its screen in a window
 *     $ paint                                 or windows, and paint in a window
 *
 * Why it is not a twin of an existing kernel. In ix, each mini-xxx is
 * a twin of an original program, while each tiny-xxx keeps what is
 * fundamental and drops the rest according to what it costs. A kernel
 * seems to call for a twin (of xv6 or 9pi) for two reasons. First, it
 * is not a leaf: its system calls are a contract with every program
 * above it, so a new interface means a new userland. Second, a
 * reference implementation answers the hard questions (what wait
 * returns and when, what the reader of a dead pipe sees), and that has
 * been the first debugging tool of mini-9pi and mini-xv6. But xv6 is
 * tiny only for C: it has locks, a kernel stack per process, and an
 * on-disk file system. In ML other paths are shorter, so this kernel
 * keeps the concepts and chooses its own way to implement each one:
 *
 *   concept                how it is done             why it is cheap here
 *   user and kernel        a trap returns from        the machine has one way
 *   modes, system calls    k_run; a system call is a  in and one way out
 *                          match on its number
 *   preemptive scheduling  round robin on the timer   the processes are a
 *                                                     list; the one that ran
 *                                                     is moved to the end
 *   protection             tiny-machine's relocating  there are no page
 *                          window gives each process  tables to build
 *                          a partition of the size
 *                          its program asks for
 *   processes              fork, exec, spawn, exit,   with a window, fork just
 *                          wait                       copies a partition, in
 *                                                     one k_copy
 *   blocking               each waiting process has   there is no kernel stack
 *                          a closure, the rest of     per process, no swtch,
 *                          its call, which the        no sleep and no locks
 *                          scheduler retries
 *   files and directories  the root is on the disk    there is no log, no fsck
 *                          (KFS.ml), with inodes      and no map of free
 *                          copied on write; the boot  blocks: a commit writes
 *                          image's files, a tree of   one block, and a
 *                          ML values, are in a union  collector finds the free
 *                          with it                    ones
 *   console, pipes         other kinds of open files  pipes make a shell a
 *                                                     shell
 *   a screen, a mouse      descriptors 3 and 4 of a   KGraphics.ml draws; no
 *                          program: it writes         memory is shared, so
 *                          drawing messages (the      there is nothing to map
 *                          kernel owns the pixels)
 *                          and reads the mouse
 *                          position
 *   a window system        a program                  a window's program gets
 *                          (TinyWindows.ml) that      the same kind of
 *                          uses pipes and a box, a    interface the kernel
 *                          pipe that keeps only the   gives
 *                          last write (for a
 *                          window's mouse)
 *   waiting for several    ready(fds, n, until) is    again a closure: a list
 *   things, or for a time  one more closure, which    is scanned, and there
 *                          uses the clock's ticks     are no select queues
 *
 * The files. After the kernel, the boot image carries the few programs
 * needed to repair a disk (sh, rc, the utilities, ed), which are read
 * from memory. The rest of the system (/bin, /lib and /examples) is on
 * the first disk (disk.img, made by tiny-mkfs), and the sources (/src)
 * are on the second (src.img).
 * With a disk (-d), the disk is the root, as in Plan 9. / is a union
 * of the disk's root, of /boot (the image's files alone) and /dump
 * (the snapshots of earlier boots), and of the image's files; so /bin
 * shows the disk's /bin and /boot/bin together. What is written goes
 * to the disk and is kept. A file of the image that is written through
 * its /bin name is copied to the disk first. The first shell starts in
 * /usr/glenda: glenda is the user of a Plan 9 installed from its CD
 * (and the name of its bunny). With no disk, the tree is the image's
 * files alone, and it lives in memory until the halt.
 *
 * How it runs. The toplevel reads the files carried by the image,
 * creates the first process (/bin/sh, with the console as its 0, 1 and 2),
 * and enters [schedule], a loop that never returns: run a process
 * until it traps, handle the trap, and choose again. A process has a
 * slot (a partition, and a frame of 17 words where kentry.s saves its
 * registers), a pid, a state, a parent, its descriptors and its
 * current directory.
 *
 * Several cores (tiny-machine -cores n, plan_tiny_multicore.md). The
 * whole kernel runs on core 0 only: one heap and one collector,
 * written for one thread. The other cores only run processes, in
 * kentry.s's slave loop, which runs no ML. Core 0 writes a process's
 * frame, window and time slice in core k's mailbox and raises k's
 * interrupt. Core k runs the process until it traps, writes the cause
 * back, and raises core 0's interrupt; core 0 then handles the trap as
 * one of its own ([back]). So the kernel needs no locks, and its data
 * structures did not change. What does not scale is the system calls,
 * which all run on one core, but a compiler makes few of them. The
 * first multiprocessor Unix kernels worked the same way, with a master
 * and slaves (Purdue's dual VAX, Goble and Marsh, 1982):
 *
 *     core k                                  core 0
 *     runs P (from k's mailbox) ── a trap ──> [interrupts]: handles P's
 *     puts the cause and value in the         trap as its own ([back]);
 *     mailbox, interrupts core 0, waits       gives P or another to k
 *                               <── k's interrupt (frame, window, slice)
 *
 * The kernel is several files, units that tiny-ml compiles one by one
 * in this order (TinyKernel/Buildfile's UNITS). First come the modules
 * it stands on: KRaw (the machine's bytes), KGraphics, KNetwork,
 * KAudio, KFS and KMemory. Then come its own parts, which were once
 * sections of this file: KMachine (the externals and the devices'
 * addresses), KFiles (the tree of files, and what a descriptor is),
 * KProcs, KDevices (the screen, the mouse, the clock and the speaker),
 * KIO (reads and writes), KCalls (the system calls) and KScheduler.
 * This file is the boot.
 *
 * Here is how the kernel divides the machine's 256 MB (kruntime.c has
 * the numbers; a process sees only its own partition, starting at 0,
 * thanks to the machine's relocating window):
 *
 *     0x000000   the image: kentry.s, the runtime, the kernel; then the
 *                files it carries, each a name, a size and the bytes
 *                (10 MB at most; the system and the sources are on
 *                the disks, which the Makefile makes with tiny-mkfs)
 *     0xa00000   the file system's buffers and its map of the
 *                disk's blocks (KFS.ml)
 *     0xb00000   the value stack: the kernel's own roots (TinyML's)
 *     0xb40000   the frames, 68 bytes per slot: r1 to r15 and the pc
 *                of each process that is not running
 *     0xb41000   the cores' mailboxes, 64 bytes each
 *     0xb50000   the place of a packet, sent or received
 *     0xb51000   with pages, a byte for each page of the processes'
 *                memory, counting its users (KMemory.ml)
 *     0xb60000   the bounce buffer, through which a buffer in several
 *                pieces is read or written (sys_rw; unused with
 *                partitions)
 *     0xc00000   the speaker's ring
 *     0xd00000   the pixels of images, such as the font and the hidden
 *                windows
 *     0xf00000   the screen, 1024 by 768 bytes; more images after it
 *    0x1000000   the heap, two halves of 8 MB, which holds every file
 *                written, every pipe, descriptor table and closure
 *    0x2000000   the processes' partitions: 1 MB each, or what an
 *                texe's header asks for (tiny-lk -a), found
 *                first-fit when a program starts
 *    0xfffffc0   the devices, reached as -64 to -4
 *
 * A process's memory is managed by KMemory, which also tells the
 * history of each scheme (plan_tiny_memory.md):
 * - a partition, by default, the simplest way;
 * - segments, with MEMORY=segments: the program's text is read-only
 *   and shared by all its runs;
 * - pages of 4 KB, with MEMORY=pages (tiny-machine's Sv32): a page is
 *   given at its first touch, and fork copies a page only at the first
 *   write to it.
 * With partitions, fork copies the parent's whole partition. spawn,
 * which is fork and exec in one, copies nothing; tiny-build starts each
 * recipe's rc with it, since its own partition is 16 MB.
 *
 * dropped:
 * - swapping (pages on the disk);
 * - the kernel itself running on several cores at once (only
 *   processes run on the other cores, as above);
 * - users and permissions;
 * - signals and notes, but for their killer case, ^C: kill(pid) ends a
 *   process as a fault does (with status -1); ^C at the console kills
 *   every process but the shell, and one process may ask to be told
 *   instead, by polling: interrupted() (KCalls.sys_interrupted(),
 *   where the choice is argued). Plan 9's notes would be the way to
 *   more: a note is a string (any program's own, its data in it), posted
 *   by a write to /proc/n/note, queued; Unix's signals are a fixed set
 *   of numbers, merged, sent by a call of their own.
 * The system calls are specific to this kernel (its programs are in
 * ../user/), but t6's cat, echo, ls, wc, mkdir and rm run unchanged,
 * because they use only calls the two kernels have in common.
 *
 * twist:
 * A system call that must wait (a read on an empty pipe, or a wait)
 * leaves its process Waiting, with the rest of the call stored as a
 * closure, where Unix's and Plan 9's kernels, and mini-9pi's, keep a
 * kernel stack per process and sleep on it. The scheduler calls that
 * closure when it looks for a process to run, and the process becomes
 * ready again once the closure can finish. So there is no wakeup to
 * forget (the lost-wakeup bug of sleep and wakeup) and no channel: a
 * process waits on a condition, as with Brinch Hansen's await and Plan
 * 9's sleep(r, cond), at the price of one retry per scheduling round.
 *
 * A process consists of two very different things. One is its
 * partition and its frame, plain memory that the collector never sees
 * and that is accessed with peek and poke. The other is its record, an
 * ML value, where the descriptors are a list of (number, file) pairs
 * and a file is a variant. Here is the whole mechanism for a read that
 * must wait (wc reading a pipe that nothing has been written to yet):
 *
 *     wc: sys read      the trap ends k_run; [syscall] finds the file
 *                       and the buffer and calls [block] with the
 *                       attempt, a closure that reads what is there,
 *                       puts the count in the frame's r1, and returns
 *                       true
 *     the attempt       returns false: the pipe is empty and still has
 *                       a writer; wc becomes Waiting with that
 *                       closure, and goes to the end of the round
 *     [schedule]        [runnable] goes down the list: a Ready process
 *                       is chosen; for a Waiting one, its closure is
 *                       called again
 *     echo: sys write   the pipe's buffer grows; echo keeps running
 *     [schedule]        this time wc's closure returns true: the
 *                       answer is already in its frame, wc is Ready,
 *                       and k_run runs it
 *
 * Nothing links the pipe to the processes waiting on it: no queue, no
 * channel, no wakeup. The closure holds the file, the address and the
 * count, which is exactly what a C kernel keeps the sleeping process's
 * kernel stack for.
 *
 * archi:
 * The toolchain is entirely ix's own, and so is the bridge between ML
 * and the machine. It is small, where the bridge of mini-9pi and
 * mini-xv6 (kernels/lib_machine/: ocaml-light's C runtime, gcc, boot
 * code, C glue) cannot be:
 * - tiny-ml: the second back end of the stack machine (TinyML.ml);
 * - the runtime: runtime/ml/ml.c, shared with every tiny-ml
 *   program, and kruntime.c, which holds the kernel's memory layout and
 *   ten functions on bytes (peek, poke, copying a string from memory
 *   and to it);
 * - kentry.s, one page of assembly: k_run (which runs the process until
 *   its next trap, so the kernel calls a process like a function, the
 *   way a hypervisor's KVM_RUN runs a guest), the trap entry, the
 *   timer, and the window; kcopy.s, the loops that copy a partition
 *   at fork and zero memory.
 * The compiler needs no new primitive: the machine is reached through
 * externals, which are functions written in C or in assembly.
 *
 * context:
 * It is the tiny program in ix's Kernel row (see the README), as
 * mini-9pi is the mini one. It is not a new version of the
 * kernels that came before it on the same machine (v0 and t6 in
 * steps/, written in assembly and C). The rest of this kernel is in
 * folders: machine/ (what reaches tiny-machine, with kentry.s and
 * kruntime.c), processes/ (their memory, the system calls and the
 * scheduler), files/ and devices/. The programs are in ../user/.
 *
 * exercises:
 * Each is cheap in this design:
 * - a cache of the disk's blocks, and a count of the instructions it
 *   saves (today each access reads its blocks again, since the disk
 *   is instant);
 * - keep each waiting process's closure together with what it waits
 *   for, and retry it only when that changes (a wakeup again, but a
 *   typed one);
 * - measure the kernel's own heap: print its live words after each
 *   collection, and at halt.
 *
 * cs-history:
 * The sixth edition Unix kernel (1975), the one that John Lions's
 * commentary turned into a textbook, blocks a process with
 * sleep(chan, pri) and wakes every process sleeping on that address
 * with wakeup(chan). Each process has a kernel stack, and swtch, which
 * switches stacks, carries the comment "You are not expected to
 * understand this". xv6 keeps all three, and adds a lock passed to
 * sleep so that a wakeup cannot slip in between the test and the
 * sleep. This file's waiting has no such window, because the test
 * itself is the waiting.
 *
 * others:
 * Not every system makes a process the way Unix does. VMS's $CREPRC
 * and Windows's CreateProcess start a process in a program, with no
 * fork at all; POSIX added posix_spawn (1003.1d, 1999), for machines
 * without an MMU and for speed; BSD's vfork (from memory: 3BSD's)
 * let the child borrow its parent's memory until its exec, before
 * copy-on-write; Plan 9's rfork says what the child shares. Baumann et
 * al., "A fork() in the road" (2019), argue that fork has become a
 * burden. This kernel has both: fork and exec because a shell is
 * written with them (rc's redirections are done in the child),
 * spawn because a parent of 16 MB that starts rc should not copy
 * itself first.
 *
 * design:
 * A kernel either keeps a stack for each process and blocks in the
 * middle of a call (Unix, Linux, xv6, Plan 9), or has a single stack
 * and must record, when a call cannot finish, what remains to be done
 * (Mach after Draves's continuations, and every event loop). Lauer and
 * Needham argued in 1978 that the two are duals: a program written in
 * one style can be mechanically turned into the other. In C the second
 * style costs a structure and a function for each place where a call
 * may stop, which is why C kernels choose stacks. In ML the compiler
 * builds that structure for us, a closure, and the second style is the
 * shorter one.
 *
 * comeback:
 * A kernel written in a language with a garbage collector and no
 * pointer arithmetic is an old idea that keeps coming back: Burroughs's
 * MCP in an Algol dialect (1961), the Lisp machines, Xerox's Pilot in
 * Mesa (1980), SPIN in Modula-3 (1995), Microsoft's Singularity (from
 * 2003), MirageOS in OCaml (2013), and, for safety without a
 * collector, Rust in Linux (2022). Each time, the argument is that the
 * language can do some of the protection that hardware and discipline
 * do in C. Here protection is still done by the hardware (the window);
 * what the language provides is the file tree and the closures.
 *
 * worse-is-better:
 * Two costs are accepted. First, a waiting call is retried at every
 * round instead of being woken up, which wastes work while nothing
 * changes (the two shortcuts in [runnable] and [idle] exist because
 * this showed up). Second, fork copies the parent's whole partition
 * (16 MB for tiny-build, hence spawn), a program's memory is a guess
 * made when it is linked, and there can be only sixteen processes.
 * Both are things a real kernel spends its cleverness on, and both
 * can be measured here (the machine counts instructions).
 *
 * references:
 *  - P. Brinch Hansen, "Structured Multiprogramming" (CACM 1972): await
 *  - R. Pike et al., "The Use of Name Spaces in Plan 9" (1993), and
 *    Plan 9's sleep and wakeup
 *  - D. M. Ritchie and K. Thompson, "The UNIX Time-Sharing System"
 *    (CACM 1974): fork, exec, pipes
 *  - R. Draves et al., "Using Continuations to Implement Thread
 *    Management and Communication in Operating Systems" (SOSP 1991)
 *  - A. Kivity et al., "kvm: the Linux Virtual Machine Monitor" (OLS
 *    2007): a guest run by a call that returns when the guest exits
 *  - G. Hunt and J. Larus, "Singularity: Rethinking the Software
 *    Stack" (2007): a kernel in a safe, garbage-collected language
 *  - A. Madhavapeddy et al., "Unikernels" (ASPLOS 2013): MirageOS, a
 *    kernel in OCaml
 *  - P. Denning, "Virtual Memory" (Computing Surveys 1970): partitions
 *    before pages
 *  - A. Baumann et al., "A fork() in the road" (HotOS 2019): spawn
 *    against fork
 *)

(* This is a program, compiled by tiny-ml only. OCaml does not compile
 * TinyKernel.ml (its externals are in kentry.s and kruntime.c), so
 * nothing checks this file against it. It exports nothing. *)
