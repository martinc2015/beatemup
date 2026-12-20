"""Verify the staged Pages build on loopback using a muted, isolated Edge profile."""
import json
import statistics
import threading
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from PIL import Image, ImageChops, ImageStat
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "evidencias/ninjas/rev80/web"


def run(browser, origin, mobile):
    errors, requests = [], []
    options = dict(is_mobile=True, has_touch=True, user_agent=(
        "Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 "
        "Chrome/130.0.0.0 Mobile Safari/537.36")) if mobile else {}
    context = browser.new_context(viewport=dict(width=390, height=844) if mobile
                                  else dict(width=1280, height=720), **options)
    page = context.new_page()
    page.on("pageerror", lambda exc: errors.append(str(exc)))
    page.on("response", lambda reply: requests.append([reply.url, reply.status]))
    page.on("console", lambda msg: errors.append(msg.text) if (
        msg.type == "error" or "SCRIPT ERROR" in msg.text) else None)

    def shot(label):
        path = OUT / (label + ".png")
        page.screenshot(path=path)
        with Image.open(path) as image:
            assert ImageStat.Stat(image.convert("L")).stddev[0] > 12, label

    def changed(before, after):
        with Image.open(OUT / (before + ".png")) as a, Image.open(OUT / (after + ".png")) as b:
            delta = ImageChops.difference(a.convert("RGB"), b.convert("RGB"))
            assert max(ImageStat.Stat(delta).mean) > 12, (before, after)

    page.goto(origin)
    page.locator("#status").wait_for(state="hidden", timeout=65000)
    page.wait_for_timeout(2600)
    name = "mobile" if mobile else "desktop"
    shot(name + "_title")
    if mobile:
        # The portrait dock uses the remaining height below the arena.
        page.touchscreen.tap(110, 328)
    else:
        page.keyboard.press("Space")
    page.wait_for_timeout(1700)
    if mobile:
        shot("portrait")
        changed("mobile_title", "portrait")
        page.set_viewport_size(dict(width=844, height=390))
        page.wait_for_timeout(1000)
        page.touchscreen.tap(668, 302)
        page.wait_for_timeout(150)
        shot("landscape")
        assert any(".delta" in url for url, _ in requests)
    else:
        page.keyboard.down("ArrowRight")
        page.wait_for_timeout(1300)
        page.keyboard.up("ArrowRight")
        page.keyboard.press("z")
        page.wait_for_timeout(110)
        shot("desktop_play")
        intervals = page.evaluate("""() => new Promise(done => {
            const times = [];
            function tick(t) {
                times.push(t);
                if (t - times[0] < 12000) requestAnimationFrame(tick);
                else done(times.slice(1).map((v,i) => v - times[i]));
            }
            requestAnimationFrame(tick);
        })""")
        pacing = dict(raf_hz=1000 / statistics.mean(intervals),
                      p99_ms=statistics.quantiles(intervals, n=100)[98],
                      frames=len(intervals), seconds=sum(intervals)/1000)
        (OUT / "raf.json").write_text(json.dumps(pacing, indent=2))
        print(pacing, flush=True)
        page.keyboard.press("Space")
        page.wait_for_timeout(400)
        shot("desktop_pause")
        changed("desktop_title", "desktop_play")
        changed("desktop_play", "desktop_pause")
    context.close()
    (OUT / (name + ".json")).write_text(json.dumps(dict(requests=requests, errors=errors),
                                                    indent=2), encoding="utf8")
    assert not errors and all(status < 400 for _, status in requests), errors


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    handler = partial(SimpleHTTPRequestHandler, directory=str(ROOT / "docs"))
    with ThreadingHTTPServer(("127.0.0.1", 0), handler) as server, sync_playwright() as p:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            browser = p.chromium.launch(channel="msedge", headless=True, args=["--mute-audio"])
            for mobile in (False, True):
                run(browser, f"http://127.0.0.1:{server.server_port}/", mobile)
            browser.close()
        finally:
            server.shutdown()
