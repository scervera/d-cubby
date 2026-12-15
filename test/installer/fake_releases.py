"""A stand-in for github.com/scervera/d-cubby/releases and its API, for the installer tests.

    python3 fake_releases.py ROOT STABLE PORT_FILE

ROOT/download/v<version>/ holds each release's assets. Serves:
  /releases/latest                    302 to /releases/tag/v<STABLE>  (like GitHub: never a pre-release)
  /releases/latest/download/<file>    302 to /releases/download/v<STABLE>/<file>
  /releases/tag/v<version>            200
  /releases/download/v<version>/<f>   the file
  /api/releases                       [{"tag_name": "v<version>", "prerelease": bool}, ...]
Writes the port it listens on to PORT_FILE.
"""
import json
import os
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROOT, STABLE, PORT_FILE = sys.argv[1], sys.argv[2], sys.argv[3]


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def send(self, status, body=b"", headers=None):
        self.send_response(status)
        for key, value in (headers or {}).items():
            self.send_header(key, value)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def do_HEAD(self):
        self.do_GET()

    def do_GET(self):
        path = self.path.split("?")[0]
        if path == "/releases/latest":
            return self.send(302, headers={"Location": f"/releases/tag/v{STABLE}"})
        if path.startswith("/releases/latest/download/"):
            name = path.rsplit("/", 1)[1]
            return self.send(302, headers={"Location": f"/releases/download/v{STABLE}/{name}"})
        if path.startswith("/releases/tag/v"):
            return self.send(200, b"ok")
        if path.startswith("/releases/download/"):
            rel = os.path.normpath(path[len("/releases/"):])
            file = os.path.join(ROOT, rel)
            if rel.startswith("..") or not os.path.isfile(file):
                return self.send(404, b"Not Found")
            with open(file, "rb") as f:
                return self.send(200, f.read())
        if path == "/api/releases":
            versions = sorted(d[1:] for d in os.listdir(os.path.join(ROOT, "download")))
            body = json.dumps([{"tag_name": f"v{v}", "prerelease": "-" in v} for v in versions], indent=2)
            return self.send(200, body.encode(), {"Content-Type": "application/json"})
        return self.send(404, b"Not Found")


server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
with open(PORT_FILE, "w") as f:
    f.write(str(server.server_address[1]))
server.serve_forever()
