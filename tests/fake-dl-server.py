"""Fake dl.edevsh.com for the tests: serves files from a folder, checks the Pro bearer key.

Usage: python3 -I fake-dl-server.py <root> <port-file>. Key "good" unlocks Pro, "down" answers 503,
anything else 403. Writes the port it listens on to <port-file>.
"""
import http.server
import sys

ROOT, PORT_FILE = sys.argv[1], sys.argv[2]


class Handler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a, **kw):
        super().__init__(*a, directory=ROOT, **kw)

    def log_message(self, *a):
        pass

    def do_GET(self):
        if self.path.startswith("/v1/pro/") and self.path.endswith(".zip"):
            auth = self.headers.get("Authorization", "")
            if not auth:
                return self.send_error(401)
            key = auth.removeprefix("Bearer ")
            if key == "down":
                return self.send_error(503)
            if key != "good":
                return self.send_error(403)
        return super().do_GET()


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
with open(PORT_FILE, "w") as f:
    f.write(str(server.server_address[1]))
server.serve_forever()
