-- B2: copertine già pronte su disco (tascabile/ui/thumbs)
local T = require("t")
local S = require("stubs/koreader")
local ffi = require("ffi")
local fs = require("tascabile/util/fs")
local Thumbs = require("tascabile/ui/thumbs")

-- a buffer with real pixels: 3 bytes each, as a colour cover
local live = 0
local function buffer(w, h, kind)
    live = live + 1
    local stride = w * (kind == 1 and 1 or 3)
    return { stride = stride, data = ffi.new("uint8_t[?]", stride * h), getWidth = function() return w end,
        getHeight = function() return h end, getType = function() return kind end, getRotation = function() return 0 end,
        getInverse = function() return 0 end, free = function() live = live - 1 end }
end

local function pixels(bb) return ffi.string(bb.data, bb.stride * bb:getHeight()) end

local function with_buffers(fn)
    local real = package.loaded["ffi/blitbuffer"]
    package.loaded["ffi/blitbuffer"] = { new = buffer }
    S.scheduled = {}
    local ok, err = pcall(fn)
    package.loaded["ffi/blitbuffer"] = real
    S.scheduled = {}
    assert(ok, err)
end

local function cover(root, name, text)
    T.ok(fs.mkdirp(root .. "/covers"))
    local path = root .. "/covers/" .. name
    T.ok(fs.write_atomic(path, text or "immagine"))
    return path
end

local function painted(w, h, seed)
    local bb = buffer(w, h, 4)
    for i = 0, bb.stride * h - 1 do bb.data[i] = (i * 7 + seed) % 256 end
    return bb
end

T.test("copertine pronte: rilette uguali, scritte dopo la schermata", function()
    with_buffers(function()
        local root = T.tmpdir("thumbs")
        local path = cover(root, "abc.jpg")
        local bb = painted(31, 47, 3)
        T.eq(Thumbs.load(path, 10, 40, 47, "c:off"), nil, "la prima volta no")
        Thumbs.keep(path, 10, 40, 47, "c:off", bb)
        local wanted = pixels(bb)
        ffi.fill(bb.data, bb.stride * 47, 0) -- freed or reused by the window
        T.eq(#fs.list(root .. "/thumbs"), 0, "niente scritture prima della schermata")
        S.flush()
        local again = Thumbs.load(path, 10, 40, 47, "c:off")
        T.ok(again)
        T.eq(again:getWidth(), 31)
        T.eq(again:getHeight(), 47)
        T.ok(pixels(again) == wanted, "pixel identici")
        -- another size, other colours, a new cover in the same place: not that one
        T.eq(Thumbs.load(path, 10, 41, 47, "c:off"), nil)
        T.eq(Thumbs.load(path, 10, 40, 47, "g"), nil)
        T.eq(Thumbs.load(path, 11, 40, 47, "c:off"), nil, "copertina cambiata")
        cover(root, "abc.jpg", "un'altra immagine")
        T.eq(Thumbs.load(path, 10, 40, 47, "c:off"), nil, "dimensione cambiata")
        -- the new one takes the place of the old one
        Thumbs.keep(path, 11, 40, 47, "c:off", painted(31, 47, 9))
        S.flush()
        T.eq(#fs.list(root .. "/thumbs"), 1)
        T.ok(Thumbs.load(path, 11, 40, 47, "c:off"))
        T.eq(Thumbs.load("/altrove/logo.png", 1, 40, 47, "c:off"), nil, "solo le copertine")
    end)
end)

T.test("copertine pronte: un file rovinato o a metà non vale, e non resta memoria occupata", function()
    with_buffers(function()
        local root = T.tmpdir("thumbs")
        local path = cover(root, "abc.jpg")
        Thumbs.keep(path, 10, 40, 47, "c:off", painted(30, 47, 5))
        S.flush()
        local file = root .. "/thumbs/" .. fs.list(root .. "/thumbs")[1]
        local good = fs.read(file)
        local before = live
        local function try(text)
            T.ok(fs.write_atomic(file, text))
            return Thumbs.load(path, 10, 40, 47, "c:off")
        end
        for _, cut in ipairs({ 0, 5, 40, 120, #good - 4000, #good - 1 }) do T.eq(try(good:sub(1, cut)), nil, "tagliato a " .. cut) end
        T.eq(try(good:sub(1, -2001) .. ("\0"):rep(2000)), nil, "fine azzerata")
        T.eq(try(good .. "x"), nil)
        T.eq(try((good:gsub("^TSCB1 4 30 47", "TSCB1 4 300 47"))), nil, "misura falsa")
        T.eq(live, before, "ogni buffer rifiutato è liberato")
        T.ok(try(good), "quello buono sì")
    end)
end)

T.test("copertine pronte: pulizia di quelle senza copertina e oltre il limite", function()
    with_buffers(function()
        local root = T.tmpdir("thumbs")
        T.eq(Thumbs.trim(root), 0, "nessuna cartella")
        for i = 1, 4 do Thumbs.keep(cover(root, "c" .. i .. ".jpg"), 10, 40, 47, "g", painted(30, 47, i)) end
        S.flush()
        T.eq(#fs.list(root .. "/thumbs"), 4)
        T.ok(fs.write_atomic(root .. "/thumbs/c2-interrotta.raw.part", "x"))
        os.remove(root .. "/covers/c1.jpg")
        T.eq(Thumbs.trim(root), 2, "quella senza copertina e la scrittura interrotta")
        T.eq(#fs.list(root .. "/thumbs"), 3)
        T.eq(Thumbs.trim(root, 0.009), 1, "oltre il limite")
        T.eq(#fs.list(root .. "/thumbs"), 2)
        -- the cover went away before its turn: nothing written
        Thumbs.keep(cover(root, "c9.jpg"), 10, 40, 47, "g", painted(30, 47, 1))
        os.remove(root .. "/covers/c9.jpg")
        S.flush()
        T.eq(#fs.list(root .. "/thumbs"), 2)
        for i = 1, Thumbs.MAX_PENDING + 5 do Thumbs.keep(cover(root, "d" .. i .. ".jpg"), 10, 8, 8, "g", painted(8, 8, i)) end
        T.eq(#S.scheduled, 1, "una alla volta")
        S.flush(200)
        T.eq(#fs.list(root .. "/thumbs"), 2 + Thumbs.MAX_PENDING, "in attesa mai più del limite")
    end)
end)
