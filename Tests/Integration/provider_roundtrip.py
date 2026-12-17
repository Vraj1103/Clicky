#!/usr/bin/env python3
"""Exercise the compiled client through TCP. No accounts or external network access needed."""
import base64
import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import subprocess
import sys
from threading import Thread

ROOT = Path(__file__).resolve().parents[2]
PROBE = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / ".build" / "debug" / "cuefin-probe"
ANSWER = "Ready 🐟"
LESSON = "Ask the cache.\nRead the value."
STEPS = [{"title": "Lookup", "flow": ["App", "Cache"], "focus": 1},
         {"title": "Hit", "flow": ["App", "Cache"], "focus": 2}]
PICTURE = ROOT / "Tests" / "Fixtures" / "travel.jpg"
FLIGHT = ROOT / "Tests" / "Fixtures" / "endeavour-context.jpg"
EXAMPLE = json.loads((ROOT / "docs/evidence/flight.json").read_text(encoding="utf-8"))["context"][0]
GUIDE = "Click Share." + '<cue>{"marks":[{"type":"point","screen":1,"x":707,"y":131,"label":"Share"}]}</cue>'
PROVIDERS = {
    "openAI": "chat/completions",
    "compatible": "chat/completions",
    "openRouter": "chat/completions",
    "lmStudio": "chat/completions",
    "responses": "responses",
    "ollama": "api/chat",
    "anthropic": "messages",
    "gemini": "models/test-model:",
}
SECRET = "test-only-value"
failures = []
requests = []


class Fixture(BaseHTTPRequestHandler):
    def log_message(self, *_args):
        pass

    def do_POST(self):
        try:
            self.respond()
        except Exception as exc:
            failures.append(repr(exc))
            self.send_error(500)

    def respond(self):
        data = self.rfile.read(int(self.headers["Content-Length"]))
        body = json.loads(data)
        requests.append(self.path)
        assert SECRET not in self.path and SECRET.encode() not in data
        provider = self.path.split("/")[1]
        if provider == "redirect":
            self.send_response(307)
            self.send_header("Location", "/should-never-arrive")
            self.end_headers()
            return
        if provider == "error":
            self.send_response(429)
            self.end_headers()
            self.wfile.write(SECRET.encode())
            return
        stream = body.get("stream", "alt=sse" in self.path)
        path = "/" + provider + "/" + PROVIDERS[provider]
        if provider == "gemini":
            path += "streamGenerateContent?alt=sse" if stream else "generateContent"
            assert self.headers["x-goog-api-key"] == SECRET
        elif provider == "anthropic":
            assert self.headers["x-api-key"] == SECRET
        else:
            assert self.headers["Authorization"] == "Bearer " + SECRET
        assert path == self.path, (path, self.path)
        flight = EXAMPLE["question"].encode() in data
        guide = b"Where do I click to share this document?" in data
        explain = b"Visual explanation mode" in data
        if guide or flight:
            assert b"Image 1. Top left (0,0)" in data
            if provider == "ollama":
                encoded = body["messages"][-1]["images"][0]
            elif provider == "anthropic":
                encoded = body["messages"][-1]["content"][1]["source"]["data"]
            elif provider == "gemini":
                encoded = body["contents"][-1]["parts"][1]["inlineData"]["data"]
            elif provider == "responses":
                encoded = body["input"][-1]["content"][1]["image_url"].split(",", 1)[1]
            else:
                encoded = body["messages"][-1]["content"][1]["image_url"]["url"].split(",", 1)[1]
            assert base64.b64decode(encoded, validate=True) == (FLIGHT if flight else PICTURE).read_bytes()
        else:
            assert (b"How does a cache work?" if explain else b"Reply with the single word Ready") in data
            assert b"data:image" not in data and b"inlineData" not in data and b'"images"' not in data
        content_type = "application/json"
        answer = EXAMPLE["response"]["answer"] if flight else (GUIDE if guide else ANSWER)
        if explain:
            answer = LESSON + "<cue>" + json.dumps({"steps": STEPS}) + "</cue>"
        pieces = [answer]
        if stream:
            split = len("Click Share.<cu") if guide else len("Ready ")
            if explain:
                split = len(LESSON + "<cu")
            pieces = [answer[:split], answer[split:]]
        if provider == "ollama":
            events = [{"message": {"content": t}, "done": t == pieces[-1]} for t in pieces]
            if stream:
                content_type = "application/x-ndjson"
        elif provider == "gemini":
            events = [{"candidates": [{"content": {"parts": [{"text": t}]},
                                       "finishReason": "STOP" if t == pieces[-1] else None}]} for t in pieces]
        elif provider == "responses":
            if stream:
                events = [{"type": "response.output_text.delta", "delta": t} for t in pieces]
                events.append({"type": "response.completed"})
            else:
                events = [{"output": [{"content": [{"type": "output_text", "text": answer}]}]}]
        elif provider == "anthropic":
            if stream:
                events = [{"type": "content_block_delta", "delta": {"type": "text_delta", "text": t}} for t in pieces]
                events.append({"type": "message_stop"})
            else:
                events = [{"content": [{"type": "text", "text": answer}]}]
        else:
            events = [{"choices": [{"delta" if stream else "message": {"content": t}}]} for t in pieces]
            if stream:
                events.append("[DONE]")
        lines = [json.dumps(e, ensure_ascii=False) if isinstance(e, dict) else e for e in events]
        if stream and provider != "ollama":
            content_type = "text/event-stream"
            lines = ["data: " + line + "\r\n\r\n" for line in lines]
        payload = ("\n" if provider == "ollama" else "").join(lines).encode()
        self.send_response(200)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        for index in range(0, len(payload), 7):
            self.wfile.write(payload[index:index + 7])
            self.wfile.flush()


def run(port, provider, streaming=True, guide=False):
    env = dict(os.environ, CUEFIN_KEY=SECRET, CUEFIN_BASE_URL=f"http://127.0.0.1:{port}/{provider}",
               CUEFIN_MODEL="test-model", CUEFIN_STREAM=str(int(streaming)))
    args = [str(PROBE), provider if provider in PROVIDERS else "compatible"]
    if guide:
        args.extend(["--guide", str(PICTURE)])
    result = subprocess.run(args, cwd=ROOT, capture_output=True, text=True, env=env, timeout=15)
    assert SECRET not in result.stderr + result.stdout
    assert not failures, failures
    if guide:
        assert result.returncode == 0, result
        report = json.loads(result.stdout)
        assert report == {"answer": "Click Share.", "marks": [
            {"type": "point", "screen": 1, "x": 707, "y": 131, "label": "Share"}
        ]}, report
    elif provider in PROVIDERS:
        assert result.returncode == 0 and result.stdout.strip() == ANSWER, (provider, result)
    else:
        expected = "429" if provider == "error" else "Redirect blocked"
        assert result.returncode == 1 and expected in result.stderr, result
    print("✓", provider, "stream" if streaming else "JSON", "guide" if guide else "text")


def explain_without_screen(port):
    env = dict(os.environ, CUEFIN_KEY=SECRET, CUEFIN_BASE_URL=f"http://127.0.0.1:{port}/compatible",
               CUEFIN_MODEL="test-model", CUEFIN_STREAM="1")
    command = [str(PROBE), "compatible", "--explain"]
    result = subprocess.run(command, input="How does a cache work?\n", cwd=ROOT,
                            capture_output=True, text=True, env=env, timeout=15)
    assert not failures, failures
    assert result.returncode == 0 and SECRET not in result.stderr + result.stdout, result
    assert json.loads(result.stdout) == {
        "answer": LESSON, "marks": [],
        "explanation": {"steps": [dict(step, line=line, marks=[]) for step, line in zip(STEPS, LESSON.splitlines())]}
    }
    print("✓ compatible stream visual explanation without screen")


def ask_about_video(port):
    env = dict(os.environ, CUEFIN_KEY=SECRET, CUEFIN_BASE_URL=f"http://127.0.0.1:{port}/compatible",
               CUEFIN_MODEL="test-model", CUEFIN_STREAM="1")
    command = [str(PROBE), "compatible", "--ask", str(FLIGHT)]
    count = len(requests)
    for prompt in ["", "   \n", "x" * 12001]:
        invalid = subprocess.run(command, input=prompt, cwd=ROOT, capture_output=True, text=True,
                                 env=env, timeout=15)
        assert invalid.returncode != 0 and len(requests) == count, invalid
    result = subprocess.run(command, input=EXAMPLE["question"] + "\n", cwd=ROOT,
                            capture_output=True, text=True, env=env, timeout=15)
    assert not failures, failures
    assert result.returncode == 0, result
    assert json.loads(result.stdout) == EXAMPLE["response"]
    assert len(requests) == count + 1
    print("✓ compatible stream question about a video frame")


if __name__ == "__main__":
    with ThreadingHTTPServer(("127.0.0.1", 0), Fixture) as server:
        Thread(target=server.serve_forever, daemon=True).start()
        try:
            for name in PROVIDERS:
                for enabled in (True, False):
                    run(server.server_port, name, enabled)
                    run(server.server_port, name, enabled, guide=True)
            run(server.server_port, "redirect")
            run(server.server_port, "error")
            ask_about_video(server.server_port)
            explain_without_screen(server.server_port)
            assert len(requests) == len(PROVIDERS) * 4 + 4
        finally:
            server.shutdown()
