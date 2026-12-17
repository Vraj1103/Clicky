#!/usr/bin/env python3
"""Test the generated tour in isolated Chromium pages with the network disabled."""
import json
import os
from pathlib import Path
import shutil

from playwright.sync_api import expect, sync_playwright


ROOT = Path(__file__).resolve().parents[2]
REPORT = ROOT / "docs/evidence/qwen3-vl.json"
OUTPUT = ROOT / "dist/browser"
URL = "http://127.0.0.1/tour"


def check_page(page, width):
    def upload(content):
        page.locator("#result").set_input_files(
            {"name": "result.json", "mimeType": "application/json", "buffer": content}
        )

    def snapshot(view):
        if width in (390, 1440):
            page.screenshot(path=OUTPUT / f"{view}-{width}.png")

    def fits():
        assert page.evaluate("document.body.scrollWidth <= innerWidth + 1"), width

    page.goto(URL)
    page.context.set_offline(True)
    page.locator("#current").evaluate("e => e.decode()")
    snapshot("guide")
    for index in range(6):
        page.locator(".pick").nth(index).click()
        expect(page.locator("#num")).to_have_text(f"{index + 1} / 6")
        expect(page.locator(".pick[aria-pressed=true]")).to_have_count(1)
        page.locator("#current").evaluate("e => e.decode()")
        assert page.locator("#current").evaluate("e => e.naturalWidth") == (1210 if not index else 434)
        fits()
        page.locator("#enlarge").click()
        expect(page.locator("dialog")).to_be_visible()
        page.keyboard.press("Escape")
        expect(page.locator("dialog")).to_be_hidden()
    page.locator("#next-screen").click()
    expect(page.locator("#num")).to_have_text("1 / 6")
    page.locator("#previous").click()
    expect(page.locator("#num")).to_have_text("6 / 6")

    page.locator("#visual-tour").scroll_into_view_if_needed()
    expect(page.locator("#visual-index")).to_have_text("Step 1 / 3")
    expect(page.locator("#visual-prev")).to_be_disabled()
    expect(page.locator("[data-anchor=sample-target]")).to_have_count(1)
    for target in ["Export", "PDF document", "Download"]:
        actual = page.locator("#demo-target").bounding_box()
        ring = page.locator("[data-anchor=sample-target]").bounding_box()
        for axis, size in [("x", "width"), ("y", "height")]:
            assert abs(actual[axis] + actual[size] / 2 - ring[axis] - ring[size] / 2) < 1, width
        button = page.get_by_role("button", name=target + " in the sample document")
        if width == 1024:
            button.press("Enter")
        else:
            button.click()
    expect(page.locator("#visual-label")).to_contain_text("found the download")
    expect(page.locator("#demo-target")).to_be_hidden()
    expect(page.locator("#visual-play")).to_be_focused()
    page.locator("[data-story=guide]").click()
    page.locator("#visual-next").click()
    expect(page.locator("#visual-label")).to_have_text("Choose PDF")
    expect(page.locator(".visual-line").first).to_have_css("animation-name", "none")
    page.locator("#visual-next").click()
    expect(page.locator("#visual-next")).to_be_disabled()
    page.locator("#visual-prev").click()
    expect(page.locator("#visual-index")).to_have_text("Step 2 / 3")
    page.locator("[data-story=concept]").click()
    expect(page.locator("#visual-label")).to_have_text("The first attempt")
    expect(page.locator("#demo-target")).to_be_hidden()
    expect(page.locator("[data-anchor=sample-target]")).to_have_count(0)
    expect(page.locator("[data-focus=true]")).to_have_count(1)
    expect(page.locator(".visual-line")).to_have_count(2)
    page.clock.install()
    page.locator("#visual-play").click()
    expect(page.locator("#visual-play")).to_have_text("Pause")
    page.clock.fast_forward(3400)
    expect(page.locator("#visual-label")).to_have_text("A temporary failure")
    page.clock.fast_forward(3400)
    expect(page.locator("#visual-label")).to_have_text("Avoid a double write")
    page.clock.fast_forward(3400)
    expect(page.locator("#visual-play")).to_have_text("Replay")
    snapshot("storyboard")
    page.locator("#visual-play").click()
    expect(page.locator("#visual-index")).to_have_text("Step 1 / 3")
    page.locator("#visual-play").click()
    page.clock.fast_forward(11000)
    expect(page.locator("#visual-index")).to_have_text("Step 1 / 3")
    expect(page.locator("#visual-play")).to_have_text("Resume")
    page.locator("#visual-play").click()
    page.clock.fast_forward(3400)
    expect(page.locator("#visual-index")).to_have_text("Step 2 / 3")
    page.locator("[data-story=guide]").click()
    page.clock.fast_forward(11000)
    expect(page.locator("#visual-index")).to_have_text("Step 1 / 3")
    fits()

    page.locator('a[href="#test"]').click()
    page.locator("#toggle").click()
    expect(page.locator(".ring")).to_have_css("opacity", "0")
    page.locator("#replay").click()
    expect(page.locator(".ring")).to_have_css("opacity", "1")
    expect(page.locator("#dist")).to_have_text("4.8 pixels")
    image = page.locator("#measurement img").bounding_box()
    ring = page.locator(".ring").bounding_box()
    label = page.locator(".callout").bounding_box()
    assert label["y"] >= image["y"] + 2, width
    for axis, size, expected in [("x", "width", 0.71), ("y", "height", 0.125)]:
        center = ring[axis] + ring[size] / 2
        assert abs((center - image[axis]) / image[size] - expected) < 0.001, width
    snapshot("point")
    page.locator("summary").click()
    assert json.loads(page.locator("#record").inner_text()) == json.loads(REPORT.read_text())
    fits()
    page.locator("summary").click()
    upload(REPORT.read_bytes())
    expect(page.locator("#source")).to_contain_text("Imported result")
    upload(b'{"answer":"<b>Example</b>","marks":[{"screen":1,"type":"point","x":55,"y":845}]}')
    expect(page.locator("#spoken")).to_contain_text("<b>Example</b>")
    expect(page.locator("#spoken b")).to_have_count(0)
    expect(page.locator("#verdict")).to_contain_text("outside")
    for invalid in (
        b"Not a report",
        b'{"answer":"","marks":[]}',
        b'{"answer":"","marks":[{"type":"point","screen":1,"x":1001,"y":10}]}',
        b" " * (256 * 1024 + 1),
    ):
        upload(invalid)
        expect(page.locator("#feedback")).to_be_visible()
        expect(page.locator("#verdict")).to_contain_text("outside")
        # Reset to a valid state so each invalid case must display a new error.
        page.locator("#restore").click()
        expect(page.locator("#feedback")).to_be_hidden()
        upload(b'{"answer":"Miss","marks":[{"screen":1,"type":"point","x":10,"y":10}]}')
        expect(page.locator("#verdict")).to_contain_text("outside")
    page.locator("#restore").click()
    expect(page.locator("#dist")).to_have_text("4.8 pixels")
    fits()
    page.locator('a[href="#checks"]').click()
    expect(page.locator(".check")).to_have_count(3)
    assert "make install" in page.locator("#commands").text_content()
    print(f"PASS at {width}px: native gallery, zoom, animated storyboard, replay, result import, validation and build links")


def main():
    html = (ROOT / "dist/Cuefin-tour.html").read_bytes()
    OUTPUT.mkdir(parents=True, exist_ok=True)
    errors = []

    def respond(route):
        if route.request.url == URL:
            route.fulfill(content_type="text/html; charset=utf-8", body=html)
        else:
            errors.append("Unexpected request from the offline page")
            route.abort()

    executable = os.getenv("CUEFIN_BROWSER") or shutil.which("google-chrome") or shutil.which("chromium")
    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(executable_path=executable, headless=True)
        print("Chromium", browser.version)
        for width, height in [(1440, 940), (1024, 768), (800, 1080), (390, 844), (320, 689)]:
            page = browser.new_page(viewport={"width": width, "height": height}, reduced_motion="reduce")
            page.set_default_timeout(5000)
            page.route("**/*", respond)
            page.on("pageerror", lambda error: errors.append(str(error)))
            check_page(page, width)
            page.close()
        motion = browser.new_page(viewport={"width": 1024, "height": 768}, reduced_motion="no-preference")
        motion.route("**/*", respond)
        motion.on("pageerror", lambda error: errors.append(str(error)))
        motion.goto(URL)
        motion.context.set_offline(True)
        motion.locator("#visual-play").click()
        expect(motion.locator(".visual-line").first).to_have_css("animation-name", "visual-stroke")
        expect(motion.locator(".visual-note")).to_have_css("opacity", "1")
        motion.locator("#visual-play").click()
        expect(motion.locator(".visual-line").first).to_have_css("animation-name", "none")
        motion.close()
        print("PASS with motion enabled: stroke reveal, label reveal, pause")
        browser.close()
    assert not errors, errors


if __name__ == "__main__":
    main()
