#!/usr/bin/env python3
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# micro-machine's page (micro/machine/hosts/web/MicroMachineWeb.ml) in a
# browser without a screen: Chrome, driven by its debugging protocol,
# as tiny/tests/TinyMachineWeb_test.py drives t-IX's. The page's
# directory is built (./micro-machine -web dir u-ix), served, opened;
# then the mouse and the keys are used as a person would:
#
# - the booted u-IX resumed: the screen drawn, the Launcher and the Log,
#   after the status line counted state.gz's bytes as they came;
# - 1 + 2 in the Launcher, run by the middle button: - : int = 3 in the
#   Log, which the console says too;
# - Utils.forever () run, then stopped by control and c: the exception
#   Trap.Interrupted in the console;
# - phrases typed on an empty line of the Launcher (a left click there),
#   then run by the middle button, for the network, whose other end is
#   the page: NetUtils.ping "10.0.0.1" and "10.0.0.9" (alive, no answer),
#   NetUtils.get "example.com/hello.txt" (www/'s kept copy, over u-IX's
#   TCP), Web.www "example.com" (a page in a new pane: the screen
#   changes; its link [2] clicked, read in the same pane, then its
#   toolbar's Web.back), and, unless -offline, Web.wp "OCaml" (its pane at once,
#   saying it fetches, then reads, then Wikipedia's article in it,
#   fetched by the browser);
# - Music.view, played by a space: the seconds of sound given to Web
#   Audio, about the seconds waited;
# - a file written, there again when the page is loaded again (the
#   disk kept by the browser), gone after ?reset=1;
# - the status line's speed is printed.
#
# The screen is not compared with a recorded one: the page's time is
# the browser's clock, not the machine's instructions (micro/tests/
# screen.sh records u-IX's screens, by micro-machine -events).
#
# With -url, a page already served (https://aryx.github.io/IX/u-ix.html),
# nothing built. -o png: the screen at the end.
#
# Usage: MicroMachineWeb_test.py [-offline] [-url page] [-o screen.png] [-chrome program]
# Needs: google-chrome or chromium, python3's websockets; not in make
# test (a browser, and a minute). On macOS, as TinyMachineWeb_test.py
# says: websockets in a virtual environment (python3 -m venv v;
# v/bin/pip install websockets; v/bin/python this file), and Chrome
# found in /Applications.

import asyncio, base64, functools, http.server, json, os, shutil, socket, subprocess, sys, tempfile, threading, time, urllib.request
import websockets

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../..")
MAC_CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
args = sys.argv[1:]
png = args[args.index("-o") + 1] if "-o" in args else None
url = args[args.index("-url") + 1] if "-url" in args else None
offline = "-offline" in args
chrome = (args[args.index("-chrome") + 1] if "-chrome" in args else
          shutil.which("google-chrome") or shutil.which("chromium") or
          (MAC_CHROME if os.path.exists(MAC_CHROME) else None))
if not chrome:
    sys.exit("MicroMachineWeb_test: no google-chrome or chromium")

STATUS = "document.getElementById('status').textContent"
CONSOLE = "document.getElementById('console').textContent"
SCREEN = "document.getElementById('screen').toDataURL('image/png')"
# the canvas's pixels that are not black
LIT = """(c => { const d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data; let n = 0;
  for (let i = 0; i < d.length; i += 4) if (d[i] | d[i+1] | d[i+2]) n++; return n; })(document.getElementById('screen'))"""
# the pixels of a pane's title bar, light blue, in a strip 10 high at
# y across the screen's left, where panes open beside the Launcher and the
# Log: the first at the top, the next under it from y 384
TITLE = (182, 218, 255)
def titled(y):
    r, g, b = TITLE
    return f"""(c => {{ const d = c.getContext('2d').getImageData(0, {y}, 680, 10).data; let n = 0;
  for (let i = 0; i < d.length; i += 4) if (d[i] == {r} && d[i+1] == {g} && d[i+2] == {b}) n++; return n; }})(document.getElementById('screen'))"""
# the dark pixels, a text's, in the screen's left from y, h high
def inked(y, h):
    return f"""(c => {{ const d = c.getContext('2d').getImageData(0, {y}, 680, {h}).data; let n = 0;
  for (let i = 0; i < d.length; i += 4) if (d[i] < 64 && d[i+1] < 64 && d[i+2] < 64) n++; return n; }})(document.getElementById('screen'))"""

# The Launcher's lines, 16 pixels each from y = 36 (its first, under its
# title), at the screen's right (x from 683): 1 + 2 its third. A click
# under its text is at the text's end, its last line: where a phrase
# is typed, on a line of its own, and run.
TOOL_X = 700
ONE_PLUS_TWO = 68
FOREVER_X = 830  # Utils.forever (), on the same line
# www example.com's pane, at the top left: its [2] at the end of its
# third line's "OCaml's page[2]"; Web.back in its toolbar once that
# names http://example.com/OCaml (8 pixels a character)
LINK_X, LINK_Y = 4 + 8 * len("Served by micro-machine -net, from a file[1] & OCaml's page[") + 4, 68
BACK_X = 4 + 8 * len("http://example.com/OCaml | ") + 16
# the Launcher's 15 lines end at 276 and the Log starts at 384: under the
# text after the six phrases typed after ?reset=1 (the last ends at 372)
BELOW = 376
MUSIC_Y = 260  # the Launcher's Music.view

def free_port():
    s = socket.socket(); s.bind(("127.0.0.1", 0)); p = s.getsockname()[1]; s.close(); return p

class Page:
    def __init__(self, ws): self.ws = ws; self.n = 0; self.buttons = 0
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
    # the machine's buttons (1 left, 2 middle, 4 right) at a place of
    # the machine's screen, which the page may show smaller; the
    # protocol's are the browser's (1 left, 2 right, 4 middle)
    async def mouse(self, x, y, buttons):
        box = await self.js("(c => { const r = c.getBoundingClientRect(); return [r.left + c.clientLeft, r.top + c.clientTop, c.clientWidth / c.width]; })(document.getElementById('screen'))")
        b = (buttons & 1) | (2 if buttons & 4 else 0) | (4 if buttons & 2 else 0)
        name = lambda b: "left" if b & 1 else "right" if b & 2 else "middle" if b & 4 else "none"
        was = self.buttons; self.buttons = b
        kind = "mousePressed" if b & ~was else "mouseReleased" if was & ~b else "mouseMoved"
        change = (b & ~was) or (was & ~b)
        await self.send("Input.dispatchMouseEvent", type=kind, x=box[0] + x * box[2], y=box[1] + y * box[2], buttons=b,
                        button=name(change if change else b), clickCount=1 if change else 0)
        await asyncio.sleep(0.1)
    async def click(self, x, y, button):
        await self.mouse(x, y, 0); await self.mouse(x, y, button); await self.mouse(x, y, 0)
    # a phrase typed on a new last line of the Launcher, then run
    async def run(self, phrase):
        await self.click(TOOL_X, BELOW, 1)
        await self.type("\n" + phrase)
        await asyncio.sleep(0.5)
        await self.click(TOOL_X, BELOW, 2)
    async def wait(self, what, expr, seconds=30):
        end = time.time() + seconds
        while time.time() < end:
            if await self.js(expr): return
            await asyncio.sleep(0.2)
        raise Exception(f"not seen in {seconds} s: {what}; status: {await self.js(STATUS)}; console: {await self.js(CONSOLE)!r}")
    async def answer(self, what, text, seconds=30):
        await self.wait(what, f"{CONSOLE}.includes({json.dumps(text)})", seconds)

async def session(port, debug):
    for _ in range(100):
        try:
            tabs = json.load(urllib.request.urlopen(f"http://127.0.0.1:{debug}/json"))
            tab = next(t for t in tabs if t["type"] == "page"); break
        except Exception: await asyncio.sleep(0.1)
    else: raise Exception("the browser's debugging port does not answer")
    async with websockets.connect(tab["webSocketDebuggerUrl"], max_size=None) as ws:
        p = Page(ws)
        await p.send("Page.enable")
        # the status line's texts, kept from the page's start
        await p.send("Page.addScriptToEvaluateOnNewDocument", source=
            "window.statuses = []; document.addEventListener('DOMContentLoaded', () =>"
            " new MutationObserver(() => window.statuses.push("
            "document.getElementById('status').textContent)).observe("
            "document.getElementById('status'), {childList: true, subtree: true}));"
            # the seconds of sound given to Web Audio
            " window.heard = 0; const start = AudioBufferSourceNode.prototype.start;"
            " AudioBufferSourceNode.prototype.start = function (...a) {"
            " window.heard += this.buffer.duration; return start.apply(this, a) }")
        start = time.time()
        await p.send("Page.navigate", url=url or f"http://127.0.0.1:{port}/")
        await p.wait("the machine running", f"{STATUS}.startsWith('Running')", 60)
        await p.wait("the screen drawn", f"{LIT} > 100000")
        print(f"ok u-IX resumed: the screen drawn ({time.time() - start:.1f} s from the page's start)")
        loading = await p.js("window.statuses.filter(s => /^loading state.gz: [0-9.]+ of [0-9.]+ MB$/.test(s))")
        if not loading: raise Exception(f"no loading's progress in the status: {await p.js('window.statuses')}")
        print(f"ok the loading's progress: {len(loading)} statuses, the last {loading[-1]!r}")
        await p.click(TOOL_X, ONE_PLUS_TWO, 2)
        await p.answer("1 + 2's value", "- : int = 3")
        print("ok 1 + 2 run by the middle button: - : int = 3")
        # Utils.forever () on the same line, then control and c, before
        # its slice ends (Too_long)
        t = time.time()
        await p.click(FOREVER_X, ONE_PLUS_TWO, 2)
        await asyncio.sleep(0.5)
        for kind in ("keyDown", "keyUp"):
            await p.send("Input.dispatchKeyEvent", type=kind, key="c", modifiers=2)
        await p.answer("the endless loop stopped", "exception Trap.Interrupted")
        print(f"ok ^C: Utils.forever () stopped {time.time() - t:.1f} s after its click")
        # the kept disk: a file written, the page loaded again, the file
        # read; then ?reset=1, the page's own disk, without the file (here,
        # before a pane covers the Launcher)
        page = url or f"http://127.0.0.1:{port}/"
        async def reload(address, status):
            await p.send("Page.navigate", url=address)
            await p.wait(f"the status {status!r}", f"{STATUS}.startsWith({json.dumps(status)})", 60)
            await p.wait("the screen drawn again", f"{LIT} > 100000")
        await p.run('Files.write env.disk "kept.txt" "kept 42"; "written"')
        await p.answer("the file written", '- : string = "written"')
        await asyncio.sleep(3)  # the disk kept every 2 s
        await reload(page, "Running, on your disk")
        await p.run('Utils.cat env.read "kept.txt"')
        await p.answer("the kept file", '- : string = "kept 42"')
        await reload(page + ("&" if "?" in page else "?") + "reset=1", "Running. Click")
        await p.run('Utils.cat env.read "kept.txt"')
        await p.answer("no kept file", "exception")
        print("ok the disk kept: kept.txt written, there after a reload, gone after ?reset=1")
        await p.run('NetUtils.ping "10.0.0.1"')
        await p.answer("the ping's answer", "10.0.0.1 is alive")
        await p.run('NetUtils.ping "10.0.0.9"')
        await p.answer("no answer", "10.0.0.9: no answer")
        print("ok ping: 10.0.0.1, the page's end of the wire, alive; 10.0.0.9 no answer")
        await p.run('NetUtils.get "example.com/hello.txt"')
        await p.answer("get's text", "hello from the host's end of the wire")
        print("ok get: www/hello.txt over u-IX's TCP")
        # the Launcher's Music.view (its last line, not one typed: the
        # phrases typed fill the Launcher), its pane at the top left,
        # played by a space (a key, so the page may make a sound), heard
        # for 3 s, then closed by its toolbar's Panes.close
        await p.click(TOOL_X, MUSIC_Y, 2)
        await p.wait("music's pane, at the top left", f"{titled(4)} > 3000")
        await p.click(100, 100, 1)
        await p.type(" ")
        t = time.time()
        await asyncio.sleep(3)
        heard, waited = await p.js("window.heard"), time.time() - t
        if not 1 < heard < waited + 1:
            raise Exception(f"{heard} s of sound given to Web Audio in {waited:.1f} s")
        await p.click(360, 12, 2)
        await p.wait("music's pane closed", f"{titled(4)} == 0")
        print(f"ok music: {heard:.1f} s of the tune given to Web Audio in {waited:.1f} s")
        # (the console says a phrase's value before the screen shows it:
        # a new pane is waited for by its title bar, where it opens)
        assert await p.js(titled(4)) == 0, "a pane at the screen's left already"
        await p.run('Web.www "example.com"')
        await p.wait("www's pane, at the top left", f"{titled(4)} > 3000")
        print("ok www example.com: www/index.html in a new pane")
        # a link followed in the same pane by a middle click on its
        # number, [2] (OCaml's kept page), its toolbar then naming it; then
        # its toolbar's Web.back, the page before again
        bar, body = inked(4, 12), inked(28, 250)
        await p.wait("the page read", f"{body} > 3000")
        before = await p.js(f"[{bar}, {body}]")
        await p.click(LINK_X, LINK_Y, 2)
        await p.wait("the link followed", f"{bar} != {before[0]} && {body} > 3000 && {body} != {before[1]}")
        t = time.time()
        await p.click(BACK_X, 12, 2)
        await p.wait("back", f"{bar} == {before[0]} && {body} == {before[1]}")
        print(f"ok a link followed by a click on [2], in its pane, then Web.back ({time.time() - t:.1f} s: the page kept)")
        if not offline:
            t = time.time()
            assert await p.js(titled(388)) == 0, "a second pane at the screen's left already"
            await p.run('Web.wp "OCaml"')
            # the pane at once, saying it fetches; the article later
            await p.wait("wp's pane, under www's", f"{titled(388)} > 3000", 5)
            opened, saying = time.time() - t, await p.js(inked(410, 350))
            await p.wait("wp's article in its pane", f"{inked(410, 350)} > 4 * {saying}", 120)
            print(f"ok wp OCaml: its pane at once ({opened:.1f} s), Wikipedia's article, "
                  f"fetched by the browser, in it ({time.time() - t:.0f} s; ink {saying} -> {await p.js(inked(410, 350))})")
        print("   status:", await p.js(STATUS))
        if png:
            data = await p.js(SCREEN)
            open(png, "wb").write(base64.b64decode(data.split(",")[1]))
            print("   screen:", png)

def main():
    web = tempfile.mkdtemp()
    profile = tempfile.mkdtemp()
    browser = None
    try:
        if not url: subprocess.run([os.path.join(ROOT, "micro-machine"), "-web", web, "u-ix"], check=True, stderr=subprocess.DEVNULL)
        class Quiet(http.server.SimpleHTTPRequestHandler):
            def log_message(self, *a): pass
        handler = functools.partial(Quiet, directory=web)
        server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        debug = free_port()
        browser = subprocess.Popen([chrome, "--headless=new", "--mute-audio", "--no-sandbox", "--disable-gpu", f"--remote-debugging-port={debug}", "--remote-allow-origins=*",
                                    f"--user-data-dir={profile}", "--window-size=1200,1000", "about:blank"],
                                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        asyncio.run(session(server.server_address[1], debug))
    finally:
        if browser: browser.kill(); browser.wait()
        shutil.rmtree(web, ignore_errors=True)
        shutil.rmtree(profile, ignore_errors=True)

if __name__ == "__main__":
    main()
