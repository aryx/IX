# Plan: what t-IX could gain next, within its 50,000 lines

**Status: not started** (2026-12-25). t-IX is at 41,475 lines (`make loc`), so about 8,500 are left. The sizes below are guesses.
The budget is a ceiling, not a target: each line added is one more for `tIX.nw` to explain. The aim is to use about half.

## The steps, in order
1. **tiny-windows and TinyLibGUI** (600 lines). Windows: selection, snarf and paste, scrollback. Widgets: a caret that moves, lists, scroll bars, check boxes.
2. **Source lines** (350). A table from pcs to lines, through tiny-cc, tiny-ml, tiny-as and tiny-lk, read by debug, prof and an uncaught exception.
3. **Name spaces and remote files** (700). `bind`, `mount`, and a small file protocol like 9P over IL. Today the kernel has one fixed union of trees.
4. **Security** (800). ChaCha20-Poly1305, X25519, SHA-256, an encrypted IL link, then a remote shell.
5. **Two applications** (600). A file manager, then a music editor on the kernel's sound.

These come to about 3,050 lines, so t-IX would be near 44,500. Each step gets its own plan before any code.
Steps 1 to 3 come before the literate book if it starts soon: step 3 changes the kernel's design, and so its chapters.

## To decide after step 5
- **tiny-analyze** (1,000): a small Datalog engine over tiny-ml's trees, so that t-IX can check itself without m-IX.
- **tiny-emacs** (250): several buffers, the region, redo.
- **tiny-db** (150): transactions of several statements, time travel, compaction.
- **A calendar with notes** (350).
- **Demand paging and swap** (400), the least urgent.

## Left out
- Decided before: floats, lex and yacc, `tr` and `sed`, and threads unless a program needs them.
- TCP and TLS: IL and the gateway were chosen on purpose.
- CSS and JavaScript: tiny-browser keeps no document tree.
- Games: they are not counted, so they need no room here.

## The checks for each step
- `make test`, `make -C tiny check` and `make -C tiny/TinyKernel check` pass, with a new test for the new feature.
- `make self-quick-tix` passes when the kernel or the toolchain changes.
- `make loc` before and after, with the real size written here beside the guess.
- The program's `.mli` header is updated: `dropped:`, `exercises:` and, if there is one, `twist:`.
