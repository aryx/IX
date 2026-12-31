#!/usr/bin/env python3
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# Lines of code across ix, grouped as ix is: the mini programs, the
# faithful twins, with the libraries they share (m-ix: assembler/,
# languages/c/, ..., kernels/, lib_*/), the tiny programs (t-ix: tiny/,
# one line per file, since a file is a program), u-ix (micro/, a line
# per directory), and apart from all of them the tests (every tests/
# or X_tests/ directory, and the top tests/).
# OCaml (.ml, .mli, .mll, .mly), C (.c, .h) and assembly (.s): the
# runtimes, the kernels' starts, lib_core/libc/. Each line is counted
# once, as code (it has some code, maybe a comment too), comment (only
# a comment, or inside one) or blank.
#
# The files are git's (tracked, and new ones not ignored), so _build/
# is never counted. Neither are syncweb's marks, the comments that tie
# a file to its literate book (MARK, below), nor is what ix runs the
# same without, the alternatives and the optional: APART, below, has
# the list, each with its reason, and the last lines printed are their
# sum and each one's lines (-v: a row each, with why it is apart):
# compat/ (a reference's exact output), opti/ and ssa/ (optimizations),
# the kernel's steps, the kernels' reference build (by ocaml-light
# and gcc) with mini-9pi's pixels in C, the runtime's header for gcc
# (gnu.h), the systems of kernels/ that
# are not mini-9pi's (mini-xv6, mini-oberon, mini-singularity...),
# mini-smalltalk, which is mini-squeak's, and the playground's
# languages (mini-scheme, mini-pascal with lib_terminal/) and their
# two programs in editors/ (drscheme, turbopascal) and
# examples/, tiny/TinyKernel/steps/ (t-ix's own exception: tiny/tiny-os/
# before 2026-10-13; and from 2026-11-18 tiny/examples/, tiny-machine's
# web page, TinyMachineWeb, and tiny/TinyLibSystem/unix/, the tiny
# programs' host on Linux; from 2026-12-20 tiny-machine's hosts but
# the main target's, tiny/TinyMachine/hosts/'s sdl/, unix/ and web/), and the
# sdl/ and
# tty/ directories, a program's hosts on Linux. The apps and the games
# count, in each system (2026-12-24; apart from 2026-10-29 to then).
#
# The header comment of an .ml or an .mli (its first comment, after
# the two lines of the author and the copyright when it has them) is
# the module's documentation, and where its history and references are
# told: it teaches. Its lines are taken off every row, and so off the
# two numbers to keep small, m-ix's and t-ix's (and off the comment
# lines, a header being one comment); they are said apart, at the end:
# a number to keep small must not be a reason to teach less, and every
# row is counted by the same rule. In it, a paragraph that is around the module
# rather than the module's own has a tag before it (docs/tags.md:
# cs-history:, modern:, ...): counted by tag.
#
# Usage: scripts/stats/loc.py [-v | -l | -t | -u | -r]
#   -v: every subdirectory (kernels/xv6/, lib_core/libc/, ...) and every
#       tests/ directory rather than one line per program (without -v,
#       the tests are their total alone, with no line per program)
#   -l: only today's line for docs/loc.md, the log of those last numbers
#   -t: only t-ix: tiny/'s rows (a program's .ml, .mli and directory
#       in one), its total with the header comments, and what of tiny/
#       is not counted (tiny/'s make loc)
#   -u: only u-ix: micro/'s rows, its total with the header comments,
#       and its tests' lines (micro/'s make loc)
#   -r: only the lines of each row of the tables in README.md and
#       tiny/README.md, to update them (make loc-readme)
#
# The lines come first, next to the name they count; then the files,
# the lines of each language (ocaml, c, asm), and the code, comment and
# blank lines. A group's total comes first, its parts indented under
# it. Then the same by kind of file: .ml, .mli, .mll and .mly, .c, .h,
# .s, without the tests. Last, the numbers to keep small, what there
# is to read for an operating system and its tools: m-ix (the mini
# programs and the libraries), t-ix (the tiny programs) and u-ix
# (micro/), without the tests, then each with its header comments,
# and the lines of m-ix's under each tag; and under m-ix, said not counted in it, what
# is apart:
# its sum, then each entry's lines, those of kernels/ and of languages/
# together (-v: each entry of APART with why it is apart). A row with
# files apart has a * after its name.

import os
import re
import subprocess
import sys
from collections import defaultdict

# ---------------------------------------------------------------------
# Counting the lines of a file
# ---------------------------------------------------------------------

CHAR = re.compile(r"'(\\[\\'\"ntbr ]|\\[0-9]{3}|\\x[0-9a-fA-F]{2}|[^\\'\n])'")
QUOTED = re.compile(r"\{([a-z_]*)\|")


# A mark of syncweb's, alone on its line: a chunk of the literate book
# starts (s:), ends (e:) or goes on (x:) there, (*s: type [[Mem.t]] *)
# or /*s: ... */. No space comes before the letter: with one, it is a
# comment like another ("(* x: n words, four a line").
MARK = re.compile(r"^[ \t]*[/(]\*[sex]: .*\n?", re.M)


def unmarked(text):
    """the text without its marks' lines, which are the book's and not
    the program's: taken off before anything is counted, since a mark is
    also a file's first comment, where header looks for the license"""
    return MARK.sub("", text)


def count(text, c_comments=False):
    """(code, comment, blank) lines of an OCaml source: a small lexer
    for comments (nested, and with strings inside them), strings,
    quoted strings {id|...|id} and character literals ('"'); with
    c_comments, ocamlyacc's /* ... */ too (not nested)."""
    code = comment = blank = 0
    has_code = has_comment = False
    depth = 0  # comments nesting
    close = None  # inside a string: what ends it
    i, n = 0, len(text)
    while i <= n:
        if i == n or text[i] == "\n":
            if has_code:
                code += 1
            elif has_comment or depth > 0:
                comment += 1
            elif i < n or (n > 0 and text[-1] != "\n"):
                blank += 1
            has_code = False
            has_comment = depth > 0
            i += 1
            continue
        c = text[i]
        if close is not None:
            if depth > 0:
                has_comment = True
            elif not c.isspace():
                has_code = True
            if close == '"' and c == "\\":
                # an escape, but not over the newline of a "...\
                # continued" string: the line must still be counted
                i += 1 if text.startswith("\\\n", i) else 2
                continue
            if text.startswith(close, i):
                i += len(close)
                close = None
                continue
            i += 1
            continue
        if c_comments and text.startswith("/*", i):
            end = text.find("*/", i + 2)
            end = n if end < 0 else end + 2
            # the lines it spans, but its last, are comment lines
            for _ in range(text.count("\n", i, end)):
                if has_code:
                    code += 1
                else:
                    comment += 1
                has_code = False
            has_comment = True
            i = end
            continue
        if text.startswith("(*", i):
            depth += 1
            has_comment = True
            i += 2
            continue
        if depth > 0 and text.startswith("*)", i):
            depth -= 1
            i += 2
            continue
        if depth > 0:
            if not c.isspace():
                has_comment = True
            if c == '"':
                close = '"'
            i += 1
            continue
        if not c.isspace():
            has_code = True
        if c == '"':
            close = '"'
            i += 1
            continue
        if c == "{":
            m = QUOTED.match(text, i)
            if m:
                close = "|" + m.group(1) + "}"
                i = m.end()
                continue
        if c == "'":
            m = CHAR.match(text, i)
            if m:
                i = m.end()
                continue
        i += 1
    return code, comment, blank


def count_c(text):
    """(code, comment, blank) lines of a C or assembly source (Plan
    9's: its comments are C's): /* ... */, // to the line's end, and
    strings and characters, where a comment doesn't start."""
    code = comment = blank = 0
    has_code = has_comment = False
    inside = False  # a /* ... */
    i, n = 0, len(text)
    while i <= n:
        if i == n or text[i] == "\n":
            if has_code:
                code += 1
            elif has_comment or inside:
                comment += 1
            elif i < n or (n > 0 and text[-1] != "\n"):
                blank += 1
            has_code = False
            has_comment = inside
            i += 1
            continue
        c = text[i]
        if inside:
            if text.startswith("*/", i):
                inside = False
                i += 2
            else:
                i += 1
            has_comment = True
            continue
        if text.startswith("/*", i):
            inside = has_comment = True
            i += 2
            continue
        if text.startswith("//", i):
            has_comment = True
            end = text.find("\n", i)
            i = n if end < 0 else end
            continue
        if c in "\"'":
            # to its end on this line, a \ taking the next character
            has_code = True
            i += 1
            while i < n and text[i] != c and text[i] != "\n":
                i += 2 if text[i] == "\\" and i + 1 < n and text[i + 1] != "\n" else 1
            i += 1 if i < n and text[i] == c else 0
            continue
        if not c.isspace():
            has_code = True
        i += 1
    return code, comment, blank


# ---------------------------------------------------------------------
# The header comments
# ---------------------------------------------------------------------

def comment_end(text, i):
    """the position past the comment that starts at [i] (nested ones in it)"""
    depth = 0
    while i < len(text):
        if text.startswith("(*", i):
            depth, i = depth + 1, i + 2
        elif text.startswith("*)", i):
            depth, i = depth - 1, i + 2
            if depth == 0:
                break
        else:
            i += 1
    return i


def header(path, text):
    """The header comment of an .ml or an .mli, as (start, end) in the
    text, or None: the file's first comment, or its second when the
    first is the author's and the copyright's two lines (an .ml's). It
    is the module's documentation, where the idea, its history and its
    references are told (docs/tags.md): it teaches, and its lines are
    not m-ix's nor t-ix's to keep small. No tag marks it: its place
    does."""
    if not path.endswith((".ml", ".mli")):
        return None
    i = len(text) - len(text.lstrip())
    if not text.startswith("(*", i):
        return None
    end = comment_end(text, i)
    # the license's two lines, and a line of origin put before the
    # header ("(* ix: the author's playground's ... *)": its place is
    # after): the header is the comment after them
    while "Copyright (C)" in text[i:end] or (text.startswith("(* ix:", i) and "\n" not in text[i:end]):
        # or the header goes on in the license's comment, after a " *"
        # line (an .ml's testing:, the author's shape)
        c = text.find("Copyright (C)", i, end)
        nl = text.find("\n", c, end) if c != -1 else -1
        if nl != -1:
            more = re.search(r"\n *\*[ \t]*\n *\* *\S", text[nl:end])
            if more and more.start() == 0:
                return nl + text[nl + 1:end].index("\n") + 2, end
        i = end + len(text[end:]) - len(text[end:].lstrip())
        if not text.startswith("(*", i):
            return None
        end = comment_end(text, i)
    return i, end


# A section's banner, its rules (*****) or (*-----*) around its title
# (the author, 2026-12-19: "maybe we should not count those sectionning
# lines in make loc? especialy the (*****) or (*----*) one"): they draw
# the module's plan, and a budget must not be a reason to leave them out,
# as for the header comments. They are taken off as a header is, and
# said apart with it; the title between them is counted.
RULE = re.compile(r"^[ \t]*\(\*[*-]{8,}\*\)[ \t]*$", re.M)


def rules(text, h):
    """the rule lines of the banners, outside the header h"""
    return sum(1 for m in RULE.finditer(text)
               if not (h and h[0] <= m.start() < h[1]))


# the theme tags of docs/tags.md: on a line of its own in a header
# comment, before the paragraph it is about
TAGS = ["cs-history", "modern", "others", "evolution", "design",
        "terminology", "why-win", "comeback", "road-not-taken", "reframe",
        "worse-is-better", "why-study", "plan9-is-cleaner", "testing"]


def tagged(text):
    """{tag: lines} of the paragraphs under a tag: the tag's line and
    those after it, to the next blank line; and {tag: paragraphs}"""
    counts = defaultdict(int)
    times = defaultdict(int)
    current = None
    for line in text.splitlines():
        # a comment's lines may each start with " * "
        word = line.strip().lstrip("*").strip()
        if word.endswith(":") and word[:-1] in TAGS:
            current = word[:-1]
            times[current] += 1
        elif not word or word == ")":
            current = None
        if current:
            counts[current] += 1
    return counts, times


# a tag with its paragraph's text after it, "cs-history: The first ...":
# tagged above does not see it, and its paragraph would go uncounted
TAG_WITH_TEXT = re.compile(r"^\s*\*?\s*(" + "|".join(TAGS) + r"): \S")


def misplaced(text):
    """the line numbers of the tags written with text after them, when
    they start a paragraph (a tag's word inside a sentence is not one)"""
    found = []
    before = ""
    for i, line in enumerate(text.splitlines(), 1):
        start = before.strip() in ("", "*") or before.rstrip().endswith("*)")
        if start and TAG_WITH_TEXT.match(line):
            found.append(i)
        before = line
    return found


# ---------------------------------------------------------------------
# Grouping the files
# ---------------------------------------------------------------------

# (group, its top directories), in the order printed; the rest is
# "other" (tiny-os's, docs/'s, ...)
GROUPS = [
    # (the rows in the order of Principia Softwarica's books, the
    # author, 2026-12-09: "maybe take the same order than the list of
    # books on the principia website": the core system, the toolchain,
    # the developer tools, the graphics, the networking, the rest; the
    # programs first, then the libraries in the same order)
    ("mini", ["kernels", "shell", "languages", "assembler", "linker",
              "generators", "editors", "builder", "version_control",
              # (the author, 2026-10-29: "let's count this new debuggers/
              # as well as profilers/ in make loc as part of the budget
              # (not in other/)")
              "debuggers", "profilers", "windows", "networking", "browsers",
              "utilities", "typesetting", "database", "machine",
              # (the author, 2026-12-24: "maybe we should change make loc
              # to count the apps and raise the budget to 10000, and then
              # t-ix to 50 000, and then m-ix to 250 000"; the games apart
              # since, in APART)
              "office", "apps",
              # the libraries, in the same group: m-ix's budget is their
              # sum (the author, 2026-12-09: "for m-ix, let's group the
              # libraries with the programs, in the listing, instead of
              # separate, and let's print their total for the mini line")
              "lib_core", "lib_executable", "lib_code", "lib_graphics",
              "lib_gui", "lib_networking", "lib_crypto", "lib_compression",
              "lib_mime", "lib_audio", "lib_playground"]),
    ("tiny", ["tiny"]),
    # u-ix, a row for each directory of micro/ (the author, 2026-12-09:
    # "let's adjust make loc to also display the u-IX loc")
    ("micro", ["micro"]),
    # (the libraries were a group of their own until 2026-12-09; the
    # author, 2026-10-09, apps/ counted with mini-office: "yes lib_gui
    # and lib_playground should also count now for make loc I think")
    # (and, 2026-10-11, lib_audio: "let's count lib_audio as part of make
    # loc; audio like graphics is pretty important for the user; it is a
    # core part of the OS experience of m-ix")
    # (and, 2026-10-29, lib_code: "we can also now count lib_code/
    # instead of in other for the libraries section")
]

# The same order for t-ix's and u-ix's rows, by their name in tiny/
# (TinyShell for tiny/TinyShell+ or tiny/TinyShell.ml) and in micro/;
# a name not here comes last
ORDER = {
    "tiny": ["TinyKernel", "user", "TinyShell", "TinyC", "TinyML",
             "TinyAssembler", "TinyLinker", "TinyArchiver", "TinyEditorScreen",
             "TinyEditorLine", "TinyBuildSystem", "TinyVCS", "TinyDebugger",
             "TinyTracer", "TinyProfiler", "TinyWindows", "TinyBrowser",
             "TinyUtilities", "TinyTroff", "TinyDatabase", "TinyCPU",
             "TinyMachine",
             "runtime", "TinyLibCore", "TinyLibSystem", "TinyLibRegex",
             "TinyLibExecutable", "TinyLibMachine", "TinyLibDraw",
             "TinyLibGUI", "TinyLibPlayground"],
    "micro": ["kernel", "compiler", "ui", "editor", "tools", "apps", "office",
              "browser", "net", "machine",
              "lib", "graphics"],
}


def rank(group, sub):
    """the place of a row in its group: GROUPS' order of the top
    directories, ORDER's in tiny/ and micro/"""
    parts = sub.split("/")
    if group in ORDER:
        name = parts[1].split(".")[0].rstrip("+") if len(parts) > 1 else ""
        names = ORDER[group]
    else:
        name, names = parts[0], dict(GROUPS).get(group, [])
    return (names.index(name) if name in names else len(names), sub)


def is_tests(d):
    """a directory of tests, by its name"""
    return d == "tests" or d.endswith("_tests") or d == "teststub"


def classify(path, verbose):
    """(group, subgroup) of a file: tests wherever they are, else by
    its top directory. The subgroup is the top directory (a program, a
    library), but in tiny/ the file itself or its directory (a program), and with
    verbose the directory under the top one (kernels/xv6/), or the tests
    directory itself."""
    parts = path.split("/")
    # languages/ and generators/ hold a program per directory
    # (languages/c/), micro/ a part of u-ix (micro/compiler/)
    top = 2 if parts[0] in ("languages", "generators", "micro") and len(parts) > 2 else 1
    prog = "/".join(parts[:top]) + "/"
    # tests/, and tiny/'s TinyC_tests/; and teststub/, the system calls
    # the tiny programs' tests run on, tiny/TinyLibSystem/'s (the author,
    # 2026-11-18: "let's skip teststub/ too; we do not count tests or
    # test infra code usually")
    tests = [i for i, d in enumerate(parts[:-1]) if is_tests(d)]
    if tests:
        if verbose:
            return "tests", "/".join(parts[:tests[0] + 1]) + "/"
        return "tests", prog
    for group, tops in GROUPS:
        if parts[0] in tops:
            if group == "tiny":
                # (a directory there is what a program has beside its file,
                # tiny/TinyKernel/: not all of them in one row named tiny/)
                # (a program's .mli in its row, tiny/TinyShell for its .ml
                # and .mli, as a directory's interfaces are in its row:
                # the author, 2026-12-06, "we should count .mli for all
                # programs then, to be fairer to the kernel". old: a row
                # tiny/*.mli of them all, the author, 2026-10-29, "let's
                # count the .mli for tiny/ but let's not display them (or
                # display just their total)")
                single = len(parts) == 2 and path.endswith((".ml", ".mli"))
                name = parts[1].rsplit(".", 1)[0] if single else parts[1]
                # (a program's .ml and its directory in one row, unless -v,
                # tiny/TinyKernel+: the author, 2026-10-29, "for tiny
                # programs that have a TinyXXX/ associated dir, maybe count
                # them in just one line"; + as * says a row with some apart)
                # (or its .mli alone, TinyLibSystem.mli, the .ml files in
                # the directory)
                if not verbose and os.path.isdir(f"tiny/{name}") and (
                        os.path.isfile(f"tiny/{name}.ml") or os.path.isfile(f"tiny/{name}.mli")):
                    return group, f"tiny/{name}+"
                if single and not verbose:
                    return group, f"tiny/{name}"
                return group, path if len(parts) == 2 else "/".join(parts[:2]) + "/"
            if verbose and len(parts) > top + 1:
                return group, "/".join(parts[:top + 1]) + "/"
            return group, prog
    return "other", parts[0] + "/" if len(parts) > 1 else "./"


def files():
    out = subprocess.run(
        ["git", "ls-files", "--cached", "--others", "--exclude-standard",
         "--", "*.ml", "*.mli", "*.mll", "*.mly", "*.c", "*.h", "*.s"],
        check=True, capture_output=True, text=True).stdout
    # (not a link: a file that several directories use is counted where it is)
    # (a tiny program's interface, tiny/TinyShell.mli, counted as any
    # other since 2026-10-28, its header comment taken off t-ix as an
    # .ml's: tiny/ has modules with real signatures now. old: not
    # counted from 137d4826, 2026-10-10, when the thirteen interfaces
    # were a header comment and the types of main and of one function)
    return [f for f in out.splitlines() if f and not os.path.islink(f)]


# the entries said on a line of their own, after a name and their sum
# (without -v): the author, 2026-10-22, "maybe sdl/ tty/ web in one
# group and opti/ ssa/ compat/ in another line"; then, the same day,
# "I like the grouping like hosts: variants: kernels: languages:, maybe
# we can have more of that": the other routes (gnu.h, the pixels in C)
# with the variants, a tiny/ group. kernels/ and languages/ take every
# entry under them, said without the directory, and those of GROUP_OF
LINES = [("hosts", ["sdl/", "tty/", "web/", "Linux's system"]),
         ("variants", ["compat/", "opti/", "ssa/", "dotnet/", "runtime/gnu.h",
                       "lib_graphics/c/"]),
         ("tiny/", ["tiny/TinyKernel/steps/", "tiny-kernel's sh.c, mltests.c",
                    "tiny/TinyEditorLine.ml", "tiny-machine's hosts",
                    "tiny/TinyLibSystem/unix/", "tiny/examples/"]),
         ("kernels/", None), ("languages/", None)]
# an entry in a group its name does not start with, and how it is said
GROUP_OF = {"the reference kernels": "kernels/",
            "editors/drscheme/, turbopascal/": "languages/"}
SHORT = {"the reference kernels": "the reference ones",
         "tiny-kernel's sh.c, mltests.c": "user/sh.c, mltests.c"}
# the directories an entry not named by its path skips, said after its
# name (the author, 2026-12-22: "so we better know what is actually
# skipped")
DIRS = {"tiny-machine's hosts": "hosts/sdl/, hosts/unix/, hosts/web/",
        "micro's hosts": "hosts/unix/, hosts/web/, jit/"}

# What is not counted in m-ix, but said at the end, each with its
# lines: alternatives and options, which ix builds and runs the same
# without. A name (its row's), why it is apart, and what a path must
# match: a directory's name anywhere in it, or a regular expression.
APART = [
    ("compat/", "kept for a reference's exact output (5c's code, 5l's layout)",
     lambda dirs, path: "compat" in dirs),
    ("opti/", "optimizations, each behind a flag",
     lambda dirs, path: "opti" in dirs),
    ("ssa/", "mini-ml's optimizations in SSA form, behind a flag",
     lambda dirs, path: "ssa" in dirs),
    # (the author, 2026-10-31: "this would allow us in make loc to skip
    # all those dotnet code by just skipping any dotnet/ directory", and
    # 2026-11-01: "dotnet/ that is spread around could be considered a
    # variants and put with the other variants (ssa/. opti/, etc.)";
    # mini-dotnet itself, languages/dotnet/, its own row below)
    ("dotnet/", "the compilers' back ends to .NET and their runtime (plan_dotnet_languages.md): mini-ml's, lib_core's, mini-cc's, mini-datalog's, mini-tiger's",
     lambda dirs, path: "dotnet" in dirs and not path.startswith("languages/dotnet/")),
    # (the author, 2026-10-10: "maybe we should also skip code under
    # web/ for make loc?")
    ("web/", "m-ix in a web page (plan_web.md): mini-qemu's host there, the kernel's requests to it",
     lambda dirs, path: "web" in dirs and not path.startswith(("micro/", "tiny/TinyMachine/"))
     or path.startswith(("machine/raspberry/jit/js/", "machine/raspberry/accel/draw/"))),
    ("kernels/steps/", "the steps mini-xv6 was built up by: each a small kernel of its own",
     lambda dirs, path: path.startswith("kernels/steps/")),
    ("the reference kernels", "by ocaml-light, gcc and GNU's as and ld (the Makefiles): their start and C library",
     lambda dirs, path: re.match(r"kernels/lib_machine/(libc\.c|pi[14]/start\.s)$", path)),
    # (the author, 2026-10-08: "ok let's not count gnu.h")
    ("runtime/gnu.h", "mini-ml's runtime by gcc over glibc (mini-ml -gas: GNU's as and ld), the other route",
     lambda dirs, path: path == "languages/ml/runtime/gnu.h"),
    ("lib_graphics/c/", "mini-9pi's pixels by Plan 9's C (PIXEL=c), to compare with the OCaml ones",
     lambda dirs, path: path.startswith("kernels/9pi/lib_graphics/c/")),
    # (the author, 2026-10-07: "those are optional and currently the
    # games are using the draw-device platform")
    # (2026-10-22: lib_graphics/'s software/, core/, geometry/ and
    # images/ were here too; every module of them is now named by
    # counted code, the decoders by the browser and the office, the
    # rasterizers by Shape_render_software, and the author: "yes the
    # decoders should count, and as we currently optimize the
    # playground, we might need more of lib_graphics to be counted")
    # (then lib_playground/platforms/software/ alone, about 100 lines,
    # until the author, 2026-10-22: "let's remove the 'software
    # platform' since it's very few LOC": counted)
    # (the author, 2026-10-08: "let's adjust make loc to not count
    # those languages too"; lib_terminal/ is what Pascal's machine
    # talks through, and nothing else's yet)
    ("languages/scheme/", "mini-scheme, the playground's Scheme (plan_scheme.md): a language that is run, not m-ix's",
     lambda dirs, path: path.startswith("languages/scheme/")),
    ("languages/pascal/", "mini-pascal, the playground's Pascal, with lib_terminal/ under it (plan_pascal.md): the same",
     lambda dirs, path: path.startswith(("languages/pascal/", "lib_terminal/"))),
    ("languages/prolog/, datalog/", "mini-prolog and mini-datalog, written here (plan_prolog.md): the same",
     lambda dirs, path: path.startswith(("languages/prolog/", "languages/datalog/"))),
    ("languages/forth/", "mini-forth, written here for its machine (threaded code): the same",
     lambda dirs, path: path.startswith("languages/forth/")),
    # (the author, 2026-10-29: "let's not count languages/dotnet/ in
    # make loc [...] only c/ and ml/ are counted really in the budget";
    # mini-tiger, its compiler, with it)
    ("languages/dotnet/, tiger/", "mini-dotnet, its compilers mini-tiger and mini-csc (plan_dotnet.md): the same",
     lambda dirs, path: path.startswith(("languages/dotnet/", "languages/tiger/"))),
    # (the author, 2026-10-08: "let's not cound drscheme and turbopascal
    # as part of make loc"; the second when it is there)
    ("editors/drscheme/, turbopascal/", "mini-drscheme and TinyTurboPascal, the playground's two programs of those languages: the same",
     lambda dirs, path: path.startswith(("editors/drscheme/", "editors/turbopascal/"))),    # (the author: "just like we don't consider
    # languages/{scheme,smalltalk,pascal} just ml and c we count")
    # (the author, 2026-10-08: "let's not count examples and apps as
    # part of make loc"; then, 2026-10-09, mini-office there: "let's
    # actually count apps/ now in make loc; an Office is also pretty
    # fundamental in an OS for a user": apps/ is mini's, examples/ apart)
    # (the author, 2026-10-29: "maybe let's not count apps/ and games/
    # either in the budget (and in the top listing)", then "and same for
    # tiny/ maybe": apps/, games/, tiny/'s apps and games and, from
    # 2026-12-24, micro's Calc, Snake and Paint were apart; then, the
    # same day: "maybe we should change make loc to count the apps and
    # raise the budget to 10000, and then t-ix to 50 000, and then m-ix
    # to 250 000; maybe it would simplify things", and so they count
    # again, games included; u-IX's are in micro/games/, so they can be
    # put apart again alone)
    # (the author, 2026-12-24, the same day again: "ok let's not count
    # games in make loc (same for tiny and mini)": m-ix's games/, t-ix's
    # TinyGames/ with tiny-kernel's glue for them, u-ix's micro/games/,
    # and since 2026-12-28 its demos/ and examples/, which are no part of
    # the system either)
    ("games", "the games of the three systems: games/, tiny/TinyGames/ with tiny-kernel's user/tetris.ml and square.ml, micro/games/, demos/ and examples/",
     lambda dirs, path: path.startswith(("games/", "tiny/TinyGames/", "micro/games/",
                                              "micro/demos/", "micro/examples/"))
     or path in ("tiny/user/tetris.ml", "tiny/user/square.ml")),
    ("examples/, lib_gui/examples/", "the small programs to try on mini-9pi, in C and ML; the playground's examples: the 7GUIs, two worlds (plan_gui.md)",
     lambda dirs, path: path.startswith(("examples/", "lib_gui/examples/"))),
    # (the author, 2026-10-09, of t-ix's 17,880 lines, 5,302 of them
    # this C: "and let's not count tiny-os/ really", "as we now have a
    # better TinyKernel with graphics, and windowing system, and so on",
    # "just like we didn't count kernels/xv6/ and other kernels")
    ("tiny/TinyKernel/steps/", "the steps before tiny-kernel on tiny-machine: v0 in assembly, t6 in C, with tiny-mkfat, its disk's (tiny-os, until v6 was removed)",
     lambda dirs, path: path.startswith("tiny/TinyKernel/steps/")),
    # (tiny/TinyKernel/examples/ was here, 2026-10-17 to 10-22, the author
    # then: "is also small (70 lines) so we can probably not count it; not
    # worth the space it takes in the final make loc output": in t-ix)
    # (TLS 1.2, Tls12, was here on 2026-10-22, the author after a server
    # that speaks no 1.3: "let's add TLS 1.2, and maybe skip it in 'make
    # loc'"; then, the same day: "it's not that big and it's required
    # for many sites so let's count it")
    # (the author, 2026-10-17: "for make loc we should not count sh.c and
    # mltests.c under TinyKernel/"; rc is t-ix's shell, TinyShell.ml)
    ("tiny-kernel's sh.c, mltests.c", "its first shell, in C, before rc (TinyShell.ml), still the console's; and the test of its ML programs' calls",
     lambda dirs, path: path in ("tiny/user/sh.c", "tiny/user/mltests.c")),
    # (the author, 2026-10-18: "skip TinyEditorLine.ml in make loc since
    # we really need just one editor, and TinyEditorScreen.ml is arguably
    # more what people expect from an editor")
    ("tiny/TinyEditorLine.ml", "tiny-editor, the line editor (tiny-kernel's ed and sam): the screen editor, emacs, is t-ix's editor",
     lambda dirs, path: path == "tiny/TinyEditorLine.ml"),
    # (the author, 2026-11-18, t-ix at 35,409 lines for a budget of
    # 30,000, of what m-ix has apart and t-ix counted: "ok let's do 3,
    # not counting the web, unix/ examples variants". Each has its own
    # row, as tiny/'s others, rather than m-ix's web/ and examples/:
    # tiny/'s make loc lists them)
    # (the author, 2026-12-20, tiny/TinyMachine/ split by host as
    # micro/machine/ is: "for make loc, for tiny-machine are we counting
    # at least one target so that we count the code for a tiny-machine
    # working on one target at least (and skip the variants for other
    # targets)": Unix's, unix/ with host/, counted; old: only its web
    # page, TinyMachineWeb, and its window, by their files' names)
    # (the author, 2026-12-21, the target that counts is the main one:
    # "make loc should count the code that is our main target, which is
    # basically mix running under a pi2, then tiny maybe running under
    # mix, and micro running under tix": m-IX's, hosts/mix/ with
    # peer/ and hosts/TinyMachineUnix, counts; Unix's, unix/, is apart)
    ("tiny-machine's hosts", "tiny-machine's front ends for other targets than m-IX's, its main one, which counts (hosts/mix/, with peer/): Unix's (hosts/unix/), its SDL window (hosts/sdl/), a web page's (hosts/web/)",
     lambda dirs, path: path.startswith("tiny/TinyMachine/") and any(d in dirs for d in ("sdl", "unix", "web"))),
    # (the author, 2026-12-20, D2 of plan_nested_emulators_speed.md:
    # "if the JIT is optional and here really just for allowing to
    # quickly run t-IX under m-IX, then it will be in a separate folder
    # anyway and can be skipped for make loc")
    ("tiny-machine's JIT", "tiny-cpu's code run as arm's, an option of tiny-machine's (tiny/TinyMachine/jit/arm32/, tiny-machine-jit), to run t-IX fast under m-IX, and as JavaScript in its web page (jit/js/), with arm's instructions (lib_code/jit/Arm32_code, micro-machine's JIT's too)",
     lambda dirs, path: path.startswith(("tiny/TinyMachine/jit/", "lib_code/jit/Arm32_code."))),
    # (the author, 2026-12-21: "yes", to counting it apart as the JIT)
    ("tiny-machine's micro-cpu", "u-IX's machine run by tiny-machine for tiny-kernel's microcpu call, an option of tiny-machine's (tiny/TinyMachine/accel/), to run u-IX fast under t-IX",
     lambda dirs, path: path.startswith("tiny/TinyMachine/accel/")),
    # (the author, 2026-12-09, D3 of micro/docs/plans/
    # plan_micro_under_tiny.md: "D3: count apart")
    # (and a web page's, web/, as t-IX's TinyMachineWeb: the author,
    # 2026-12-16, "let's not count this code in make loc")
    # (the author, 2026-12-20, as for tiny-machine: "ideally we do the
    # same thing for make loc for other part of ix", one target counted
    # so that a working u-IX is: Unix's, unix/ with host/; old: all of
    # them apart)
    # (the author, 2026-12-21, the main target counts, as for
    # tiny-machine: u-IX on t-IX, tix/ with host/; Unix's, unix/, apart)
    # (the author, 2026-12-20, the same rule for m-IX: one system
    # counted, its target mini-9pi's, Plan 9; Linux's layer below
    # lib_core and lib_networking apart, as the programs' sdl/ and tty/
    # are. Their interfaces that Plan 9's share, Tcp.mli and Udp.mli,
    # count.)
    ("Linux's system", "m-ix's system layer for Linux, its other target: libc's os/linux/ and syscall/os/linux/, mini-ml's Unix (lib_core/system/Unix.ml, Plan 9's in plan9/), Tcp and Udp (lib_networking/tcp/, Plan 9's in plan9/)",
     lambda dirs, path: path.startswith(("lib_core/libc/os/linux/", "lib_core/libc/syscall/os/linux/"))
     or path in ("lib_core/system/Unix.ml", "lib_core/system/Unix.mli",
                 "lib_networking/tcp/Tcp.ml", "lib_networking/tcp/Udp.ml")),
    ("micro's hosts", "u-IX's machine and compiler on other targets than t-IX's, its main one, which counts (hosts/tix/, with peer/, the network's wire): Unix's (hosts/unix/) and a web page's (hosts/web/), with its JITs (jit/arm32/, jit/js/)",
     lambda dirs, path: path.startswith("micro/") and ("unix" in dirs or "web" in dirs or "jit" in dirs)),
    ("tiny/TinyLibSystem/unix/", "the tiny programs' system calls on Linux, their host there: as sdl/ and tty/; t-ix's are tinykernel/'s",
     lambda dirs, path: path.startswith("tiny/TinyLibSystem/unix/")),
    ("tiny/examples/", "the small programs to try on tiny-kernel, in assembly, C and ML: as m-ix's examples/",
     lambda dirs, path: path.startswith("tiny/examples/")),
    # (the author, 2026-10-09: "let's not could the sdl/ and tty/ folders
    # in make loc; they are optional as what matters is what is running
    # under mini-9pi"; last, so a program that is apart keeps its own in
    # its row)
    ("sdl/", "a program's host on Linux, a window of SDL's: what counts runs under mini-9pi",
     lambda dirs, path: "sdl" in dirs),
    ("tty/", "a program's host on Linux, a terminal: the same",
     lambda dirs, path: "tty" in dirs),
]

# The kernel that counts in m-ix is mini-9pi, with what it stands on
# (kernels/lib_machine/, and kernels/tools/, the images' tools).
# Every other system in kernels/ (mini-xv6, mini-oberon,
# mini-singularity...: the plan_system_*.md) is given a place here and
# is not m-ix's: a row each, whatever is there. (The author,
# 2026-10-07: "only 9pi and maybe xv6 (and lib) should count really";
# 2026-10-09, m-ix at 101,000 lines: "let's maybe not count xv6
# either".)
KERNELS = ["9pi", "lib_machine", "tools"]
SYSTEMS = []  # their rows, after APART's (main fills it)


def other_systems():
    """a row of APART for each directory of kernels/ that is another system"""
    rows = []
    for d in sorted(os.listdir("kernels")):
        if os.path.isdir("kernels/" + d) and d not in KERNELS and d != "steps":
            why = "another system given a place here (plan_system_%s.md): not m-ix's" % d
            # (no plan of that name)
            if d == "xv6":
                why = "mini-xv6, the other kernel: m-ix's is mini-9pi"
            rows.append(("kernels/%s/" % d, why,
                         lambda dirs, path, d=d: path.startswith("kernels/%s/" % d)))
    # (and a system's language, where it is a program of its own: the
    # author, 2026-10-07: "let's not count languages/smalltalk and
    # kernels/squeak as part of make loc")
    rows.append(("languages/smalltalk/", "mini-smalltalk, mini-squeak's language (plan_system_squeak.md): not m-ix's",
                 lambda dirs, path: path.startswith("languages/smalltalk/")))
    return rows


def apart(path):
    """the entry of APART the file is in (not a test), or None"""
    dirs = path.split("/")[:-1]
    if any(is_tests(d) for d in dirs):
        return None
    # (SYSTEMS first: APART's last entry, sdl/ and tty/, is for what no
    # other one has)
    return next((name for name, _, match in SYSTEMS + APART if match(dirs, path)), None)


# ---------------------------------------------------------------------
# The READMEs' tables (-r)
# ---------------------------------------------------------------------

# The rows of the tables in README.md and tiny/README.md that give a
# program's lines, so that the tables can be updated with one command
# (the author, 2026-11-13). Each row has its name and the beginnings of
# the paths it counts. A file is counted in the first row of its table
# that names it, so tiny-cpu's TinyMachineCPU.ml comes before
# tiny-machine's TinyMachine/. The tables count every line of a file
# but those of its header comment, as the numbers to keep small do.
#
# m-IX's first table, the system, counts the files that are not apart.
# Its second, the programs beyond the system, counts those that are,
# and mini-analyze. tiny/'s rows count what make loc puts apart too
# (the editor, the office, the games), since the tables list them, but
# not a program's host on Linux (sdl/, tty/).
README_SYSTEM = [
    ("mini-9pi", ["kernels/9pi/", "kernels/lib_machine/", "kernels/tools/"]),
    ("lib_core", ["lib_core/"]),
    ("mini-rc", ["shell/"]),
    ("mini-mk", ["builder/"]),
    ("the utilities", ["utilities/"]),
    ("mini-cc", ["languages/c/"]),
    ("mini-ml", ["languages/ml/"]),
    ("mini-asm", ["assembler/"]),
    ("mini-ld", ["linker/"]),
    ("lib_executable", ["lib_executable/"]),
    ("mini-lex, mini-yacc", ["generators/"]),
    ("mini-acid, mini-prof", ["debuggers/", "profilers/"]),
    ("mini-git...", ["version_control/"]),
    ("mini-ed", ["editors/ed/"]),
    ("mini-emacs", ["editors/emacs/"]),
    ("lib_graphics", ["lib_graphics/"]),
    ("mini-rio", ["windows/"]),
    ("lib_gui", ["lib_gui/"]),
    ("lib_networking", ["lib_networking/", "networking/"]),
    ("lib_crypto", ["lib_crypto/"]),
    ("lib_compression", ["lib_compression/"]),
    ("mini-netscape", ["browsers/"]),
    ("lib_audio", ["lib_audio/"]),
    ("lib_playground", ["lib_playground/"]),
    ("mini-chidb", ["database/"]),
    ("mini-troff, mini-man", ["typesetting/"]),
    # (first: a file goes to the first row that names it)
    ("mini-qemu", ["machine/raspberry/"]),
    ("mini-5i", ["machine/"]),
    # (in m-IX, not in the table: the paragraph under it names them)
    ("lib_code, lib_mime", ["lib_code/", "lib_mime/"]),
]
README_BEYOND = [
    ("mini-office", ["office/"]),
    ("mini-pim", ["apps/pim/"]),
    ("mini-files, mini-page...", ["apps/"]),
    ("the games", ["games/"]),
    ("the other languages", ["languages/"]),
    ("mini-analyze", ["analyzers/"]),
    ("the other kernels", ["kernels/"]),
]
README_TINY = [
    ("tiny-cpu", ["tiny/TinyCPU.", "tiny/TinyMachine/TinyMachineCPU."]),
    ("tiny-machine", ["tiny/TinyMachine/"]),
    ("tiny-kernel", ["tiny/TinyKernel/TinyKernel.", "tiny/TinyKernel/machine/",
                     "tiny/TinyKernel/processes/", "tiny/TinyKernel/files/",
                     "tiny/TinyKernel/devices/"]),
    ("tiny-shell", ["tiny/TinyShell."]),
    ("tiny-editor", ["tiny/TinyEditorLine."]),
    ("tiny-build", ["tiny/TinyBuildSystem."]),
    ("tiny-db", ["tiny/TinyDatabase."]),
    ("tiny-vcs", ["tiny/TinyVCS."]),
    ("tiny-prof", ["tiny/TinyProfiler."]),
    ("tiny-cc", ["tiny/TinyC/"]),
    ("tiny-ml", ["tiny/TinyML/"]),
    ("tiny-as, tiny-lk", ["tiny/TinyAssembler.", "tiny/TinyLinker."]),
    ("tiny-windows", ["tiny/TinyWindows."]),
    ("tiny-playground", ["tiny/TinyLibPlayground."]),
    ("tiny-gui", ["tiny/TinyLibGUI."]),
    ("tiny-tetris", ["tiny/TinyGames/TinyGameTetris."]),
    ("tiny-orrery", ["tiny/TinyAppOrrery."]),
    ("tiny-calculator", ["tiny/TinyAppCalculator."]),
    ("tiny-temperature", ["tiny/TinyAppTemperature."]),
    ("tiny-office", ["tiny/TinyOffice/"]),
    ("tiny-troff", ["tiny/TinyTroff."]),
    ("tiny-browser", ["tiny/TinyBrowser/"]),
    # (not a program: tiny/README.md says their sum)
    ("the libraries", ["tiny/TinyLibCore/", "tiny/TinyLibSystem/",
                       "tiny/TinyLibMachine.", "tiny/TinyLibExecutable.",
                       "tiny/TinyLibRegex.",
                       "tiny/TinyLibDraw."]),
    ("the runtimes", ["tiny/runtime/"]),
]
# README.md's t-IX table: each of its rows is the sum of rows above
README_TIX = [
    ("the machine", ["tiny-cpu", "tiny-machine"]),
    ("the kernel", ["tiny-kernel"]),
    ("the tools", ["tiny-shell", "tiny-editor", "tiny-build", "tiny-db",
                   "tiny-vcs", "tiny-prof"]),
    ("the toolchain", ["tiny-cc", "tiny-ml", "tiny-as, tiny-lk"]),
    ("the window system", ["tiny-windows", "tiny-tetris", "tiny-orrery",
                           "tiny-calculator", "tiny-temperature",
                           "tiny-office", "tiny-troff", "tiny-browser"]),
    ("the libraries", ["tiny-playground", "tiny-gui", "the libraries",
                       "the runtimes"]),
]


def readme_tables():
    """-r: the lines of each row of the READMEs' tables, without the
    header comments and then with them"""
    sums = {t: defaultdict(lambda: [0, 0]) for t in ("system", "beyond", "tiny")}
    for path in files():
        try:
            with open(path, encoding="utf-8", errors="replace") as f:
                text = unmarked(f.read())
        except FileNotFoundError:  # deleted, not yet staged
            continue
        if classify(path, False)[0] == "tests":
            continue
        where = apart(path)
        if path.startswith("tiny/"):
            if where in ("sdl/", "tty/"):
                continue
            table, rows = "tiny", README_TINY
        # (office/ and apps/ count in m-ix's budget, but their rows are in the second table)
        elif where or path.startswith(("analyzers/", "office/", "apps/")):
            table, rows = "beyond", README_BEYOND
        else:
            table, rows = "system", README_SYSTEM
        name = next((n for n, starts in rows if path.startswith(tuple(starts))), None)
        if name is None:
            continue
        lines = text.count("\n") + (1 if text and not text.endswith("\n") else 0)
        h = header(path, text)
        taught = text.count("\n", h[0], h[1]) + 1 if h else 0
        sums[table][name][0] += lines - taught - rules(text, h)
        sums[table][name][1] += lines

    def table(title, rows, numbers):
        print(title)
        for name in rows:
            without, all_ = numbers(name)
            print(f"{without:>7,} {all_:>8,}  {name}")
        print(f"{sum(numbers(n)[0] for n in rows):>7,} "
              f"{sum(numbers(n)[1] for n in rows):>8,}  (the table's total)")
        print()

    print("  lines  with the header comments")
    print()
    table("README.md, m-IX:", [n for n, _ in README_SYSTEM],
          lambda n: sums["system"][n])
    table("README.md, the programs beyond the system:",
          [n for n, _ in README_BEYOND], lambda n: sums["beyond"][n])
    table("README.md, t-IX:", [n for n, _ in README_TIX],
          lambda n: [sum(sums["tiny"][p][i] for p in dict(README_TIX)[n])
                     for i in (0, 1)])
    table("tiny/README.md, the programs:", [n for n, _ in README_TINY],
          lambda n: sums["tiny"][n])


# ---------------------------------------------------------------------
# Printing
# ---------------------------------------------------------------------

FIELDS = ["files", "ocaml", "c", "asm", "code", "comment", "blank", "lines"]
# the lines first, right beside the name they count, the rest after it
REST = [f for f in FIELDS if f != "lines"]
# 83 columns: the lines (7), 2 spaces, the name, then each cell a
# space wider than its title or its numbers ("161,374", m-ix's ocaml),
# whichever is the longer
WIDTH = 25  # of the name column: "  tiny/TinyBuildSystem.ml" with -v
CELL = {"files": 6, "ocaml": 8, "c": 7, "asm": 6, "code": 8,
        "comment": 7, "blank": 7}
TITLE = {"comment": "comm."}
# a file's language, and its kind for the last table
LANGUAGE = {"ml": "ocaml", "mli": "ocaml", "mll": "ocaml", "mly": "ocaml",
            "c": "c", "h": "c", "s": "asm"}
KINDS = [".ml", ".mli", ".mll .mly", ".c", ".h", ".s"]
KIND = {"ml": ".ml", "mli": ".mli", "mll": ".mll .mly", "mly": ".mll .mly",
        "c": ".c", "h": ".h", "s": ".s"}


def row(name, s, indent=0):
    cells = "".join(f"{s[f]:>{CELL[f]},}" for f in REST)
    print(f"{s['lines']:>7,}  {' ' * indent}{name:<{WIDTH - indent}}{cells}")


def main():
    verbose = "-v" in sys.argv[1:]
    stats = defaultdict(lambda: defaultdict(lambda: defaultdict(int)))
    kinds = defaultdict(lambda: defaultdict(int))
    mix = defaultdict(int)  # m-ix: the mini programs and the libraries
    extra = defaultdict(lambda: defaultdict(int))  # APART's and SYSTEMS'
    starred = set()  # the rows with files in extra: a * after their name
    SYSTEMS.extend(other_systems())
    if "-r" in sys.argv[1:]:
        readme_tables()
        return
    # the header comments (header, above), in lines: m-ix's and t-ix's,
    # and of m-ix's the lines under each tag
    taught = defaultdict(int)
    themes = defaultdict(int)
    paragraphs = defaultdict(int)
    headers = defaultdict(int)  # how many files have one
    ruled = defaultdict(int)  # the banners' rule lines (rules, above)
    for path in files():
        try:
            with open(path, encoding="utf-8", errors="replace") as f:
                text = unmarked(f.read())
        except FileNotFoundError:  # deleted, not yet staged
            continue
        ext = path.rsplit(".", 1)[1]
        if LANGUAGE[ext] == "ocaml":
            code, comment, blank = count(text, ext == "mly")
        else:
            code, comment, blank = count_c(text)
        if LANGUAGE[ext] == "ocaml":
            for n in misplaced(text):
                print(f"{path}:{n}: the tag on a line of its own, its text "
                      "on the next (docs/tags.md)", file=sys.stderr)
        group, sub = classify(path, verbose)
        # (every row without the header comments, which teach: the author,
        # 2026-12-06, "we want to give a fair number for the LOC in t-ix
        # and m-ix but we don't want to penalize ourself and prevent us
        # from adding additional cs-history, twist, dropped, and extra
        # info"; a header is comment lines, taken off them too, and
        # counted apart, in taught. old: the rows with them, the two
        # numbers to keep small without them, at the end)
        h = header(path, text)
        th = text.count("\n", h[0], h[1]) + 1 if h else 0
        rl = rules(text, h) if LANGUAGE[ext] == "ocaml" else 0
        comment -= th + rl
        if apart(path):
            # only in its own row, at the end
            s = extra[apart(path)]
            s["taught"] += th + rl
            s["files"] += 1
            s[LANGUAGE[ext]] += code + comment + blank
            s["code"] += code
            s["comment"] += comment
            s["blank"] += blank
            s["lines"] += code + comment + blank
            # u-ix's games, demos and examples apart, for -u (the games
            # row has the three systems' together)
            if path.startswith(("micro/games/", "micro/demos/",
                                "micro/examples/")):
                extra["micro's games"]["lines"] += code + comment + blank
            starred.add((group, sub))
            continue
        if group in ("mini", "tiny", "micro"):
            ruled["mix" if group == "mini" else group] += rl
        if h and group in ("mini", "tiny", "micro"):
            which = "mix" if group == "mini" else group
            taught[which] += th
            headers[which] += 1
            if which == "mix":
                lines, times = tagged(text[h[0]:h[1]])
                for t in lines:
                    themes[t] += lines[t]
                    paragraphs[t] += times[t]
        # a row's, and (the tests apart) its kind's
        also = []
        if group != "tests":
            also.append(kinds[KIND[ext]])
        if group == "mini":
            also.append(mix)
        for s in [stats[group][sub]] + also:
            s["files"] += 1
            s[LANGUAGE[ext]] += code + comment + blank
            s["code"] += code
            s["comment"] += comment
            s["blank"] += blank
            s["lines"] += code + comment + blank

    if "-l" in sys.argv[1:]:
        # docs/loc.md's: the date, the commit, m-ix, what is apart (compat/,
        # opti/ and ssa/, then the kernel's: the steps, the reference
        # build and the pixels in C, as one number; not the software
        # platform, nor the other systems of kernels/, SYSTEMS), t-ix,
        # u-ix (since 2026-12-09).
        # old: APART[2:5], which since web/ came (2026-10-10) was web/,
        # the steps and the reference build, not the pixels in C
        KERNEL_APART = ["kernels/steps/", "the reference kernels", "lib_graphics/c/"]
        def git(*args):
            return subprocess.run(["git", *args], check=True, capture_output=True, text=True).stdout.strip()
        # (what is apart with its header comments, as the log always had it)
        def whole(*names):
            return sum(extra[n]["lines"] + extra[n]["taught"] for n in names)
        tiny = sum(s["lines"] for s in stats.get("tiny", {}).values())
        micro = sum(s["lines"] for s in stats.get("micro", {}).values())
        print(f"| {git('log', '-1', '--format=%ad', '--date=short')} | `{git('log', '-1', '--format=%h')}` "
              f"| {mix['lines']:,} | {whole('compat/'):,} | {whole('opti/', 'ssa/'):,} "
              f"| {whole(*KERNEL_APART):,} | {tiny:,} | {micro:,} | |")
        return

    def total(subs):
        t = defaultdict(int)
        for s in subs:
            for f in FIELDS:
                t[f] += s[f]
        return t

    print(f"{'lines':>7}  {'':<{WIDTH}}"
          + "".join(f"{TITLE.get(f, f):>{CELL[f]}}" for f in REST))
    if "-t" in sys.argv[1:]:
        # t-ix alone: the same rows and numbers as below, tiny/'s only
        subs = stats.get("tiny", {})
        tiny = total(subs.values())
        row("t-ix: tiny", tiny)
        for sub in sorted(subs, key=lambda k: rank("tiny", k)):
            row(sub + ("*" if ("tiny", sub) in starred else ""), subs[sub], 2)
        print()
        print(f"{tiny['lines'] + taught['tiny'] + ruled['tiny']:>7,}  t-ix with its "
              f"{headers['tiny']:,} header comments ({taught['tiny']:,} lines) "
              f"and {ruled['tiny']:,} banner rules")
        print()
        print("not counted above, * a row with some (ix is the same without them):")
        for name in dict(LINES)["tiny/"]:
            if name in extra:
                row(name, extra[name], 2)
                if name in DIRS:
                    print(f"{'':>13}({DIRS[name]} of tiny/TinyMachine/)")
        return
    if "-u" in sys.argv[1:]:
        # u-ix alone: the same rows and numbers as below, micro/'s only
        subs = stats.get("micro", {})
        micro = total(subs.values())
        row("u-ix: micro", micro)
        # a * after a row with files not counted, as t-ix's (the author,
        # 2026-12-24: "maybe we should add the * suffix as we do not
        # count everything in it?")
        for sub in sorted(subs, key=lambda k: rank("micro", k)):
            row(sub + ("*" if ("micro", sub) in starred else ""), subs[sub], 2)
        print()
        print(f"{micro['lines'] + taught['micro'] + ruled['micro']:>7,}  u-ix with its "
              f"{headers['micro']:,} header comments ({taught['micro']:,} lines) "
              f"and {ruled['micro']:,} banner rules")
        print()
        print("not counted above, * a row with some:")
        tests = total(t for sub, t in stats.get("tests", {}).items()
                      if sub.startswith("micro/"))
        print(f"{tests['lines']:>7,}  its tests, not counted")
        hosts = extra.get("micro's hosts")
        if hosts:
            dirs = DIRS["micro's hosts"]
            print(f"{hosts['lines']:>7,}  its front ends for other targets than t-IX's "
                  f"({dirs}), not counted")
        # (the author, 2026-12-24: "in make loc for micro, in the not
        # counted above, we should also mention that games/ is not
        # counted")
        games = extra.get("micro's games")
        if games:
            print(f"{games['lines']:>7,}  its games, demos and examples (games/, "
                  "demos/, examples/), not counted")
        return
    order = [g for g, _ in GROUPS] + ["tests", "other"]
    first = True
    for group in order:
        subs = stats.get(group, {})
        if not subs:
            continue
        if not first:
            print()
        first = False
        row(group, total(subs.values()))
        # the tests: their total alone, unless -v
        if group == "tests" and not verbose:
            continue
        # in the order of the books (GROUPS, ORDER), not alphabetical
        for sub in sorted(subs, key=lambda k: rank(group, k)):
            row(sub + ("*" if (group, sub) in starred else ""), subs[sub], 2)
    print()
    row("total", total(s for g in stats.values() for s in g.values()))
    row("total without tests",
        total(s for g, subs in stats.items() if g != "tests"
              for s in subs.values()))
    # the same lines, by kind of file
    print()
    for kind in KINDS:
        if kind in kinds:
            row(kind, kinds[kind], 2)
    # the numbers to keep small
    print()
    tiny = total(stats.get("tiny", {}).values())
    micro = total(stats.get("micro", {}).values())
    row("m-ix: mini", mix)
    row("t-ix: tiny", tiny)
    row("u-ix: micro", micro)
    # those three are the numbers to keep small (m-ix's and t-ix's are
    # docs/loc.md's); and with their header comments, which teach
    # (docs/tags.md)
    print()
    print("with the header comments (the idea, the history, the references: docs/tags.md):")
    print(f"{mix['lines'] + taught['mix']:>7,}  m-ix, plus {taught['mix']:,} lines in {headers['mix']:,} header comments")
    print(f"{tiny['lines'] + taught['tiny']:>7,}  t-ix, plus {taught['tiny']:,} lines in {headers['tiny']:,}")
    print(f"{micro['lines'] + taught['micro']:>7,}  u-ix, plus {taught['micro']:,} lines in {headers['micro']:,}")
    print(f"and the banners' rule lines, not counted either: m-ix {ruled['mix']:,}, "
          f"t-ix {ruled['tiny']:,}, u-ix {ruled['micro']:,}")
    if themes:
        # a tag's lines, and in parentheses its paragraphs
        said = [f"{t} {themes[t]:,} ({paragraphs[t]})" for t in TAGS if themes[t]]
        line = f"m-ix's under a tag, {sum(paragraphs.values())} paragraphs, {sum(themes.values()):,} lines:"
        for item in said:
            if len(line) + 2 + len(item) > 69:
                print(f"{'':>9}{line}")
                line = " "
            line += " " + item + ("," if item != said[-1] else "")
        print(f"{'':>9}{line}")
    # not in m-ix's lines: what ix runs the same without, and why
    print()
    print("not counted above, * a row with some (alternatives and options: ix is the same without them):")
    there = [(name, why) for name, why, _ in APART + SYSTEMS if name in extra]
    if "-v" in sys.argv[1:]:
        for name, why in there:
            row(name, extra[name], 2)
            print(f"{'':>11}{why}")
        row("all of them", total(extra.values()), 2)
    else:
        # one row, then each entry's lines (-v: a row each, with why): those
        # of LINES' on lines of their own, the group said once, with its sum
        row("all of them", total(extra.values()), 2)
        groups = {"": []}
        groups.update((g, []) for g, _ in LINES)
        sums = dict.fromkeys(groups, 0)
        # (a LINES group's in its order)
        place = {n: i for _, names in LINES for i, n in enumerate(names or [])}
        for name, _ in sorted(there, key=lambda e: place.get(e[0], 0)):
            group = GROUP_OF.get(name) or next(
                (g for g, names in LINES if (name in names if names else name.startswith(g))), "")
            short = SHORT.get(name) or (name[len(group):] if name.startswith(group) else name)
            if name in DIRS:
                short += f" ({DIRS[name]})"
            groups[group].append(f"{short} {extra[name]['lines']:,}")
            sums[group] += extra[name]["lines"]
        for group, items in groups.items():
            line = f"{group} {sums[group]:,}:" if group else ""
            for i, item in enumerate(items):
                item += ";" if i < len(items) - 1 else ""
                if line and len(line) + 1 + len(item) > 69:
                    print(f"{'':>11}{line}")
                    line = "  " if group else ""
                line = (line + " " + item) if line.strip() else line + item
            if line.strip():
                print(f"{'':>11}{line}")


if __name__ == "__main__":
    main()
