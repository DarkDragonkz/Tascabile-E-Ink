#!/usr/bin/env python3
"""Esegue uno script Lua con LuaJIT incorporato (pacchetto `lupa`).

Serve a lanciare i test su Windows senza installare LuaJIT. In CI e su Linux
si usa direttamente `luajit tests/run.lua`.

    python scripts/lua.py tests/run.lua

Fornisce un modulo `lfs` minimale (attributes, mkdir, rmdir, dir) con la
stessa interfaccia di LuaFileSystem, usata da KOReader come
`libs/libkoreader-lfs`.
"""

import os
import sys
import tempfile

try:
    from lupa import luajit21 as lupa_mod
except ImportError:  # pragma: no cover
    sys.exit("Installa lupa: python -m pip install lupa")


def main() -> int:
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    script = sys.argv[1]
    root = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
    tmp = os.path.join(tempfile.gettempdir(), "tascabile-tests")
    lua = lupa_mod.LuaRuntime(unpack_returned_tuples=True)

    def attributes(path, what=None):
        path = str(path)
        if not os.path.exists(path):
            return None
        st = os.stat(path)
        info = {
            "mode": "directory" if os.path.isdir(path) else "file",
            "size": st.st_size,
            "modification": int(st.st_mtime),
        }
        if what is not None:
            return info.get(str(what))
        return lua.table_from(info)

    def mkdir(path):
        try:
            os.mkdir(str(path))
            return True
        except OSError as exc:
            return None, str(exc)

    def rmdir(path):
        try:
            os.rmdir(str(path))
            return True
        except OSError as exc:
            return None, str(exc)

    def listdir(path):
        return lua.table_from(sorted(os.listdir(str(path))))

    lua.globals().py_lfs = lua.table_from(
        {"attributes": attributes, "mkdir": mkdir, "rmdir": rmdir, "listdir": listdir}
    )
    lua.execute(
        """
        local py = py_lfs
        package.preload["lfs"] = function()
          return {
            attributes = function(p, w) return py.attributes(p, w) end,
            mkdir = function(p) return py.mkdir(p) end,
            rmdir = function(p) return py.rmdir(p) end,
            dir = function(p)
              local names, i = py.listdir(p), 0
              return function() i = i + 1 return names[i] end, nil
            end,
          }
        end
        """
    )
    args = [root.replace("\\", "/"), tmp.replace("\\", "/")] + sys.argv[2:]
    lua.globals().arg = lua.table_from(args)
    with open(script, "r", encoding="utf-8") as fh:
        code = fh.read()
    lua.execute(code)
    return 0


if __name__ == "__main__":
    sys.exit(main())
