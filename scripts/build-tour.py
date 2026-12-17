#!/usr/bin/env python3
"""Build one self-contained, offline HTML tour from native renders and reviewed evidence."""
import base64
import hashlib
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
DOCS = ROOT / "docs"
TOUR = DOCS / "tour"
REPO = "https://github.com/Vraj1103/Clicky"


def b64(raw):
    return base64.b64encode(raw).decode("ascii")


def image(path):
    mime = "jpeg" if path.suffix == ".jpg" else "png"
    return "data:image/" + mime + ";base64," + b64(path.read_bytes())


def build():
    # These are historical job links. A local build must never grant a new commit a CI pass.
    build_data = json.loads((DOCS / "evidence/build.json").read_text(encoding="utf-8"))
    sha = build_data.pop("sha")
    if not re.fullmatch(r"[0-9a-f]{7,40}", sha) or not all(type(n) is int and n > 0 for n in build_data.values()):
        raise ValueError("Invalid verification run metadata")
    page = (TOUR / "template.html").read_text(encoding="utf-8")
    page = page.replace("<!-- PANORAMA -->", (TOUR / "coast.svg").read_text(encoding="utf-8"))
    page = page.replace("/* STYLES */", (TOUR / "tour.css").read_text(encoding="utf-8"))
    page = page.replace("/* LOGIC */", (TOUR / "tour.js").read_text(encoding="utf-8"))
    page = page.replace("@@repo@@", REPO).replace("@@sha@@", sha)
    page = page.replace("@@run@@", f"{REPO}/actions/runs/{build_data.pop('run')}")
    for key, number in build_data.items():
        page = page.replace(f"@@{key}@@", str(number))
    for key, filename in {
        "guide": "guide", "lesson": "lesson", "modelpic": "settings-Model", "voicepic": "settings-Voice",
        "review": "review", "dark": "response-dark",
    }.items():
        page = page.replace(f"@@{key}@@", image(DOCS / "images" / (filename + ".png")))
    page = page.replace("@@travel@@", image(ROOT / "Tests/Fixtures/travel.jpg"))

    # Authorize only the code in the template. Model replies are inert JSON, even if a
    # response includes HTML or a literal closing script tag. Nothing is fetched at runtime.
    script = page.split("<script>", 1)[1].split("</script>", 1)[0]
    page = page.replace("@@digest@@", b64(hashlib.sha256(script.encode("utf-8")).digest()))
    if "@@" in page.replace("@@record@@", "") or page.count("@@record@@") != 1:
        raise ValueError("Unresolved tour template placeholders")
    report = json.loads((DOCS / "evidence/qwen3-vl.json").read_text(encoding="utf-8"))
    data = json.dumps(report, allow_nan=False).replace("<", r"\u003c")
    return page.replace("@@record@@", data)


if __name__ == "__main__":
    destination = ROOT / "dist/Cuefin-tour.html"
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_bytes(build().encode("utf-8"))
    print("Open dist/Cuefin-tour.html in a web browser.")
