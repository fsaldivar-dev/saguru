#!/usr/bin/env python3
"""A small HTTPS server with a certificate nobody trusts, for tests/network/fidelity.m.

    server.py <port> <cert.pem> <key.pem>

/plain      200 "hello"
/redirect   302 to /plain
/auth       401 until it gets Basic user:pass, then 200 "secret"
/cookie     sets a cookie; /cookie/echo answers with the Cookie header it was sent
"""
import base64, http.server, ssl, sys

class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *args): pass
    def answer(self, status, body=b"", headers=()):
        self.send_response(status)
        for key, value in headers: self.send_header(key, value)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
    def do_GET(self):
        if self.path == "/plain": self.answer(200, b"hello")
        elif self.path == "/redirect": self.answer(302, headers=[("Location", "/plain")])
        elif self.path == "/auth":
            if self.headers.get("Authorization") == "Basic " + base64.b64encode(b"user:pass").decode(): self.answer(200, b"secret")
            else: self.answer(401, headers=[("WWW-Authenticate", 'Basic realm="saguru"')])
        elif self.path == "/cookie": self.answer(200, b"set", headers=[("Set-Cookie", "taste=mint; Path=/")])
        elif self.path == "/cookie/echo": self.answer(200, (self.headers.get("Cookie") or "none").encode())
        else: self.answer(404)

server = http.server.ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), Handler)
context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
context.load_cert_chain(sys.argv[2], sys.argv[3])
server.socket = context.wrap_socket(server.socket, server_side=True)
server.serve_forever()
