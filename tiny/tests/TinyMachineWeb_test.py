#!/usr/bin/env python3
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# tiny-machine's page (tiny/TinyMachine/hosts/web/TinyMachineWeb.ml, plan_web.md stage 0) in
# a browser without a screen: Chrome, driven by its debugging protocol.
# The page's directory is built (./tiny-machine -web), served, opened;
# then keys are typed and the mouse moved as a person would:
#
# - ls typed (ls / on tiny-kernel): the root's names (bin, dev, and src,
#   the second disk's);
# - ping and get hello.txt typed (the page is the other end of the
#   machine's wire): the answers on the console;
# - www OCaml typed (Wikipedia's article, asked by the page; www/'s
#   kept copy if not), the page's button clicked while it loads: the
#   screen white with the page, a packet lost and the page whole all
#   the same, the space scrolling it, q back to the shell;
# - windows typed, then windows.events' first gestures (the right
#   button's menu, New, a rectangle swept, ls typed in the window): the
#   canvas is no longer black, and what it shows is saved (-o png);
# - the status line's speed is printed.
#
# The screen is not compared with a recorded one: the page's time is
# the browser's clock, not the machine's instructions, so two runs do
# not type at the same instruction (the recorded sessions, by
# tiny-machine -events, do; under node too: plan_web.md).
#
# With -kernel t6, that kernel (a step before tiny-kernel) and its disk instead: the
# prompt, and ls typed; it has no screen.
#
# With -desktop, the page types desktop itself (typed=desktop in the
# address), as the website's does: the desktop is drawn with no key
# touched, and ls typed in its first window changes the screen.
#
# With -url, a page already served (the website's: docs/t-ix.html, or
# https://aryx.github.io/IX/t-ix.html), nothing built; -kernel then
# says which kernel that page boots. The website's page starts the
# desktop: -desktop goes with it, or ?kernel=tiny-kernel in its address.
#
# Usage: TinyMachineWeb_test.py [-kernel t6 | -desktop] [-url page] [-o screen.png] [-chrome program]
# Needs: google-chrome or chromium, python3's websockets; not in make
# test (a browser, and a minute). On macOS, Homebrew's python3 takes
# websockets in a virtual environment only (python3 -m venv v;
# v/bin/pip install websockets; v/bin/python this file), and Chrome is
# -chrome "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome".

import asyncio, base64, functools, http.server, json, os, shutil, socket, subprocess, sys, tempfile, threading, time, urllib.request
import websockets

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../..")
args = sys.argv[1:]
png = args[args.index("-o") + 1] if "-o" in args else None
kernel = args[args.index("-kernel") + 1] if "-kernel" in args else "tiny-kernel"
desktop = "-desktop" in args
url = args[args.index("-url") + 1] if "-url" in args else None
chrome = args[args.index("-chrome") + 1] if "-chrome" in args else shutil.which("google-chrome") or shutil.which("chromium")
if not chrome:
    sys.exit("TinyMachineWeb_test: no google-chrome or chromium")

def free_port():
    s = socket.socket(); s.bind(("127.0.0.1", 0)); p = s.getsockname()[1]; s.close(); return p

class Page:
    def __init__(self, ws): self.ws = ws; self.n = 0
    async def send(self, method, **params):
        self.n += 1
        await self.ws.send(json.dumps({"id": self.n, "method": method, "params": params}))
        while True:
            m = json.loads(await self.ws.recv())
            if m.get("id") == self.n:
                if "error" in m: raise Exception(f"{method}: {m['error']}")
                return m["result"]
    async def js(self, expr):
        r = await self.send("Runtime.evaluate", expression=expr, returnByValue=True)
        return r["result"].get("value")
    async def type(self, text):
        for ch in text:
            key = "Enter" if ch == "\n" else ch
            await self.send("Input.dispatchKeyEvent", type="keyDown", key=key)
            await self.send("Input.dispatchKeyEvent", type="keyUp", key=key)
            await asyncio.sleep(0.03)
    # the machine's buttons (1 left, 2 middle, 4 right) at a place of the
    # canvas; the protocol's are the browser's (1 left, 2 right, 4 middle)
    # (scrolled to first: a click below the browser's window reaches nothing)
    async def mouse(self, x, y, buttons):
        await self.js("document.getElementById('screen').scrollIntoView({block: 'nearest'})")
        box = await self.js("(r => [r.left, r.top])(document.getElementById('screen').getBoundingClientRect())")
        b = (buttons & 1) | (2 if buttons & 4 else 0) | (4 if buttons & 2 else 0)
        name = lambda b: "left" if b & 1 else "right" if b & 2 else "middle" if b & 4 else "none"
        was = getattr(self, "buttons", 0); self.buttons = b
        # a button going down or up is a press or a release, as a person's
        kind = "mousePressed" if b & ~was else "mouseReleased" if was & ~b else "mouseMoved"
        change = (b & ~was) or (was & ~b)
        await self.send("Input.dispatchMouseEvent", type=kind, x=box[0] + x, y=box[1] + y, buttons=b, button=name(change if change else b), clickCount=1 if change else 0)
        await asyncio.sleep(0.25)
    async def wait(self, what, expr, seconds=30):
        end = time.time() + seconds
        while time.time() < end:
            if await self.js(expr): return
            await asyncio.sleep(0.2)
        raise Exception(f"not seen in {seconds} s: {what}; status: {await self.js(STATUS)}; console: {await self.js(CONSOLE)!r}")

STATUS = "document.getElementById('status').textContent"
WIRE = "document.getElementById('wirelog').textContent"
CONSOLE = "document.getElementById('console').textContent"
# the canvas's pixels that are not black
LIT = """(c => { const d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data; let n = 0;
  for (let i = 0; i < d.length; i += 4) if (d[i] | d[i+1] | d[i+2]) n++; return n; })(document.getElementById('screen'))"""

async def session(port, debug):
    for _ in range(100):
        try:
            tabs = json.load(urllib.request.urlopen(f"http://127.0.0.1:{debug}/json"))
            tab = next(t for t in tabs if t["type"] == "page"); break
        except Exception: await asyncio.sleep(0.1)
    else: raise Exception("the browser's debugging port does not answer")
    async with websockets.connect(tab["webSocketDebuggerUrl"], max_size=None) as ws:
        p = Page(ws)
        await p.send("Page.navigate", url=url or f"http://127.0.0.1:{port}/" + ("?image=boot.img&disk=disk.img&disk2=src.img" + ("&typed=desktop" if desktop else "") if kernel == "tiny-kernel" else "?image=kernel.img&disk=fs.img&rate=8"))
        await p.wait("the shell's prompt", f"{CONSOLE}.includes('$ ')")
        print("ok the kernel boots: the shell's prompt on the console")
        if desktop:
            await p.wait("the desktop, with nothing typed", f"{LIT} > 100000")
            assert "$ desktop\n" in await p.js(CONSOLE), "the page's line is not shown at the prompt"
            await asyncio.sleep(4)
            before = await p.js(LIT)
            await p.mouse(300, 200, 0); await p.mouse(300, 200, 1); await p.mouse(300, 200, 0)
            assert await p.js("document.activeElement.id") == "screen", "a click does not give the screen the keys"
            await p.type("ls /\n")
            await asyncio.sleep(4)
            assert "ls /" not in await p.js(CONSOLE), "the screen's keys are shown on the console"
            after = await p.js(LIT)
            if png:
                data = await p.js("document.getElementById('screen').toDataURL('image/png')")
                open(png, "wb").write(base64.b64decode(data.split(",")[1]))
                shot = await p.send("Page.captureScreenshot", format="png", captureBeyondViewport=True)
                open(png.replace(".png", "-page.png"), "wb").write(base64.b64decode(shot["data"]))
            assert after != before, f"ls typed in the first window changes no pixel ({before} lit)"
            print("ok the desktop starts by itself, and ls typed in its first window")
            print("   status:", await p.js(STATUS)); return
        # as a person does first: the mouse over the black screen, a click
        # in it; what is typed is the console's all the same
        await p.mouse(320, 240, 0); await p.mouse(320, 240, 1); await p.mouse(320, 240, 0)
        # (tiny-kernel's shell starts in /usr/glenda, on the disk: ls /,
        # its src the second disk's)
        ls = "ls /" if kernel == "tiny-kernel" else "ls"
        await p.type(ls)
        await asyncio.sleep(0.5)
        shown = await p.js(CONSOLE)
        assert shown.rstrip("\xa0").endswith("$ " + ls), f"the keys typed are not shown before Enter: {shown[-20:]!r}"
        assert await p.js("document.getElementById('cursor') !== null"), "no cursor on the console"
        await p.type("\n")
        await p.wait("ls's answer", f"{CONSOLE}.includes('{'src' if kernel == 'tiny-kernel' else 'cat'}')")
        assert "$ " + ls + "\n" in await p.js(CONSOLE), "the line typed is not echoed on the console"
        print("ok ls typed: the line echoed, the root's names (tiny-kernel: src, the second disk)")
        if kernel != "tiny-kernel":
            print("   status:", await p.js(STATUS)); return
        assert await p.js(LIT) == 0, "the screen is not black before a program draws"
        # the network: the page is the wire's other end (TinyMachinePeer)
        await p.type("ping\n")
        await p.wait("ping's answers", f"{CONSOLE}.split('answer from 10.0.0.1').length > 3")
        assert "echo" in await p.js(WIRE), f"the wire's lines have no echo: {await p.js(WIRE)!r}"
        print("ok ping: three answers from the page's end of the wire, its packets said under it")
        await p.type("get hello.txt\n")
        await p.wait("get's text", f"{CONSOLE}.includes('from the other end of the wire.')")
        await p.type("get nothing\n")
        await p.wait("get's refusal", f"{CONSOLE}.includes('get: no nothing')")
        print("ok get: a file of www/ over IL, and one that is not there")
        # the browser: the page asks Wikipedia for the article, and www
        # draws it on a white screen, a packet of it lost on the way (the
        # page's button); the space scrolls it, q quits
        prompts = (await p.js(CONSOLE)).count("$ ")
        start = time.time()
        await p.type("www OCaml\n")
        await p.js("document.getElementById('lose').click()")
        await p.wait("the packet lost", "document.getElementById('lose').textContent.includes('1 lost')", 60)
        if png:
            # the whole page while the article comes: the wire, its dots, its lines
            shot = await p.send("Page.captureScreenshot", format="png", captureBeyondViewport=True)
            open(png.replace(".png", "-page.png"), "wb").write(base64.b64decode(shot["data"]))
        await p.wait("www's page", f"{LIT} > 250000", 60)
        await asyncio.sleep(30)
        if png:
            data = await p.js("document.getElementById('screen').toDataURL('image/png')")
            open(png.replace(".png", "-www.png"), "wb").write(base64.b64decode(data.split(",")[1]))
        top = await p.js("document.getElementById('screen').toDataURL('image/png')")
        await p.type(" ")
        await asyncio.sleep(3)
        assert await p.js("document.getElementById('screen').toDataURL('image/png')") != top, "the space does not scroll www's page"
        await p.type("q")
        await p.wait("the prompt after www", f"{CONSOLE}.split('$ ').length > {prompts + 1}")
        print(f"ok www OCaml: the article drawn, a packet lost and sent again, scrolled by the space, q back to the shell ({time.time() - start:.0f} s)")
        await p.type("windows\n")
        await p.wait("tiny-windows' screen", f"{LIT} > 100000")
        # windows.events' first gestures: the menu by the right button,
        # New, a rectangle swept by the left one, ls typed in its shell
        for x, y, b in [(300, 200, 0), (300, 200, 4), (310, 208, 4), (310, 208, 0), (40, 40, 0), (40, 40, 1), (200, 150, 1), (360, 260, 1), (360, 260, 0)]:
            await p.mouse(x, y, b)
        await asyncio.sleep(3)
        before = await p.js(LIT)
        await p.type("ls\n")
        await asyncio.sleep(6)
        after = await p.js(LIT)
        assert after != before, f"ls typed in the window changes no pixel ({before} lit)"
        print(f"ok tiny-windows: a window swept, ls typed in it (pixels not black: {before}, then {after})")
        print("   status:", await p.js(STATUS))
        if png:
            data = await p.js("document.getElementById('screen').toDataURL('image/png')")
            open(png, "wb").write(base64.b64decode(data.split(",")[1]))
            print("   screen:", png)

def main():
    web = tempfile.mkdtemp()
    profile = tempfile.mkdtemp()
    browser = None
    try:
        if not url: subprocess.run([os.path.join(ROOT, "tiny-machine"), "-web", web, kernel], check=True, stderr=subprocess.DEVNULL)
        class Quiet(http.server.SimpleHTTPRequestHandler):
            def log_message(self, *a): pass
        handler = functools.partial(Quiet, directory=web)
        server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        debug = free_port()
        browser = subprocess.Popen([chrome, "--headless=new", "--no-sandbox", "--disable-gpu", f"--remote-debugging-port={debug}", "--remote-allow-origins=*",
                                    f"--user-data-dir={profile}", "--window-size=800,900", "about:blank"],
                                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        asyncio.run(session(server.server_address[1], debug))
    except Exception as e:
        print("FAIL", e); return 1
    finally:
        if browser: browser.terminate(); browser.wait()
        shutil.rmtree(web, ignore_errors=True); shutil.rmtree(profile, ignore_errors=True)
    return 0

sys.exit(main())
