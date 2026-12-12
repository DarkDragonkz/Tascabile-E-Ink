local T = require("t")
local html = require("tascabile/util/html")
local serialize = require("tascabile/util/serialize")
local text = require("tascabile/util/text")
local url = require("tascabile/util/url")
local hash = require("tascabile/util/hash")
local json = require("tascabile/util/json")
local model = require("tascabile/core/model")

T.test("serialize: andata e ritorno con chiavi miste e stringhe speciali", function()
    local value = { 1, 2, "tre", nested = { a = true, ["chiave con spazi"] = "x\n\"y\"" }, n = 1.5, [10] = "dieci" }
    local back = serialize.decode(serialize.encode(value, true))
    T.same(back, value)
    T.eq(serialize.encode({ b = 1, a = 2 }), serialize.encode({ a = 2, b = 1 }), "ordine stabile")
end)

T.test("serialize: rifiuta codice e funzioni", function()
    T.eq(serialize.decode("os.exit(1)"), nil)
    local v, err = serialize.decode("return os.exit(1)")
    T.eq(v, nil)
    T.ok(err)
    T.eq(serialize.decode("return { f = print }"), nil, "i nomi senza un valore letterale sono rifiutati")
    T.eq(serialize.decode("return (function() return 1 end)"), nil)
    T.eq(serialize.decode("return { loadstring('x') }"), nil)
end)

T.test("serialize: compatibilità con letterali prodotti da LuaJIT e rifiuto delle espressioni", function()
    local utf8 = "Più \" \\ letti\r\n"
    local bytes = {}
    for i = 0, 255 do bytes[#bytes + 1] = string.char(i) end
    local values = {
        [false] = "chiave booleana", [-3] = utf8, value = table.concat(bytes),
        infinity = math.huge, negative_infinity = -math.huge, n = 2.5e-80, hole = { nil, false, 1 },
    }
    T.same(serialize.decode(serialize.encode(values)), values)
    local nan = T.ok(serialize.decode(serialize.encode({ n = 0 / 0 }))).n
    T.ok(nan ~= nan)
    T.same(serialize.decode("\239\187\191return { value = 'vecchio backup' }"), { value = "vecchio backup" })
    T.eq(serialize.decode("return { valore = 1 + 2 }"), nil)
    T.eq(serialize.decode('return { data = "valida" } testo'), nil)
end)

T.test("html: entità, anche doppiamente codificate", function()
    T.eq(html.decode_entities("Tangle &amp;amp; Whisper", true), "Tangle & Whisper")
    T.eq(html.decode_entities("&#039;&#x41;&egrave;&nbsp;"), "'Aè ")
    T.eq(html.decode_entities("&unknown;"), "&unknown;")
end)

T.test("html: squish non spezza le lettere accentate (UTF-8)", function()
    -- "à" è C3 A0: il secondo byte coincide con quello dello spazio non separabile
    T.eq(html.squish("  capacità  di\194\160nuotare. Dovrà «sì» "), "capacità di nuotare. Dovrà «sì»")
    T.eq(html.squish(nil), "")
end)

T.test("html: attributi, classi e annidamento", function()
    local doc = '<div class="a b"><div class="x">uno</div><span data-src="d" src="s">due</span></div><div class="b">tre</div>'
    local tag, inner = html.element_with_class(doc, "div", "b")
    T.eq(tag, '<div class="a b">')
    T.eq(inner, '<div class="x">uno</div><span data-src="d" src="s">due</span>')
    T.eq(html.attr('<img data-src="d" src="s">', "src"), "s")
    T.eq(html.attr("<img src='q'>", "src"), "q")
    local names = {}
    for _, i in html.each_element_with_class(doc, "div", "b") do names[#names + 1] = html.text(i) end
    T.same(names, { "uno due", "tre" })
    T.eq(html.text("<p>a<br>b</p><p>c</p>", true), "a\nb\nc")
end)

T.test("url: query, join, validazione", function()
    T.eq(url.query({ { "q", "a b&c" }, { "g", { "x", "y" } }, { "vuoto", "" } }, true), "q=a+b%26c&g=x&g=y")
    T.eq(url.join("https://a.com/x/y?z", "/p"), "https://a.com/p")
    T.eq(url.join("https://a.com/x/y", "q"), "https://a.com/x/q")
    T.eq(url.join("https://a.com/x", "//cdn.b.com/i.jpg"), "https://cdn.b.com/i.jpg")
    T.ok(url.validate("https://www.mangaworld.me/archive", { "www.mangaworld.me" }))
    T.eq(url.validate("http://www.mangaworld.me/", { "www.mangaworld.me" }), false, "http non ammesso")
    T.eq(url.validate("https://evil.com/", { "www.mangaworld.me" }), false)
    T.eq(url.validate("https://127.0.0.1/", nil), false)
    T.eq(url.validate("https://192.168.1.10/x", nil), false)
    T.eq(url.validate("https://user:pw@www.mangaworld.me/", nil), false)
    T.eq(url.validate("https://www.mangaworld.me:8443/", nil), false)
    T.ok(url.validate("https://scans.planeptune.us/a.png", nil), "immagini: qualsiasi host pubblico")
    T.ok(url.validate("https://cdn.mangaworld.me/x", { "*.mangaworld.me" }))
    T.eq(url.validate("https://mangaworld.me.evil.com/x", { "*.mangaworld.me" }), false)
    -- SEC-001: abbreviated, decimal, hex, octal and IPv6 forms of private addresses
    for _, host in ipairs({ "127.1", "2130706433", "0x7f000001", "0177.0.0.1", "10.0.0.1", "172.20.1.1",
        "169.254.169.254", "0.0.0.0", "224.0.0.1", "[::1]", "127.0.0.01", "256.1.1.1", "localhost.", "127.0.0.1." }) do
        T.eq(url.validate("https://" .. host .. "/x", nil), false, host)
    end
    T.ok(url.validate("https://8.8.8.8/x", nil), "IPv4 pubblico")
    T.ok(url.validate("https://172.32.0.1/x", nil), "fuori da 172.16/12")
    T.ok(url.validate("https://cdn1.example.com/x", nil), "nome con cifre")
end)

T.test("text: numeri di capitolo", function()
    T.eq(text.chapter_number("Capitolo 386"), 386)
    T.eq(text.chapter_number("Capitolo 00.02"), 0.02)
    T.eq(text.chapter_number("Chapter 66.1"), 66.1)
    T.eq(text.chapter_number("Vol. 14 - Capitolo 118"), 118)
    T.eq(text.chapter_number("#12"), 12)
    T.eq(text.chapter_number("Oneshot"), nil)
    T.eq(text.pad_number(5), "005")
    T.eq(text.pad_number(12.5), "012.5")
    T.eq(text.number_label(66.1), "66.1")
end)

T.test("text: date italiane, inglesi e ISO", function()
    local d = os.date("*t", text.parse_italian_date("25 Luglio 2026"))
    T.same({ d.year, d.month, d.day }, { 2026, 7, 25 })
    d = os.date("*t", text.parse_english_date("09 Oct 2024"))
    T.same({ d.year, d.month, d.day }, { 2024, 10, 9 })
    d = os.date("*t", text.parse_iso_date("2026-07-09T21:10:35.950Z"))
    T.same({ d.year, d.month, d.day, d.hour }, { 2026, 7, 9, 21 })
end)

T.test("text: nomi di file sicuri e path traversal", function()
    T.eq(text.safe_filename("../../etc/passwd"), "_.._etc_passwd")
    T.eq(text.safe_filename('Re:Zero <Kara> "Hajimeru"?'), "Re_Zero _Kara_ _Hajimeru__")
    T.eq(text.safe_filename("..."), "Senza titolo")
    T.eq(text.safe_filename("  titolo. "), "titolo")
    local long = string.rep("è", 100)
    local cut = text.safe_filename(long, 51)
    T.ok(#cut <= 51 and #cut % 2 == 0, "non spezza i caratteri UTF-8")
    T.ok(text.is_inside("/mnt/us/Tascabile", "/mnt/us/Tascabile/Manga/x.cbz"))
    T.eq(text.is_inside("/mnt/us/Tascabile", "/mnt/us/Tascabile/../koreader/x"), false)
    T.eq(text.is_inside("/mnt/us/Tascabile", "/mnt/us/TascabileX/a"), false)
end)

T.test("hash: chiavi stabili e CRC-32 standard", function()
    T.eq(hash.key("abc"), hash.key("abc"))
    T.ok(hash.key("abc") ~= hash.key("abd"))
    T.eq(#hash.key("x"), 16)
    T.eq(hash.crc32("123456789"), 0xCBF43926)
    T.eq(require("tascabile/downloads/zip").crc32("123456789"), 0xCBF43926, "variante FFI")
    T.eq(require("tascabile/downloads/zip").crc32(""), 0)
end)

T.test("json: array, oggetti e caratteri di controllo", function()
    T.eq(json.encode({ a = { 1, 2 }, b = "x\n\"" }), '{"a":[1,2],"b":"x\\n\\""}')
    T.eq(json.encode({}), "{}")
end)

T.test("model: normalizzazione dei capitoli", function()
    local list = model.normalize_chapters({
        { id = "c", number = 3 }, { id = "b", number = 2 }, { id = "b", number = 2 }, { id = "a", number = 1 },
    }, "desc", "manga")
    T.same({ list[1].id, list[2].id, list[3].id }, { "a", "b", "c" })
    T.eq(#list, 3, "duplicati rimossi")
    T.eq(list[3].order, 3)
    T.eq(list[1].label, "Capitolo 1")
    local mixed = model.normalize_chapters({ { id = "annual", title = "Annual" }, { id = "2", number = 2 }, { id = "1", number = 1 } }, "desc", "comic")
    T.same({ mixed[1].id, mixed[2].id, mixed[3].id }, { "1", "2", "annual" }, "ordine del sito se mancano numeri")
    T.eq(model.chapter_filename({ number = 12.5 }, "manga"), "Capitolo 012.5.cbz")
    T.eq(model.chapter_filename({ number = 4, title = "Noir" }, "comic"), "Issue 004 - Noir.cbz")
    T.eq(model.chapter_filename({ label = "Annual/2025" }, "comic"), "Annual_2025.cbz")
end)

T.test("testo: stato della fonte ed etichette generiche in italiano, titoli intatti", function()
    T.eq(text.status_label("Ongoing"), "In corso")
    T.eq(text.status_label(" Completed "), "Conclusa")
    T.eq(text.status_label("On Hiatus"), "In pausa")
    T.eq(text.status_label("Canceled"), "Interrotta")
    T.eq(text.status_label("In corso"), "In corso", "già italiano")
    T.eq(text.status_label("Ongoing Saga"), "Ongoing Saga", "valore sconosciuto: com'è")
    T.eq(text.status_label(nil), nil)
    T.eq(text.chapter_label("Issue 6"), "Numero 6")
    T.eq(text.chapter_label("Issue #12.5"), "Numero 12.5")
    T.eq(text.chapter_label("Chapter 181"), "Capitolo 181")
    T.eq(text.chapter_label("Issue 6: The Return"), "Issue 6: The Return", "con un titolo: intatta")
    T.eq(text.chapter_label("Annual 2025"), "Annual 2025")
    T.eq(text.units("comic", 1), "numero")
    T.eq(text.units("comic", 3), "numeri")
    T.eq(text.units("manga", 1), "capitolo")
    T.eq(text.units("manga", nil), "capitoli")
end)

T.test("T-05: scrittura atomica con fsync del file prima della rinomina e della cartella dopo", function()
    local fs = require("tascabile/util/fs")
    local Log = require("tascabile/util/log")
    local dir = T.tmpdir("fsync")
    local path = dir .. "/dati.lua"
    local saved = fs.sync
    local calls = {}
    fs.sync = {
        file = function(f)
            calls[#calls + 1] = "file"
            T.ok(io.type(f) == "file", "file ancora aperto")
            T.ok(not fs.is_file(path), "prima della rinomina")
            return true
        end,
        dir = function(p)
            calls[#calls + 1] = "dir"
            T.ok(fs.is_file(path), "dopo la rinomina")
            T.eq(p, path)
            return true
        end,
    }
    local ok, err = pcall(function()
        T.ok(fs.write_atomic(path, "return {}"))
        T.same(calls, { "file", "dir" })
        T.eq(fs.read(path), "return {}")
        -- copy too (daily .bak)
        calls = {}
        T.ok(fs.copy(path, path .. ".bak"))
        T.same(calls, { "file", "dir" })
        -- files that need no durability (progress, rate stamps): no fsync
        calls = {}
        T.ok(fs.write_atomic(dir .. "/progresso.lua", "return {}", { sync = false }))
        T.same(calls, {})
        -- a failed fsync does not lose the write, and goes to the log
        fs.sync.file = function() return false, "Input/output error" end
        T.ok(fs.write_atomic(path, "return { 1 }"))
        T.eq(fs.read(path), "return { 1 }")
        T.ok(Log.has("fsync"), "fsync non riuscito nel registro")
    end)
    fs.sync = saved
    assert(ok, err)
end)
