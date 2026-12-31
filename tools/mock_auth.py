#!/usr/bin/env python3
"""Local stand-in for the Microsoft, Xbox and Minecraft sign-in services. FOR TESTS ONLY.

    python3 tools/mock_auth.py [--port N] [--scenario NAME] [--interval S] [--tls] [--exit-with-parent]

Every token, code, name and id is made up, nothing is sent anywhere, and it listens on 127.0.0.1
only. The game talks to it only when built with TEST_ENDPOINTS. All services share one base URL,
http://127.0.0.1:PORT. Each request is checked for the content type, fields and tokens that the real
services need. A wrong one gets 400 {"error": "mock_rejected", "reason": ...}.

Start: prints "port N" (and "tls-port N" with --tls), then "ready". Without --port the system picks.

Scenarios (N counts, ENDPOINT is one of the names in ENDPOINTS below):
    owner                    everything works, the code is approved at the first poll
    pending[:N]              N polls (2) say authorization_pending, then as owner
    pending_forever          the player never approves
    slow_down                the first poll says slow_down, then as owner
    declined                 the player declines in the browser
    expired                  the code expires
    invalid_client           Microsoft does not know the app
    no_xbox_profile          XSTS refuses with XErr 2148916233
    country                  XErr 2148916235
    adult_check              XErr 2148916236
    child                    XErr 2148916238
    app_not_approved         both Minecraft logins answer 403
    rate_limited             both Minecraft logins answer 429
    not_owned                no entitlements and no profile
    bedrock_only             entitlements, but not for the Java Edition, and no profile
    no_profile               owns the game, profile answers 404
    refresh_revoked          the refresh_token grant says invalid_grant, a new sign-in works
    unauthorized[:N]         the first N (1) requests with a Minecraft token answer 401
    server_errors[:N[:ENDPOINT]]  the first N (2) requests answer 503 with HTML, then as owner
    launcher_login_fails     launcher/login answers 500, login_with_xbox works
    truncated_json[:ENDPOINT]     answers 200 with JSON that stops half way
    offline[:ENDPOINT]       closes connections without an answer

Control: POST /mock/scenario with the name as plain text or {"scenario": NAME} switches and resets all
counters and the log. GET /mock/log lists the sign-in requests seen since then. GET /mock/stats counts
connections and requests since the start. POST /mock/stop ends the server.
/test/... are badly behaved pages for test/t_http.s.
"""
import argparse
import gzip
import json
import os
import re
import socket
import ssl
import struct
import subprocess
import sys
import tempfile
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qsl

SCOPE = "XboxLive.signin offline_access"
UHS = "1234567890123456789"
XUID = "2535400000000000"
PROFILE = {"id": "00000000000040008000000000000001", "name": "MockPlayer", "skins": [], "capes": []}
ENDPOINTS = {
    "/consumers/oauth2/v2.0/devicecode": ("POST", "devicecode"),
    "/consumers/oauth2/v2.0/token": ("POST", "token"),
    "/user/authenticate": ("POST", "xbox"),
    "/xsts/authorize": ("POST", "xsts"),
    "/launcher/login": ("POST", "launcher_login"),
    "/authentication/login_with_xbox": ("POST", "login_with_xbox"),
    "/entitlements/mcstore": ("GET", "entitlements"),
    "/minecraft/profile": ("GET", "profile"),
}
NAMES = {name for _, name in ENDPOINTS.values()}
XERR = {"no_xbox_profile": 2148916233, "country": 2148916235, "adult_check": 2148916236, "child": 2148916238}
SCENARIOS = {
    "owner", "pending", "pending_forever", "slow_down", "declined", "expired", "invalid_client",
    "app_not_approved", "rate_limited", "not_owned", "bedrock_only", "no_profile", "refresh_revoked",
    "unauthorized", "server_errors", "launcher_login_fails", "truncated_json", "offline",
} | set(XERR)


class Rejected(Exception):
    """The request is not what the real service expects."""


def need(ok, reason):
    if not ok:
        raise Rejected(reason)


class Mock:
    """The scenario and everything counted since it was set."""

    def __init__(self, args):
        self.lock = threading.RLock()
        self.interval = args.interval
        self.code_lifetime = args.code_lifetime
        self.token_lifetime = args.token_lifetime
        self.connections = self.requests = self.tls_connections = self.tls_requests = self.cached = 0
        self.issued = 0
        self.port = self.tls_port = 0
        self.set_scenario(args.scenario)

    def set_scenario(self, text):
        name, *rest = text.strip().split(":")
        need(name in SCENARIOS, "unknown scenario %r" % name)
        count, target = None, None
        for part in rest:
            if part.isdigit():
                count = int(part)
            else:
                need(part in NAMES, "unknown endpoint %r" % part)
                target = part
        with self.lock:
            self.text, self.name, self.target = text.strip(), name, target
            self.left = count if count is not None else {"pending": 2, "server_errors": 2, "unauthorized": 1}.get(name, 0)
            self.log = []
            self.codes = {}         # device code -> client id, wait and time of the last poll
            self.tokens = {}        # token -> kind, for those that live for one sign-in only

    def issue(self, kind):
        self.issued += 1
        token = "mock-%s-%d" % (kind, self.issued)
        self.tokens[token] = kind
        return token

    def is_issued(self, token, kind):
        # Saved tokens may come from an earlier scenario or run, so those count by their shape
        if kind in ("refresh", "minecraft"):
            return re.fullmatch(r"mock-%s-\d+" % kind, token) is not None
        return self.tokens.get(token) == kind

    # ----- checks ------------------------------------------------------------------------------

    @staticmethod
    def form(headers, body, fields):
        kind = headers.get("Content-Type", "").split(";")[0].strip().lower()
        need(kind == "application/x-www-form-urlencoded", "Content-Type must be application/x-www-form-urlencoded, not %r" % kind)
        try:
            pairs = parse_qsl(body.decode("ascii"), keep_blank_values=True, strict_parsing=True)
        except ValueError as e:
            raise Rejected("bad form: %s" % e)
        need(len(dict(pairs)) == len(pairs), "a form field appears twice")
        form = dict(pairs)
        if fields is not None:
            need(set(form) == set(fields), "form fields must be %s, not %s" % (sorted(fields), sorted(form)))
            need(all(form.values()), "empty form field")
        return form

    @staticmethod
    def json(headers, body):
        kind = headers.get("Content-Type", "").split(";")[0].strip().lower()
        need(kind == "application/json", "Content-Type must be application/json, not %r" % kind)
        try:
            value = json.loads(body.decode("utf-8"))
        except ValueError as e:
            raise Rejected("bad JSON: %s" % e)
        need(isinstance(value, dict), "the body must be a JSON object")
        return value

    def xbl3(self, text):
        m = re.fullmatch(r"XBL3\.0 x=([^;]+);(.+)", text if isinstance(text, str) else "")
        need(m, "identity must look like XBL3.0 x=<uhs>;<token>")
        need(m.group(1) == UHS, "wrong uhs")
        need(self.is_issued(m.group(2), "xsts"), "not an XSTS token from this sign-in")

    def bearer(self, headers, body):
        m = re.fullmatch(r"Bearer (\S+)", headers.get("Authorization", ""))
        need(m, "Authorization must be Bearer <token>")
        need(self.is_issued(m.group(1), "minecraft"), "not a Minecraft token")
        need(not body, "a GET has no body")

    # ----- services: each returns (status, JSON value) -------------------------------------------

    def devicecode(self, headers, body):
        form = self.form(headers, body, ["client_id", "scope"])
        need(form["scope"] == SCOPE, "scope must be %r" % SCOPE)
        if self.name == "invalid_client":
            return 401, {"error": "invalid_client", "error_description": "AADSTS7000218: mock"}
        code = self.issue("device")
        self.codes[code] = {"client": form["client_id"], "wait": self.interval, "last": time.monotonic()}
        return 200, {
            "user_code": "MOCK2345", "device_code": code, "verification_uri": "https://www.microsoft.com/link",
            "expires_in": self.code_lifetime, "interval": self.interval,
            "message": "To sign in, use a web browser to open the page https://www.microsoft.com/link and enter the code MOCK2345 to authenticate.",
        }

    def token(self, headers, body):
        form = self.form(headers, body, None)
        grant = form.get("grant_type")
        if grant == "refresh_token":
            self.form(headers, body, ["grant_type", "client_id", "refresh_token", "scope"])
            need(form["scope"] == SCOPE, "scope must be %r" % SCOPE)
            need(self.is_issued(form["refresh_token"], "refresh"), "not a refresh token")
            if self.name == "invalid_client":
                return 401, {"error": "invalid_client", "error_description": "AADSTS7000218: mock"}
            if self.name == "refresh_revoked":
                return 400, {"error": "invalid_grant", "error_description": "AADSTS70000: mock"}
            return 200, self.ms_tokens()
        need(grant == "urn:ietf:params:oauth:grant-type:device_code", "unknown grant_type %r" % grant)
        self.form(headers, body, ["grant_type", "client_id", "device_code"])
        code = self.codes.get(form["device_code"])
        need(code, "unknown device_code")
        need(code["client"] == form["client_id"], "client_id is not the one that asked for the code")
        now = time.monotonic()
        early, code["last"] = now - code["last"] < 0.8 * code["wait"], now
        need(not early, "polled sooner than the interval of %g s" % code["wait"])
        if self.name == "declined":
            return 400, {"error": "authorization_declined", "error_description": "AADSTS70018: mock"}
        if self.name == "expired":
            return 400, {"error": "expired_token", "error_description": "AADSTS70020: mock"}
        if self.name == "slow_down" and not code.get("slowed"):
            code["slowed"] = True
            code["wait"] += 5
            return 400, {"error": "slow_down"}
        if self.name == "pending_forever" or self.name == "pending" and self.left > 0:
            self.left -= 1
            return 400, {"error": "authorization_pending", "error_description": "AADSTS70016: mock"}
        del self.codes[form["device_code"]]
        return 200, self.ms_tokens()

    def ms_tokens(self):
        return {"token_type": "Bearer", "scope": SCOPE, "expires_in": 3600,
                "access_token": self.issue("ms"), "refresh_token": self.issue("refresh")}

    def xbox(self, headers, body):
        v = self.json(headers, body)
        ticket = v.get("Properties", {}).get("RpsTicket") if isinstance(v.get("Properties"), dict) else None
        need(isinstance(ticket, str) and ticket.startswith("d="), "RpsTicket must start with d=")
        need(self.is_issued(ticket[2:], "ms"), "RpsTicket is not the Microsoft access token")
        need(v == {"Properties": {"AuthMethod": "RPS", "SiteName": "user.auth.xboxlive.com", "RpsTicket": ticket},
                   "RelyingParty": "http://auth.xboxlive.com", "TokenType": "JWT"}, "wrong user/authenticate fields")
        return 200, self.xbox_token("xbl", {"uhs": UHS})

    def xsts(self, headers, body):
        v = self.json(headers, body)
        tokens = v.get("Properties", {}).get("UserTokens") if isinstance(v.get("Properties"), dict) else None
        need(isinstance(tokens, list) and len(tokens) == 1 and isinstance(tokens[0], str), "UserTokens must hold one token")
        need(self.is_issued(tokens[0], "xbl"), "UserTokens does not hold the Xbox Live token")
        need(v == {"Properties": {"SandboxId": "RETAIL", "UserTokens": tokens},
                   "RelyingParty": "rp://api.minecraftservices.com/", "TokenType": "JWT"}, "wrong xsts/authorize fields")
        if self.name in XERR:
            return 401, {"Identity": "0", "XErr": XERR[self.name], "Message": "", "Redirect": "https://start.ui.xboxlive.com/mock"}
        return 200, self.xbox_token("xsts", {"uhs": UHS, "xid": XUID})

    def xbox_token(self, kind, claims):
        return {"IssueInstant": "2026-01-01T00:00:00.0000000Z", "NotAfter": "2036-01-01T00:00:00.0000000Z",
                "Token": self.issue(kind), "DisplayClaims": {"xui": [claims]}}

    def launcher_login(self, headers, body):
        v = self.json(headers, body)
        need(set(v) == {"xtoken", "platform"} and v["platform"] == "PC_LAUNCHER", "launcher/login needs xtoken and platform PC_LAUNCHER")
        self.xbl3(v["xtoken"])
        if self.name == "launcher_login_fails":
            return 500, {"path": "/launcher/login", "error": "INTERNAL_SERVER_ERROR"}
        return self.minecraft_login("/launcher/login")

    def login_with_xbox(self, headers, body):
        v = self.json(headers, body)
        need(set(v) == {"identityToken"}, "login_with_xbox needs identityToken only")
        self.xbl3(v["identityToken"])
        return self.minecraft_login("/authentication/login_with_xbox")

    def minecraft_login(self, path):
        if self.name == "app_not_approved":
            return 403, {"path": path, "error": "FORBIDDEN", "errorMessage": "Invalid app registration, see https://aka.ms/AppRegInfo for more information"}
        if self.name == "rate_limited":
            return 429, {"path": path, "error": "TOO_MANY_REQUESTS"}
        return 200, {"username": "00000000-0000-4000-8000-00000000000a", "roles": [], "metadata": {},
                     "access_token": self.issue("minecraft"), "expires_in": self.token_lifetime, "token_type": "Bearer"}

    def unauthorized(self):
        if self.name == "unauthorized" and self.left > 0:
            self.left -= 1
            return True
        return False

    def entitlements(self, headers, body):
        self.bearer(headers, body)
        if self.unauthorized():
            return 401, {"path": "/entitlements/mcstore", "error": "UNAUTHORIZED"}
        names = {"not_owned": [], "bedrock_only": ["product_minecraft_bedrock", "game_minecraft_bedrock"]}.get(
            self.name, ["product_minecraft", "game_minecraft"])
        return 200, {"items": [{"name": n, "signature": "mock"} for n in names], "signature": "mock", "keyId": "1"}

    def profile(self, headers, body):
        self.bearer(headers, body)
        if self.unauthorized():
            return 401, {"path": "/minecraft/profile", "error": "UNAUTHORIZED"}
        if self.name in ("not_owned", "bedrock_only", "no_profile"):
            return 404, {"path": "/minecraft/profile", "error": "NOT_FOUND", "errorMessage": "mock"}
        return 200, PROFILE

    def answer(self, method, path, headers, body):
        """-> status, content type, bytes. Status 0 means: close the connection."""
        with self.lock:
            want, name = ENDPOINTS[path]
            entry = {"n": len(self.log) + 1, "time": round(time.time(), 3), "scenario": self.text, "endpoint": name,
                     "method": method, "path": path, "headers": dict(headers.items()), "body": body.decode("utf-8", "replace")}
            self.log.append(entry)
            here = self.target in (None, name)
            kind, text = "application/json", None
            if self.name == "offline" and here:
                status = 0
            elif self.name == "server_errors" and here and self.left > 0:
                self.left -= 1
                status, kind, text = 503, "text/html", "<html><body>Service unavailable (mock)</body></html>"
            else:
                try:
                    need(method == want, "%s must be %s" % (path, want))
                    need("Cookie" not in headers, "unexpected cookie")
                    need(want == "GET" or "Authorization" not in headers, "unexpected Authorization")
                    status, value = getattr(self, name)(headers, body)
                except Rejected as e:
                    entry["reason"] = str(e)
                    status, value = 400, {"error": "mock_rejected", "reason": str(e)}
                text = json.dumps(value)
                if self.name == "truncated_json" and here and status == 200:
                    text = text[:len(text) // 2]
            entry["status"] = status
            return status, kind, (text or "").encode()


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    server_version = "mock-auth"
    sys_version = ""
    timeout = 60

    def log_message(self, *args):
        pass

    def do_GET(self):
        mock = self.server.mock
        with mock.lock:
            if self.server.tls:
                mock.tls_requests += 1
            else:
                mock.requests += 1
        try:
            body = self.rfile.read(int(self.headers.get("Content-Length") or 0))
            path = self.path
            if path.startswith("/mock/"):
                self.control(mock, path, body)
            elif path.startswith("/test/"):
                self.misbehave(mock, path, body)
            elif path in ENDPOINTS:
                status, kind, data = mock.answer(self.command, path, self.headers, body)
                if status:
                    self.reply(status, data, kind)
                else:
                    self.reset()
            else:
                self.reply(404, {"error": "mock_rejected", "reason": "no such path"})
        except (ConnectionError, ssl.SSLError, socket.timeout):
            self.close_connection = True

    do_POST = do_PUT = do_DELETE = do_HEAD = do_GET

    def reply(self, status, data, kind="application/json", headers=()):
        if not isinstance(data, bytes):
            data = json.dumps(data).encode()
        self.send_response(status)
        if status != 204:
            self.send_header("Content-Type", kind)
            self.send_header("Content-Length", str(len(data)))
        for name, value in headers:
            self.send_header(name, value)
        self.end_headers()
        self.wfile.write(data)

    def reset(self):
        """Ends the connection with RST instead of an answer."""
        self.close_connection = True
        self.connection.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack("ii", 1, 0))
        self.rfile.close()
        self.connection.close()

    def control(self, mock, path, body):
        if path == "/mock/log":
            with mock.lock:
                self.reply(200, mock.log)
        elif path == "/mock/stats":
            with mock.lock:
                self.reply(200, {k: getattr(mock, k) for k in ("connections", "requests", "tls_connections", "tls_requests")})
        elif path == "/mock/scenario" and self.command == "POST":
            text = body.decode("utf-8", "replace")
            try:
                if text.lstrip().startswith("{"):
                    text = str(json.loads(text).get("scenario"))
                mock.set_scenario(text)
            except (ValueError, Rejected) as e:
                self.reply(400, {"error": "mock_rejected", "reason": str(e)})
            else:
                self.reply(200, {"scenario": mock.text})
        elif path == "/mock/scenario":
            self.reply(200, {"scenario": mock.text})
        elif path == "/mock/stop" and self.command == "POST":
            self.reply(200, {"stopped": True})
            threading.Timer(0.05, os._exit, [0]).start()
        else:
            self.reply(404, {"error": "mock_rejected", "reason": "no such control"})

    def misbehave(self, mock, path, body):
        _, _, what, *rest = path.split("/")
        text = "text/plain"
        if what == "echo":
            lines = ["%s %s" % (self.command, path)] + ["%s: %s" % h for h in self.headers.items()]
            self.reply(200, "\n".join(lines).encode() + b"\n\n" + body, text)
        elif what == "status":
            self.reply(int(rest[0]), b"status page", text)
        elif what == "redirect":            # /test/redirect/<code>/<where>
            to = {"same": "/test/echo", "host": "http://localhost:%d/test/echo" % mock.port,
                  "port": "http://127.0.0.1:%d/test/echo" % mock.tls_port, "scheme": "https://127.0.0.1:%d/test/echo" % mock.tls_port,
                  "loop": path}[rest[1]]
            self.reply(int(rest[0]), b"redirect page", text, [("Location", to)])
        elif what == "hang":
            time.sleep(30)
        elif what == "drip":                # never silent for long, never done
            self.send_response(200)
            self.send_header("Content-Type", text)
            self.send_header("Content-Length", "1000")
            self.end_headers()
            for _ in range(300):
                self.wfile.write(b".")
                time.sleep(0.1)
        elif what == "size":
            self.reply(200, b"x" * int(rest[0]), "application/octet-stream")
        elif what == "endless":
            self.send_response(200)
            self.send_header("Content-Type", "application/octet-stream")
            self.send_header("Transfer-Encoding", "chunked")
            self.end_headers()
            while True:
                self.wfile.write(b"10000\r\n" + b"x" * 65536 + b"\r\n")
        elif what == "bomb":                # 64 MB in 64 KB
            self.reply(200, gzip.compress(bytes(64 << 20)), text, [("Content-Encoding", "gzip")])
        elif what == "reset":
            self.reset()
        elif what == "truncated":
            self.close_connection = True
            self.send_response(200)
            self.send_header("Content-Type", text)
            self.send_header("Content-Length", "100")
            self.end_headers()
            self.wfile.write(b"only this")
        elif what == "garbage":
            self.close_connection = True
            self.wfile.write(b"\x00\x01\x02 this is not HTTP\r\n\r\n")
        elif what == "cookie":
            self.reply(200, b"cookie set", text, [("Set-Cookie", "mock=1; Path=/; Max-Age=3600")])
        elif what == "cached":
            with mock.lock:
                mock.cached += 1
                n = mock.cached
            self.reply(200, b"copy %d" % n, text, [("Cache-Control", "public, max-age=3600"), ("ETag", '"mock"')])
        elif what == "login":
            self.reply(401, b"who are you", text, [("WWW-Authenticate", 'Basic realm="mock"')])
        else:
            self.reply(404, b"no such test page", text)


class Server(ThreadingHTTPServer):
    daemon_threads = True
    tls = None

    def __init__(self, port, mock, tls=None):
        self.mock, self.tls = mock, tls
        super().__init__(("127.0.0.1", port), Handler)

    def server_bind(self):
        # HTTPServer's own version looks up the host name
        socket.socket.setsockopt(self.socket, socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        self.socket.bind(self.server_address)
        self.server_address = self.socket.getsockname()
        self.server_name, self.server_port = self.server_address

    def finish_request(self, request, client_address):
        with self.mock.lock:
            if self.tls:
                self.mock.tls_connections += 1
            else:
                self.mock.connections += 1
        if self.tls:                    # here, in the connection's own thread
            request.settimeout(10)
            request = self.tls.wrap_socket(request, server_side=True)
        super().finish_request(request, client_address)

    def handle_error(self, request, client_address):
        if not isinstance(sys.exc_info()[1], OSError):
            super().handle_error(request, client_address)


def self_signed():
    """A server context with a new certificate for 127.0.0.1 that only lacks a trusted issuer."""
    with tempfile.TemporaryDirectory() as d:
        cert, key = os.path.join(d, "cert.pem"), os.path.join(d, "key.pem")
        subprocess.run(["/usr/bin/openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "30",
                        "-subj", "/CN=127.0.0.1", "-addext", "subjectAltName=IP:127.0.0.1",
                        "-addext", "extendedKeyUsage=serverAuth", "-keyout", key, "-out", cert],
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.load_cert_chain(cert, key)
        return context


def check_tls(mock):
    """The HTTPS side works for a client that skips the trust check, so a refusal means distrust."""
    context = ssl.create_default_context()
    context.check_hostname = False
    context.verify_mode = ssl.CERT_NONE
    with socket.create_connection(("127.0.0.1", mock.tls_port), 5) as s, context.wrap_socket(s) as t:
        t.sendall(b"GET /test/echo HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n")
        if not t.recv(100).startswith(b"HTTP/1.1 200"):
            sys.exit("mock_auth: the HTTPS side does not work")


def watch_parent():
    parent = os.getppid()
    while os.getppid() == parent:
        time.sleep(0.2)
    os._exit(0)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--port", type=int, default=0)
    p.add_argument("--scenario", default="owner")
    p.add_argument("--interval", type=int, default=1, help="seconds between polls (1)")
    p.add_argument("--code-lifetime", type=int, default=900, help="seconds until the code expires (900)")
    p.add_argument("--token-lifetime", type=int, default=86400, help="expires_in of the Minecraft token (86400)")
    p.add_argument("--tls", action="store_true", help="also serve HTTPS with a self-signed certificate")
    p.add_argument("--exit-with-parent", action="store_true", help="stop when the starting process ends")
    args = p.parse_args()
    try:
        mock = Mock(args)
    except Rejected as e:
        p.error(str(e))
    print("mock_auth: FOR TESTS ONLY. Fake sign-in services with made-up data, on this Mac only.", flush=True)
    server = Server(args.port, mock)
    mock.port = server.server_port
    print("port %d" % mock.port, flush=True)
    if args.exit_with_parent:
        threading.Thread(target=watch_parent, daemon=True).start()
    if args.tls:
        tls = Server(0, mock, self_signed())
        mock.tls_port = tls.server_port
        threading.Thread(target=tls.serve_forever, daemon=True).start()
        check_tls(mock)
        print("tls-port %d" % mock.tls_port, flush=True)
    print("ready", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
