-- Luacheck per Tascabile E-Ink (LuaJIT di KOReader). Usato dalla CI.
std = "luajit"
-- globali di KOReader che il plugin legge (non ne crea di proprie)
read_globals = { "G_reader_settings", "G_defaults" }
max_line_length = false
-- `self` implicito e argomenti di callback non usati sono normali nelle interfacce
self = false
unused_args = false
exclude_files = { "dist/**" }
-- I test sostituiscono di proposito io.open, os.rename e le impostazioni di KOReader
-- (guasti simulati) e riusano nomi brevi nei blocchi annidati.
files["tests/**"] = {
    globals = { "io", "os", "G_reader_settings" },
    ignore = { "311", "421", "431" },
}
