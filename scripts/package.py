#!/usr/bin/env python3
"""Crea lo ZIP installabile del plugin.

    python scripts/package.py

Produce `dist/tascabile-e-ink-v<versione>.zip` con dentro la cartella
`tascabile.koplugin/` (da copiare in `koreader/plugins/`), più il file
`.sha256` per verificare l'integrità del download.

Lo ZIP è riproducibile: file in ordine alfabetico, data fissa, permessi
normalizzati, fine riga LF. Include anche LICENSE e THIRD_PARTY_NOTICES.md
dentro la cartella del plugin.
"""

import hashlib
import os
import re
import sys
import zipfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
PLUGIN = os.path.join(ROOT, "tascabile.koplugin")
DIST = os.path.join(ROOT, "dist")
FIXED_DATE = (2026, 1, 1, 0, 0, 0)
EXCLUDE = re.compile(r"(\.tmp|\.part|\.bak|\.corrupt|~)$|(^|/)\.")


def version() -> str:
    with open(os.path.join(PLUGIN, "tascabile", "core", "context.lua"), encoding="utf-8") as fh:
        match = re.search(r'Context\.VERSION = "([^"]+)"', fh.read())
    if not match:
        sys.exit("versione non trovata in context.lua")
    return match.group(1)


def add(zf: zipfile.ZipFile, arcname: str, data: bytes) -> None:
    info = zipfile.ZipInfo(arcname, FIXED_DATE)
    # stored: the plugin reads its own updates with downloads/zip.lua (no inflate)
    info.compress_type = zipfile.ZIP_STORED
    info.external_attr = 0o644 << 16
    zf.writestr(info, data)


def main() -> int:
    ver = version()
    os.makedirs(DIST, exist_ok=True)
    out = os.path.join(DIST, f"tascabile-e-ink-v{ver}.zip")
    files = []
    for base, _dirs, names in os.walk(PLUGIN):
        for name in names:
            full = os.path.join(base, name)
            rel = os.path.relpath(full, PLUGIN).replace("\\", "/")
            if not EXCLUDE.search(rel):
                files.append((rel, full))
    files.sort()
    with zipfile.ZipFile(out, "w") as zf:
        for rel, full in files:
            with open(full, "rb") as fh:
                data = fh.read()
            if rel.endswith((".lua", ".svg", ".md", ".txt")):
                data = data.replace(b"\r\n", b"\n")
            add(zf, "tascabile.koplugin/" + rel, data)
        for extra in ("LICENSE", "THIRD_PARTY_NOTICES.md"):
            with open(os.path.join(ROOT, extra), "rb") as fh:
                add(zf, "tascabile.koplugin/" + extra, fh.read().replace(b"\r\n", b"\n"))
    digest = hashlib.sha256(open(out, "rb").read()).hexdigest()
    with open(out + ".sha256", "w", encoding="ascii", newline="\n") as fh:
        fh.write(f"{digest}  {os.path.basename(out)}\n")
    # self-check: the archive opens and contains the plugin entry points
    with zipfile.ZipFile(out) as zf:
        names = set(zf.namelist())
        assert zf.testzip() is None
        for required in ("tascabile.koplugin/main.lua", "tascabile.koplugin/_meta.lua", "tascabile.koplugin/LICENSE"):
            assert required in names, required
    print(f"{out}\n{len(files) + 2} file · sha256 {digest}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
