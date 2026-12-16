#!/usr/bin/env python3
"""Score the Share point in a cuefin-probe --guide report for Tests/Fixtures/travel.jpg.

Reads JSON on stdin. Makes no network calls and prints no model-generated text.
"""
import json
import math
import sys

# Coordinates in the 960 × 704 unmarked SwiftUI rendering from ExampleDesktop. The center
# of the target should fall inside the app's 21-point guidance ring at this resolution.
WIDTH, HEIGHT = 960, 704
TARGET_X, TARGET_Y = 679, 92
RADIUS = 21


def check(report):
    point = next((m for m in report["marks"] if m["type"] == "point" and m["screen"] == 1), None)
    if point is None:
        print("No valid Share point was returned for image 1.", file=sys.stderr)
        return 1
    x, y = float(point["x"]) * WIDTH / 1000, float(point["y"]) * HEIGHT / 1000
    distance = math.hypot(x - TARGET_X, y - TARGET_Y)
    if not math.isfinite(distance):
        raise ValueError("Invalid point")
    print(f"First point at ({x:.1f}, {y:.1f}). Distance from Share is {distance:.1f} px.")
    if distance > RADIUS:
        print(f"Target outside the {RADIUS} px ring.", file=sys.stderr)
        return 1
    print(f"Target inside the {RADIUS} px ring.")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(check(json.load(sys.stdin)))
    except (ValueError, KeyError, TypeError, OverflowError):
        print("Expected a JSON report from cuefin-probe --guide Tests/Fixtures/travel.jpg.", file=sys.stderr)
        sys.exit(2)
