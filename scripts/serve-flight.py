#!/usr/bin/env python3
"""Serve only the two built pages. Optionally ask a local model about one public NASA image."""
import argparse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
import subprocess
from threading import Lock


ROOT = Path(__file__).resolve().parents[1]
PROBE = ROOT / ".build/release/cuefin-probe"
FRAME = ROOT / "Tests/Fixtures/endeavour-context.jpg"
BUSY = Lock()


def ask(question):
    # The page cannot select the model, endpoint, files or environment. No API
    # credentials are inherited. Pass question text on stdin, never in argv.
    result = subprocess.run(
        [str(PROBE), "compatible", "--ask", str(FRAME)],
        input=question + "\n", timeout=145, check=True, capture_output=True, encoding="utf-8",
        env={"CUEFIN_MODEL": "qwen3-vl", "CUEFIN_BASE_URL": "http://127.0.0.1:18299/v1"},
    )
    reply = json.loads(result.stdout)
    answer = reply["answer"]
    if not isinstance(answer, str) or not answer.strip():
        raise ValueError("Empty answer")
    return {"answer": answer, "marks": reply["marks"]}


class Demo(BaseHTTPRequestHandler):
    def log_message(self, *args):
        # No access log or prompt history in this server.
        pass

    def setup(self):
        super().setup()
        self.connection.settimeout(15)

    def respond(self, status, body=b"", content_type="application/json"):
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if self.command != "HEAD" and body:
            try:
                self.wfile.write(body)
            except (BrokenPipeError, ConnectionResetError):
                pass

    def do_GET(self):
        route = self.path.partition("?")[0]
        if route == "/favicon.ico":
            return self.respond(204)
        if route not in self.server.pages:
            return self.respond(404)
        html = self.server.pages[route].read_bytes()
        if route.startswith("/flight") and self.server.live:
            html = html.replace(b'<body data-live="no"', b'<body data-live="yes"', 1)
        self.respond(200, html, "text/html; charset=utf-8")

    do_HEAD = do_GET

    def do_POST(self):
        if self.path != "/api/flight" or not self.server.live:
            return self.respond(404)
        if (self.headers.get_content_type() != "application/json"
                or self.headers.get("X-Cuefin-Demo") != "1"
                or self.headers.get("Sec-Fetch-Site", "same-origin") != "same-origin"):
            return self.respond(403)
        if "Transfer-Encoding" in self.headers or len(self.headers.get_all("Content-Length", [])) != 1:
            return self.respond(400)
        try:
            size = int(self.headers["Content-Length"])
            if not 0 < size <= 4096:
                return self.respond(413)
            payload = json.loads(self.rfile.read(size).decode("utf-8"))
            if (not isinstance(payload, dict) or set(payload) != {"question"}
                    or not isinstance(payload["question"], str)):
                return self.respond(400)
            question = payload["question"].strip()
            if (not 0 < len(question) <= 360 or len(question.splitlines()) != 1
                    or "\0" in question):
                return self.respond(400)
            question.encode("utf-8")
        except (ValueError, RecursionError):
            return self.respond(400)

        if not BUSY.acquire(blocking=False):
            return self.respond(429)
        try:
            reply = ask(question)
        except (subprocess.SubprocessError, OSError, ValueError, KeyError, TypeError):
            return self.respond(502)
        finally:
            BUSY.release()
        self.respond(200, json.dumps(reply).encode())


def server_for(address, live=False):
    tour = ROOT / "dist/Cuefin-tour.html"
    flight = ROOT / "dist/Cuefin-flight.html"
    if not tour.is_file() or not flight.is_file():
        raise SystemExit("Build the pages with make tour first.")
    if live and (not PROBE.is_file() or not FRAME.is_file()):
        raise SystemExit("Run swift build -c release --product cuefin-probe in the repository root first.")
    server = ThreadingHTTPServer(address, Demo)
    server.live = live
    server.pages = {"/": tour, "/flight": flight, "/flight/": flight}
    return server


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", default=3000, type=int)
    parser.add_argument("--bind", default="127.0.0.1")
    parser.add_argument("--live", action="store_true", help="Enable the single-frame, local Qwen demo")
    args = parser.parse_args()
    with server_for((args.bind, args.port), args.live) as server:
        print(f"Open http://{args.bind}:{args.port}/flight (live questions: {args.live})", flush=True)
        server.serve_forever()
