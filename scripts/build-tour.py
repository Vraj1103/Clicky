#!/usr/bin/env python3
"""Build two self-contained browser demos from native renders and reviewed evidence."""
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
    page = page.replace("/* STYLES */", (TOUR / "tour.css").read_text(encoding="utf-8"))
    page = page.replace("/* LOGIC */", (TOUR / "tour.js").read_text(encoding="utf-8"))
    page = page.replace("@@repo@@", REPO).replace("@@sha@@", sha)
    page = page.replace("@@run@@", f"{REPO}/actions/runs/{build_data.pop('run')}")
    for key, number in build_data.items():
        page = page.replace(f"@@{key}@@", str(number))
    for key, filename in {
        "guide": "guide", "modelpic": "settings-Model", "voicepic": "settings-Voice",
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


def flight():
    """The local replay is self-contained. The optional YouTube iframe loads on click."""
    folder = DOCS / "flight"
    page = (folder / "template.html").read_text(encoding="utf-8")
    icon = (TOUR / "template.html").read_text(encoding="utf-8").split('<symbol id="art-fin"', 1)[1]
    icon = '<symbol id="art-fin"' + icon.split("</symbol>", 1)[0] + "</symbol>"
    page = page.replace("@@icon@@", icon)
    page = page.replace("/* STYLES */", (folder / "flight.css").read_text(encoding="utf-8"))
    page = page.replace("/* LOGIC */", (folder / "flight.js").read_text(encoding="utf-8"))
    script = page.split("<script>", 1)[1].split("</script>", 1)[0]
    page = page.replace("@@digest@@", b64(hashlib.sha256(script.encode("utf-8")).digest()))
    page = page.replace("@@frame@@", image(ROOT / "Tests/Fixtures/endeavour.jpg"))
    page = page.replace("@@context@@", image(ROOT / "Tests/Fixtures/endeavour-context.jpg"))
    for tag, name in (("video", "endeavour.mp4"), ("native", "mac-window.mp4")):
        page = page.replace(f"@@{tag}@@", "data:video/mp4;base64," + b64((folder / name).read_bytes()))
    if "@@" in page.replace("@@evidence@@", "") or page.count("@@evidence@@") != 1:
        raise ValueError("Unresolved flight template placeholders")
    data = json.loads((DOCS / "evidence/flight.json").read_text(encoding="utf-8"))
    return page.replace("@@evidence@@", json.dumps(data, allow_nan=False).replace("<", r"\u003c"))


if __name__ == "__main__":
    destination = ROOT / "dist/Cuefin-tour.html"
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_bytes(build().encode("utf-8"))
    (ROOT / "dist/Cuefin-flight.html").write_bytes(flight().encode("utf-8"))
    print("Open dist/Cuefin-tour.html or dist/Cuefin-flight.html in a web browser.")
