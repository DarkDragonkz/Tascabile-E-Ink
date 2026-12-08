#!/usr/bin/env python3
"""Network Gateway di prova per l'emulatore (FAKEGW=1 in emu-iso.sh).

Risponde come il gateway vero (/healthz, /v1/status, /v1/sources/{id}/fetch e
/v1/sources/{id}/image) ma con contenuti generati qui: sei serie di prova per
la fonte Read Comics Online, con pagine e copertine disegnate da ImageMagick.
Nessuna richiesta esce verso la fonte vera.

Uso:  python3 fake_gateway.py DIR      (DIR: certificati, immagini, controlli)
Indirizzo per Tascabile: https://gateway.prova.test:8443 (risolto in 127.0.0.1
da scripts/provagw.c, caricata solo nel processo di KOReader); token in DIR/token.

Controlli (file in DIR, letti a ogni richiesta):
  delay        secondi di attesa per ogni immagine (per vedere l'avanzamento)
  images_false /v1/status dice images:false per readcomicsonline
  down503      ogni rotta /v1 risponde 503 {"error":"UPSTREAM_UNAVAILABLE"}
  broken       elenco di URL d'immagine (uno per riga) che rispondono 404
Registro delle richieste (senza token) in DIR/requests.log.

AniList di prova (nessuna richiesta esce verso AniList):
  POST /v1/anilist/login, GET /v1/anilist/login/{code}: il QR (contratto proposto in
  docs/GATEWAY.md); il codice risulta approvato alla seconda domanda, oppure subito se
  esiste DIR/anilist_approve. Il token di prova è in DIR/anilist_token.
  graphql.anilist.co arriva qui (provagw.c): Viewer, MediaListCollection, MediaList,
  SaveMediaListEntry, ricerca e Media; la lista sta in DIR/anilist.json.
Anche readcomicsonline.ru e cdn.readcomicsonline.ru arrivano qui (provagw.c): una
richiesta diretta alla fonte riceve 403 con `cf-mitigated: challenge`, come il sito
vero, e nessuna richiesta raggiunge la fonte reale.
"""
import hashlib
import json
import os
import re
import secrets
import ssl
import subprocess
import sys
import threading
import time
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

DIR = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else "/tmp/fakegw")
HOST = "gateway.prova.test"
PORT = int(os.environ.get("FAKEGW_PORT", "8443"))
SITE = "https://readcomicsonline.ru"
CDN = "https://cdn.readcomicsonline.ru"

SERIES = [
    ("prova-alfa", "Alfa di prova", "Ongoing", "Studio Prova", ["Action", "Prova"]),
    ("prova-beta", "Beta di prova", "Completed", "Studio Prova", ["Drama", "Prova"]),
    ("prova-gamma", "Gamma di prova", "Ongoing", "Redazione Test", ["Sci-Fi"]),
    ("prova-delta", "Delta di prova", "Ongoing", "Redazione Test", ["Fantasy"]),
    ("prova-epsilon", "Epsilon di prova", "Completed", "Studio Prova", ["Humor"]),
    ("prova-zeta", "Zeta di prova", "Ongoing", "Redazione Test", ["Mystery"]),
]
ANILIST_HOST = "graphql.anilist.co"
ANILIST_MEDIA = {
    30002: {"title": "Berserk", "chapters": None, "format": "MANGA"},
    30013: {"title": "One Piece", "chapters": None, "format": "MANGA"},
    30656: {"title": "Vagabond", "chapters": 327, "format": "MANGA"},
    85486: {"title": "Romanzo di prova", "chapters": None, "format": "NOVEL"},
}
ANILIST_LIST = {
    "30002": {"status": "CURRENT", "progress": 3},
    "30013": {"status": "PLANNING", "progress": 0},
    "30656": {"status": "PAUSED", "progress": 12},
    "85486": {"status": "CURRENT", "progress": 1},
}
QR_CODES = {}
CHAPTERS = 6
PAGES = 8
DATES = ["Dec 1, 2026", "Dec 2, 2026", "Dec 3, 2026", "Dec 4, 2026", "Dec 5, 2026", "Dec 6, 2026"]
LOCK = threading.RLock()


def log(line):
    with LOCK, open(os.path.join(DIR, "requests.log"), "a") as f:
        f.write(time.strftime("%H:%M:%S ") + line + "\n")


def flag(name):
    return os.path.exists(os.path.join(DIR, name))


def read_flag(name, default=""):
    try:
        with open(os.path.join(DIR, name)) as f:
            return f.read().strip()
    except OSError:
        return default


def setup():
    os.makedirs(os.path.join(DIR, "img"), exist_ok=True)
    tok = os.path.join(DIR, "token")
    if not os.path.exists(tok):
        with open(tok, "w") as f:
            f.write(secrets.token_hex(32))
    atok = os.path.join(DIR, "anilist_token")
    if not os.path.exists(atok):
        with open(atok, "w") as f:
            f.write("eyJhbGciOiJub25lIn0.eyJzdWIiOiJwcm92YSJ9." + secrets.token_hex(24))
    if not os.path.exists(os.path.join(DIR, "anilist.json")):
        with open(os.path.join(DIR, "anilist.json"), "w") as f:
            json.dump(ANILIST_LIST, f)
    ext = os.path.join(DIR, "ext.cnf")
    if os.path.exists(ext) and ANILIST_HOST not in open(ext).read():
        os.remove(os.path.join(DIR, "server.crt"))  # certificate from before AniList: made again
    if not os.path.exists(os.path.join(DIR, "server.crt")):
        run = lambda *a: subprocess.run(a, cwd=DIR, check=True, capture_output=True)
        run("openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "30",
            "-keyout", "ca.key", "-out", "ca.crt", "-subj", "/CN=Tascabile prova CA")
        run("openssl", "req", "-newkey", "rsa:2048", "-nodes", "-keyout", "server.key",
            "-out", "server.csr", "-subj", "/CN=" + HOST)
        with open(os.path.join(DIR, "ext.cnf"), "w") as f:
            f.write("subjectAltName=DNS:%s,DNS:readcomicsonline.ru,DNS:cdn.readcomicsonline.ru,DNS:graphql.anilist.co\n"
                    "basicConstraints=CA:FALSE\n" % HOST)
        run("openssl", "x509", "-req", "-in", "server.csr", "-CA", "ca.crt", "-CAkey", "ca.key",
            "-CAcreateserial", "-out", "server.crt", "-days", "30", "-extfile", "ext.cnf")
    # bundle for KOReader: the emulator's own CAs plus the test CA
    ko_bundle = os.environ.get("KO_CA_BUNDLE")
    if ko_bundle and os.path.exists(ko_bundle):
        with open(ko_bundle) as a, open(os.path.join(DIR, "ca.crt")) as b, \
                open(os.path.join(DIR, "bundle.crt"), "w") as out:
            out.write(a.read() + "\n" + b.read())


def image(kind, slug, chapter=0, page=0):
    """Generated image (jpg), cached."""
    name = "%s-%s-%s-%s.jpg" % (kind, slug, chapter, page)
    path = os.path.join(DIR, "img", name)
    if not os.path.exists(path):
        title = next((s[1] for s in SERIES if s[0] == slug), slug)
        if kind == "cover":
            size, label, bg = "500x750", "%s\\n\\nCOPERTINA DI PROVA" % title, "#3a6ea5"
        else:
            size, label, bg = "1000x1500", "%s\\n\\nNumero %d\\nPagina %d di %d\\n\\nCONTENUTO DI PROVA" % (
                title, chapter, page, PAGES), "#f4f1ea" if page % 2 else "#e6eef5"
        fill = "white" if kind == "cover" else "#222222"
        subprocess.run(["convert", "-size", size, "xc:" + bg, "-fill", fill, "-gravity", "center",
                        "-pointsize", "54" if kind == "cover" else "72", "-annotate", "0", label,
                        "-quality", "80", path], check=True, capture_output=True)
    with open(path, "rb") as f:
        return f.read()


def cover_url(slug):
    return "%s/uploads/manga/%s/cover/cover_250x350.jpg" % (CDN, slug)


def grid(items, has_next):
    cards = "".join(
        '<div class="group relative"><a href="%s/comic/%s"><img src="%s" alt="%s"></a>'
        '<a href="%s/comic/%s">%s</a></div>' % (SITE, s[0], cover_url(s[0]), s[1], SITE, s[0], s[1])
        for s in items)
    nxt = '<a rel="next" href="?page=2">Next</a>' if has_next else ""
    return "<html><body><main>%s</main>%s</body></html>" % (cards, nxt)


def series_page(s):
    slug, title, status, author, genres = s
    chapters = "".join(
        '<a class="flex justify-between" href="%s/comic/%s/%d"><span class="text-brand-400">#%d</span>'
        '<span>%s</span></a>' % (SITE, slug, n, n, DATES[n - 1]) for n in range(CHAPTERS, 0, -1))
    genre_links = "".join('<a href="%s/comic-list/category/%s">%s</a>' % (SITE, g.lower(), g) for g in genres)
    return ('<html><body><h1>%s</h1><img src="%s"><span class="rounded-full">%s</span>'
            '<span>Author:</span> <a href="#">%s</a>%s'
            '<p class="leading-relaxed">Serie generata per le prove di Tascabile E-Ink: %d numeri di %d '
            'pagine disegnate dal gateway di prova. Nessun contenuto reale.</p>%s</body></html>') % (
        title, cover_url(slug), status, author, genre_links, CHAPTERS, PAGES, chapters)


def chapter_page(slug, n):
    imgs = "".join('<img src="%s/uploads/manga/%s/chapters/%d/%02d.jpg">' % (CDN, slug, n, p)
                   for p in range(1, PAGES + 1))
    return '<html><body><div id="reader-all">%s</div></body></html>' % imgs


def fetch_site(target):
    u = urllib.parse.urlparse(target)
    q = urllib.parse.parse_qs(u.query)
    page = int((q.get("page") or ["1"])[0] or 1)
    if u.path == "/comic-list":
        return 200, grid(SERIES if page == 1 else [], False)
    if u.path == "/advanced-search":
        name = (q.get("name") or [""])[0].lower()
        found = [s for s in SERIES if name in s[1].lower() or name in s[0]]
        return 200, grid(found if page == 1 else [], False)
    m = re.match(r"^/comic/([\w.-]+)/?$", u.path)
    if m:
        s = next((s for s in SERIES if s[0] == m.group(1)), None)
        return (200, series_page(s)) if s else (404, "not found")
    m = re.match(r"^/comic/([\w.-]+)/(\d+)/?$", u.path)
    if m and any(s[0] == m.group(1) for s in SERIES) and 1 <= int(m.group(2)) <= CHAPTERS:
        return 200, chapter_page(m.group(1), int(m.group(2)))
    return 404, "not found"


def anilist_media(mid):
    m = ANILIST_MEDIA.get(int(mid))
    if not m:
        return None
    return {"id": int(mid), "format": m["format"], "status": "RELEASING", "chapters": m["chapters"],
            "countryOfOrigin": "JP", "startDate": {"year": 1990},
            "title": {"romaji": m["title"], "english": m["title"], "native": None, "userPreferred": m["title"]},
            "synonyms": [], "coverImage": {"medium": None}}


def anilist_graphql(req):
    """Fake GraphQL: only the queries Tascabile E-Ink sends."""
    q = req.get("query") or ""
    v = req.get("variables") or {}
    with LOCK:
        with open(os.path.join(DIR, "anilist.json")) as f:
            lst = json.load(f)
        if "Viewer" in q:
            return {"data": {"Viewer": {"id": 4242, "name": "lettore-prova"}}}
        if "MediaListCollection" in q:
            entries = [{"id": int(k), "mediaId": int(k), "status": e["status"], "progress": e["progress"],
                        "updatedAt": 0, "media": anilist_media(k)} for k, e in lst.items()]
            return {"data": {"MediaListCollection": {"lists": [{"entries": entries}]}}}
        if "SaveMediaListEntry" in q:
            k = str(v.get("mediaId"))
            e = lst.get(k, {"status": "CURRENT", "progress": 0})
            if "progress" in v:
                e["progress"] = v["progress"]
            if "status" in v:
                e["status"] = v["status"]
            lst[k] = e
            with open(os.path.join(DIR, "anilist.json"), "w") as f:
                json.dump(lst, f)
            log("ANILIST salva %s: %s cap. %s" % (k, e["status"], e["progress"]))
            return {"data": {"SaveMediaListEntry": {"id": int(k), "mediaId": int(k), "status": e["status"],
                                                    "progress": e["progress"], "updatedAt": int(time.time())}}}
        if "MediaList(" in q:
            e = lst.get(str(v.get("mediaId")))
            if not e:
                return {"data": {"MediaList": None}, "errors": [{"message": "Not Found.", "status": 404}]}
            return {"data": {"MediaList": {"id": 1, "mediaId": v.get("mediaId"), "status": e["status"],
                                           "progress": e["progress"], "updatedAt": 0}}}
        if "Page" in q:
            text = (v.get("search") or "").lower()
            found = [anilist_media(k) for k, m in ANILIST_MEDIA.items() if text in m["title"].lower()]
            return {"data": {"Page": {"media": found}}}
        if "Media(" in q:
            return {"data": {"Media": anilist_media(v.get("id") or 0)}}
    return {"errors": [{"message": "query di prova sconosciuta", "status": 400}]}


def image_for(target):
    u = urllib.parse.urlparse(target)
    if target in read_flag("broken").splitlines():
        return None
    m = re.match(r"^/uploads/manga/([\w.-]+)/cover/", u.path)
    if m:
        return image("cover", m.group(1))
    m = re.match(r"^/uploads/manga/([\w.-]+)/chapters/(\d+)/(\d+)\.jpg$", u.path)
    if m:
        return image("page", m.group(1), int(m.group(2)), int(m.group(3)))
    return None


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def send(self, status, body, ctype="application/json"):
        if isinstance(body, (dict, list)):
            body = json.dumps(body)
        if isinstance(body, str):
            body = body.encode()
        self.send_response(status)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def authorized(self):
        token = read_flag("token")
        if self.headers.get("Authorization") != "Bearer " + token:
            self.send(401, {"error": "UNAUTHORIZED"})
            return False
        if flag("down503"):
            self.send(503, {"error": "UPSTREAM_UNAVAILABLE"})
            return False
        return True

    def body(self):
        n = int(self.headers.get("Content-Length") or 0)
        try:
            return json.loads(self.rfile.read(n) or b"{}")
        except ValueError:
            return {}

    def do_GET(self):
        host = (self.headers.get("Host") or "").split(":")[0]
        log("GET %s%s" % (host + " " if host != HOST else "", self.path))
        if host.endswith("readcomicsonline.ru"):
            # direct request to the source (images:false): the anti-bot check, as on the real site
            body = b"<html><title>Just a moment...</title></html>"
            self.send_response(403)
            self.send_header("Content-Type", "text/html")
            self.send_header("cf-mitigated", "challenge")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            return self.wfile.write(body)
        if self.path == "/healthz":
            return self.send(200, {"ok": True})
        m = re.match(r"^/v1/anilist/login/([\w-]+)$", self.path)
        if m:
            if not self.authorized():
                return
            code = m.group(1)
            if code not in QR_CODES:
                return self.send(404, {"error": "NOT_FOUND"})
            QR_CODES[code] += 1
            if QR_CODES[code] < 2 and not flag("anilist_approve"):
                return self.send(200, {"status": "pending"})
            del QR_CODES[code]
            return self.send(200, {"status": "done", "accessToken": read_flag("anilist_token")})
        if self.path == "/v1/status":
            if not self.authorized():
                return
            return self.send(200, {"ok": True, "sources": [
                {"id": "readcomicsonline", "enabled": True, "solverConfigured": True, "images": not flag("images_false")},
                {"id": "batcave", "enabled": False, "solverConfigured": False, "images": False},
            ]})
        self.send(404, {"error": "NOT_FOUND"})

    def do_POST(self):
        host = (self.headers.get("Host") or "").split(":")[0]
        if host == ANILIST_HOST:
            req = self.body()
            log("ANILIST " + " ".join((req.get("query") or "").split())[:60])
            if self.headers.get("Authorization") != "Bearer " + read_flag("anilist_token"):
                return self.send(401, {"errors": [{"message": "Invalid token", "status": 401}]})
            out = anilist_graphql(req)
            return self.send(404 if out.get("errors") and not out.get("data") else 200, out)
        if self.path == "/v1/anilist/login":
            log("POST /v1/anilist/login")
            if not self.authorized():
                return
            code = "PROVA-" + secrets.token_hex(2).upper()
            QR_CODES[code] = 0
            return self.send(200, {"code": code, "url": "https://%s:%d/a/%s" % (HOST, PORT, code), "expiresIn": 600})
        m = re.match(r"^/v1/sources/([\w-]+)/(fetch|image)$", self.path)
        if not m:
            return self.send(404, {"error": "NOT_FOUND"})
        req = self.body()
        target = req.get("url") or ""
        log("POST %s %s" % (self.path, target))
        if not self.authorized():
            return
        if m.group(1) != "readcomicsonline":
            return self.send(404, {"error": "SOURCE_NOT_FOUND"})
        if m.group(2) == "fetch":
            status, html = fetch_site(target)
            return self.send(200, {"status": status, "url": target, "headers": {"content-type": "text/html"}, "body": html})
        if flag("images_false"):
            return self.send(400, {"error": "INVALID_REQUEST"})
        delay = float(read_flag("delay", "0") or 0)
        if delay > 0:
            time.sleep(delay)
        data = image_for(target)
        if data is None:
            return self.send(404, {"error": "NOT_FOUND"})
        self.send(200, data, "image/jpeg")


def main():
    setup()
    srv = ThreadingHTTPServer(("127.0.0.1", PORT), Handler)
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.load_cert_chain(os.path.join(DIR, "server.crt"), os.path.join(DIR, "server.key"))
    srv.socket = ctx.wrap_socket(srv.socket, server_side=True)
    log("avviato su %s:%d" % (HOST, PORT))
    srv.serve_forever()


if __name__ == "__main__":
    main()
