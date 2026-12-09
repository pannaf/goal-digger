#!/usr/bin/env python3
"""Serve the labeling tool and save annotations.json straight to disk.

    python3 label_server.py      # then open http://localhost:8000
"""
import http.server, socketserver, os, sys

SUBDIR = sys.argv[1] if len(sys.argv) > 1 else "label"
DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), SUBDIR)
PORT = 8000


class Handler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a, **k):
        super().__init__(*a, directory=DIR, **k)

    def do_POST(self):
        targets = {"/save": "annotations.json", "/review": "review_status.json"}
        if self.path in targets:
            n = int(self.headers.get("Content-Length", 0))
            body = self.rfile.read(n)
            with open(os.path.join(DIR, targets[self.path]), "wb") as f:
                f.write(body)
            self.send_response(200)
            self.send_header("Access-Control-Allow-Origin", "*")
            self.end_headers()
            self.wfile.write(b"ok")
        else:
            self.send_response(404)
            self.end_headers()

    def log_message(self, *a):
        pass   # quiet


socketserver.TCPServer.allow_reuse_address = True
with socketserver.TCPServer(("", PORT), Handler) as httpd:
    print(f"Labeler at http://localhost:{PORT}  (serving {DIR})")
    httpd.serve_forever()
