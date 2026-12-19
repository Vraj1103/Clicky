#!/usr/bin/env python3
"""Exercise the real demo server and browser controls with no external services or model."""
from contextlib import contextmanager
from http.client import HTTPConnection
from importlib.util import module_from_spec, spec_from_file_location
import json
import os
from pathlib import Path
import shutil
from threading import Event, Thread
from time import monotonic
from unittest.mock import patch

from playwright.sync_api import expect, sync_playwright


ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / "dist/browser"
SAMPLES = json.loads((ROOT / "docs/evidence/flight.json").read_text(encoding="utf-8"))["context"]
SPEC = spec_from_file_location("serve_flight", ROOT / "scripts/serve-flight.py")
demo = module_from_spec(SPEC)
SPEC.loader.exec_module(demo)
HEADERS = {"Content-Type": "application/json", "X-Cuefin-Demo": "1"}


@contextmanager
def serve(live):
    # The live test supplies its own answer function. No Swift build or weights needed.
    with patch.object(demo, "PROBE", Path(__file__)):
        with demo.server_for(("127.0.0.1", 0), live) as server:
            worker = Thread(target=server.serve_forever, daemon=True)
            worker.start()
            try:
                yield server.server_port
            finally:
                server.shutdown()
                worker.join()


def request(port, payload, headers=HEADERS, path="/api/flight", method="POST"):
    conn = HTTPConnection("127.0.0.1", port, timeout=6)
    try:
        conn.request(method, path, payload, headers)
        reply = conn.getresponse()
        return reply.status, reply.read()
    finally:
        conn.close()


def check_routes(port):
    for path in ("/", "/flight", "/flight/"):
        assert request(port, None, path=path, method="HEAD") == (200, b"")
    assert request(port, None, path="/docs/evidence/flight.json", method="GET")[0] == 404
    assert request(port, b"{}", path="/")[0] == 404
    for raw in (b"", b"X" * 4097):
        assert request(port, raw)[0] == 413
    for payload in (b"[]", b"{}", b"garbage", b"\xff", b'{"question":null}', b'{"question":"a\\nb"}',
                    b'{"question":"a","file":"other.jpg"}', b'{"question":"\\u0000"}',
                    json.dumps({"question": "a" * 361}).encode()):
        assert request(port, payload)[0] == 400
    for headers in ({}, {"Content-Type": "application/json"}, dict(HEADERS, **{"Sec-Fetch-Site": "cross-site"})):
        assert request(port, b'{"question":"test"}', headers)[0] == 403
    with patch.object(demo, "ask", side_effect=ValueError("internal error")):
        assert request(port, b'{"question":"test"}') == (502, b"")
    print("PASS: demo routes, request validation, origin checks and provider errors")


def drag(page, selector, dx, dy):
    rect = page.locator(selector).bounding_box()
    x, y = rect["x"] + rect["width"] / 2, rect["y"] + rect["height"] / 2
    page.mouse.move(x, y)
    page.mouse.down()
    page.mouse.move(x + dx, y + dy, steps=8)
    page.mouse.up()


@contextmanager
def open_page(browser, port, width, height):
    base = f"http://127.0.0.1:{port}"
    page = browser.new_page(viewport={"width": width, "height": height})
    page.set_default_timeout(8000)
    errors, embedded = [], []

    def route(req):
        url = req.request.url
        if url.startswith(base + "/"):
            req.continue_()
        elif url.startswith("https://www.youtube-nocookie.com/embed/"):
            # Verify the opt-in URL without contacting YouTube in CI.
            embedded.append(url)
            req.fulfill(content_type="text/html", body="<title>Player placeholder</title>")
        else:
            errors.append("Unexpected network request")
            req.abort()

    page.route("**/*", route)
    page.on("pageerror", lambda e: errors.append(str(e)))
    try:
        page.goto(base + "/flight")
        expect(page.locator(".answer")).to_have_text(SAMPLES[0]["response"]["answer"])
        assert not embedded
        yield page, embedded
    finally:
        page.close()
    assert not errors, errors


def check_offline(browser, port, width, height):
    with open_page(browser, port, width, height) as (page, embedded):
        loc = page.locator
        assert loc("#prompt").evaluate("el => el.readOnly")
        expect(loc("#mode")).to_have_text("Recorded replies")
        assert page.evaluate("document.body.scrollWidth <= innerWidth + 1")
        assert loc("#still").evaluate("el => el.naturalWidth") == 960
        if width in (390, 1440):
            page.screenshot(path=OUTPUT / f"flight-{width}.png", full_page=True)
        loc(".option").first.click()
        expect(loc(".answer")).to_have_text(SAMPLES[1]["response"]["answer"])
        loc("#send").click()
        expect(loc(".answer")).to_have_text(SAMPLES[1]["response"]["answer"])
        loc("#frame").click()
        expect(loc("#wrong")).to_contain_text("launched")
        expect(loc("#full")).to_contain_text("Los Angeles")
        assert loc("#details").evaluate("e=>e.scrollWidth <= e.clientWidth + 1")
        loc("#direction").click()
        expect(loc("#frame-outcome")).to_have_text("Correct direction")
        expect(loc("#full")).to_contain_text("to the right")
        loc("#purpose").click()
        page.keyboard.press("Escape")
        expect(loc("#details")).to_be_hidden()
        loc("#hide").click()
        expect(loc("#panel")).to_be_hidden()
        loc("#show").click()
        expect(loc("#panel")).to_be_visible()
        if width == 1440:
            loc(".option", has_text="Show me the shuttle").click()
            expect(loc("#on-frame")).to_be_visible()
            video = loc("#still").bounding_box()
            mark = loc("#on-frame").bounding_box()
            assert abs((mark["x"]+mark["width"]/2-video["x"])/video["width"] - 0.45) < 0.001
            assert abs((mark["y"]+mark["height"]/2-video["y"])/video["height"] - 0.27*737/540) < 0.001
            page.screenshot(path=OUTPUT / "flight-marker.png")
            loc(".inspect").click()
            expect(loc("#target")).to_be_visible()
            expect(loc("#marker-detail")).to_contain_text("(450, 270)")
            loc("#close-target").click()
            loc("#play-clip").click()
            expect(loc("#on-frame")).to_be_hidden()
            loc("#walkthrough").click()
            expect(loc("#replay")).to_have_js_property("paused", False)
            expect(loc("#replay")).to_have_js_property("duration", 18)
            loc("#close-movie").click()
            expect(loc("#replay")).to_have_js_property("paused", True)
            loc("#demo").click()
            expect(loc("#stage")).to_have_class("playing")
            expect(loc("#clip")).to_have_js_property("duration", 11)
            expect(loc("#timecode")).to_have_text("4:19 / 5:02")
            expect(loc("#status")).to_contain_text("Recorded Qwen3-VL answer", timeout=12000)
            expect(loc("#still")).to_be_visible()
            expect(loc(".answer")).to_have_text(SAMPLES[0]["response"]["answer"])
            expect(loc("#timecode")).to_have_text("4:24 / 5:02")
            expect(loc("#clip")).to_have_js_property("paused", True)
            loc("#demo").click()
            expect(loc("#demo")).to_contain_text("Stop demo")
            page.keyboard.press("Escape")
            expect(loc("#demo")).to_contain_text("Play demo")
        assert not embedded
        loc("#youtube").click()
        expect(loc("iframe")).to_have_attribute(
            "src", "https://www.youtube-nocookie.com/embed/RrkH0jfX-4Y?start=258&end=269&playsinline=1&rel=0")
        loc("#demo").click()
        expect(loc(".answer")).to_have_text(SAMPLES[0]["response"]["answer"])
        assert len(embedded) == 1
        expect(loc("iframe")).to_be_visible()
        loc("#local").click()
        expect(loc("iframe")).to_have_count(0)
        expect(loc("#still")).to_be_visible()
        print(f"PASS at {width}px: flight replay, comparison, layout and opt-in YouTube embed")


def check_live(browser, port):
    question = "What can you see?"
    answer = "<b>This is plain text.</b>"
    release, started = Event(), Event()

    def wait_for_request(page):
        # Keep Playwright's synchronous dispatch loop alive. Blocking directly
        # on the threading.Event can stall our own route.continue_() callback.
        deadline = monotonic() + 8
        while not started.is_set() and monotonic() < deadline:
            page.wait_for_timeout(20)
        assert started.is_set(), "The demo server did not receive the request"

    def respond(prompt):
        assert prompt == question
        started.set()
        assert release.wait(timeout=15)
        return {"answer": answer, "marks": [{"screen": 1, "type": "point", "x": 450, "y": 270}]}

    with patch.object(demo, "ask", side_effect=respond), open_page(browser, port, 1440, 940) as (page, _):
        loc = page.locator
        panel = loc("#panel")
        expect(loc("#mode")).to_have_text("Live questions on")
        loc("#prompt").fill(question)
        loc(".option").first.click()
        expect(loc(".answer")).to_have_text(SAMPLES[1]["response"]["answer"])
        expect(loc("#prompt")).to_have_value(question)
        loc("#prompt").press("Enter")
        try:
            expect(loc(".who span")).to_have_text("Live request")
            wait_for_request(page)
            assert request(port, b'{"question":"busy"}')[0] == 429
            original = panel.bounding_box()
            drag(page, "#drag", -152, 30)
            drag(page, "#grip", 80, -70)
            resized = panel.bounding_box()
            for key, offset in (("x", -152), ("y", 30), ("width", 80), ("height", -70)):
                assert abs(resized[key] - original[key] - offset) < 1, (key, original, resized)
        finally:
            release.set()
        expect(loc(".who span")).to_have_text("Live reply")
        expect(loc(".answer")).to_have_text(answer)
        expect(loc(".answer b")).to_have_count(0)
        expect(loc("#on-frame")).to_be_visible()
        assert panel.bounding_box() == resized
        loc("#bigger").click()
        assert panel.bounding_box()["width"] > resized["width"]
        loc("#bigger").click()
        assert panel.bounding_box() == resized
        loc("#drag").press("ArrowLeft")
        loc("#drag").press("Shift+ArrowUp")
        assert panel.bounding_box()["x"] == resized["x"] - 12
        assert panel.bounding_box()["height"] == resized["height"] - 12
        loc("#reset").click()
        assert panel.bounding_box() == original
        with patch.object(demo, "ask", side_effect=ValueError("private provider error")):
            loc("#prompt").fill(question)
            loc("#send").click()
            expect(loc(".who span")).to_have_text("No answer")
            expect(loc("#prompt")).to_have_value(question)
            expect(loc(".answer")).not_to_contain_text("private")
        started.clear()
        release.clear()
        try:
            loc("#send").click()
            expect(loc(".who span")).to_have_text("Live request")
            wait_for_request(page)
            loc("#send").click()
            expect(loc(".who span")).to_have_text("Stopped")
            expect(loc("#prompt")).to_have_value(question)
        finally:
            release.set()
        print("PASS: moving and resizing during a request, restore, stop, error recovery and draft preservation")


def main():
    OUTPUT.mkdir(parents=True, exist_ok=True)
    executable = os.getenv("CUEFIN_BROWSER") or shutil.which("google-chrome") or shutil.which("chromium")
    with sync_playwright() as pw:
        browser = pw.chromium.launch(executable_path=executable, headless=True)
        with serve(False) as port:
            assert request(port, b'{"question":"offline"}')[0] == 404
            for w, h in [(1440, 940), (1024, 768), (800, 1080), (390, 844), (320, 689)]:
                check_offline(browser, port, w, h)
        with serve(True) as port:
            check_routes(port)
            check_live(browser, port)
        browser.close()


if __name__ == "__main__":
    main()
