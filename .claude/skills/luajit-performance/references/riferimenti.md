Verificato su LibriMela `ed65ddf` (4.10.33; 4.10.34 in corso), Tascabile `46dd66c` (0.40.4), KOReader v2026.07.2.

# Riferimenti: luajit-performance

I numeri di riga valgono per i commit indicati sopra. Se il codice cambia, cerca il simbolo.

## Misure esistenti (tutte su PC o emulatore, nessuna sul Kindle)

| Plugin | Cosa | Valore | Dove misurato | Fonte |
|---|---|---|---|---|
| LibriMela | Scansione e ordine di 10 000 libri | 71 ms di scansione, 85 ms di ordine; prima della correzione 1,3–1,9 s di ordine | PC | D73; commenti in `standalone/data.lua` (464–465, 677–678) |
| LibriMela | Serie G3 (100–12 000 file, prima scansione, successive, ordini, memoria Lua) | 10 000 file: prima scansione 223,6–447,6 ms, successive 155,2–185,2 ms, ordine per titolo 137,0–154,2 ms, memoria Lua 12 201–13 591 KiB | PC (Ryzen 7 3800XT, WSL, LuaJIT di KOReader 2026.07.2-363) | `docs/archivio/PERFORMANCE_REPORT.md` (storia, codice 4.10.7) |
| LibriMela | Libreria da 10 000 file | scansione 89–113 ms, filtri e ordine 112–137 ms, ordine per autore 493–581 ms | emulatore (4.9.0) | `docs/archivio/PERFORMANCE_REPORT.md`, che cita TEST_RESULTS «Fase E» |
| LibriMela | Correzione colori: tempi per pagina, copertine a Forte, modello del refresh | vedi la fonte: le regole sono cambiate dopo (4.10.31: niente secondo disegno della pagina) | emulatore e simulazione `COLORSOFT_SIM=1`, 13/12/2026 | `CHECKPOINT.md`, «Test» |
| Tascabile | Elenchi della libreria (`Library:list`) con molte serie | circa 30 volte più rapidi (chiave di ordinamento calcolata una volta) | da verificare (il CHANGELOG non lo dice) | `CHANGELOG.md`, 0.23.0 |
| Tascabile | Serie di 3000 capitoli: apertura, pagine, filtri, Vai a, ritorno | 0–2 ms per operazione | test automatico, stub senza disegno | `CHANGELOG.md`; test «§31» di `tests/test_ui_smoke.lua` (2861) |
| Tascabile | Serie di 1203 capitoli | circa 0,45 s fino allo schermo fermo per ogni operazione | emulatore | `CHANGELOG.md`, 0.19.0 |
| Tascabile | Nomi dei capitoli online per Cronologia e Statistiche di LibriMela (60 serie, 200 file in cache) | 0.38.0 circa 1,4 s a ogni avvio; 0.38.1 7,8 ms dal secondo avvio | da verificare (non scritto) | `CHANGELOG.md`, 0.38.1; `CHECKPOINT.md`, voce 0.38.1 |

D73 e il rapporto G3 danno numeri diversi per lo stesso caso: sono serie diverse (4.9 contro
4.10.7) e il rapporto G3 spiega che la sua «prima scansione» non è una misura a freddo. Nessuno
dei due vale per il Kindle.

Tutte le misure in WSL qui sopra sono di prima del 13/12/2026, quando il disco di WSL è passato
su un HDD: non confrontarle con misure nuove.

## Benchmark nei repository

| | LibriMela | Tascabile |
|---|---|---|
| File | `tools/bench_library.lua` | `tests/bench.lua` |
| Cosa misura | `Data.scanBooks` (prima e mediana di 5), `Data.arrange` per titolo e «Recenti» (mediana di 3) | libreria (`set_chapters`, `resume`, `find_chapter`, `adjacent_chapter`, `set_progress` su 100/1000/3000 capitoli; `list` su 303 serie e 40 raccolte; `with_downloads`; `save`; `serialize`; `Library.open`), coda (`enqueue` 500, `_next_job`, `pending_count`) |
| Orologio | `clock_gettime` via `ffi.cdef` (tempo reale) | `os.clock` (tempo di CPU) |
| Memoria | `collectgarbage("count")` alla fine | `collectgarbage("count")` alla fine; `collectgarbage("collect")` prima di ogni misura |
| Prerequisiti | `luajit` di un KOReader isolato, librerie finte `lib<N>` | `luajit` e la radice del progetto |

Simulazione del Colorsoft (solo sviluppo, non nel pacchetto): `tools/colorsoft_sim/`, avviata con
`COLORSOFT_SIM=1 tools/emulatore.sh start`; test in `tools/test_colorsoft_sim.lua`.

## Limiti noti di prestazioni

| ID | Plugin | Limite | Si riapre se |
|---|---|---|---|
| L-01 | LibriMela | Libreria: massimo 10 000 file e 8 livelli, con una riga di avviso | i tempi del Kindle lo permettono (K-07) |
| L-02 | LibriMela | Nessun indice persistente della Libreria (D73) | i tempi sul Kindle (K-07) superano circa 1 s |
| K-07 | LibriMela | Tempi della Libreria sul Kindle e scansione a freddo: non misurati | l'utente manda le righe di `crash.log` |
| K-09 | LibriMela | Home e Statistiche rileggono `statistics.sqlite3` a ogni apertura, senza cache | — |
| K-13 | LibriMela | Velocità sui Paperwhite: provata solo nell'emulatore e nei test | prove su un Paperwhite |
| A-12 | LibriMela | `data.lua` e `main.lua` restano grandi | si spezzano a pezzi, quando si tocca quella parte |
| K3, K12 | Tascabile | Tempi di scheda, capitolo e salvataggio della libreria; memoria con la coda attiva e con la Libreria di LibriMela aperta; batteria; costo del controllo DNS; download dalle fonti reali: non misurati | prove dell'utente sul Kindle |
| K15 | Tascabile | Atsumaru: scheda di una serie lunga (lista dei capitoli di 282 KB in JSON), tempo e memoria sul Kindle | prove dell'utente |
| ADR-002 | Tascabile | Dati in file Lua, non SQLite | la libreria supera qualche migliaio di serie |
| — | Tascabile | Moduli grandi (`ui/screens/series.lua`, `ui/components.lua`) | si dividono solo insieme a prove sul dispositivo (`docs/ARCHITETTURA.md`) |

## Cache

| Plugin | Cache | Chiave di validità | Limite | Dove |
|---|---|---|---|---|
| LibriMela | Scansione della cartella per la Home | radice e durata (`Data.SCAN_TTL = 300` s); la Libreria riscandisce a ogni apertura | 10 000 file, 8 livelli | `standalone/data.lua`: `Data.scanCached` (1165), `SCAN_MAX_FILES` (466), `SCAN_MAX_DEPTH` (467) |
| LibriMela | Copertine dei libri | cache del Cover Browser (`BookInfoManager`); miniatura troppo piccola richiesta di nuovo una volta per sessione e misura | quella del Cover Browser | `Data.colorCover` (297), `Data.coverStale` (286), `Data.indexInBackground` (429) |
| LibriMela | Copertine dei fornitori, ridimensionate, in memoria | percorso, misure, dimensione e data del file; solo file dentro la cartella delle copertine del fornitore (`cover_dir`, link compresi: `R.coverOk` in `content/registry.lua`) | file fino a 4 MB (`Data.IMAGE_MAX_BYTES`); 24 copertine, 16 MB in tutto, 3 MB l'una (`IMAGE_CACHE_MAX`, `IMAGE_CACHE_BYTES`, `IMAGE_ITEM_BYTES`); tutte liberate all'apertura di un libro (`Data.freeImages`, da `LibriMela:onReaderReady`) | `Data.imageFile` (397) |
| Tascabile | Copertine su disco | un file per URL, `covers/<hash>.<ext>` | 60 MB (`Covers.MAX_MB`, `Covers:trim`); restano le copertine delle serie in Libreria, in «Continua a leggere» o con capitoli sul dispositivo | `network/covers.lua`; `Context:trim_covers` (`core/context.lua`), chiamato 120 s dopo il primo FileManager (`main.lua`) e a fine aggiornamenti (`ui/screens/updates.lua`) |
| Tascabile | Copertine della schermata, già alla misura | percorso, data del file, misure, grigio oppure livello della Correzione colori | solo quelle della schermata mostrata: `C.covers_end` libera le altre, `C.covers_free` tutte alla chiusura | `ui/components.lua`, `cached_cover`; `C.covers_begin` in `ui/app.lua` |
| Tascabile | Capitoli letti online | file temporanei della libreria | `online_cache_mb = 300` (`storage/settings.lua`), `Queue:evict_online` (`downloads/queue.lua`) | |
| Tascabile | Nomi dei capitoli online | file della cache → serie e capitolo | 500 voci (`OnlineNames.MAX`), tolte le più vecchie | `storage/online_names.lua` |
| Tascabile | Controllo dei CBZ | dimensione e data del file | nessuno (una voce per percorso) | `Library.check_file` (`storage/library.lua`) |
| Tascabile | Chiavi di ordinamento dei titoli | testo del titolo | svuotata oltre 5000 voci | `title_key` (`storage/library.lua`) |
| Tascabile | Risposte DNS | nome host, `Http.DNS_TTL = 300` s | — | `Http:_check_dns` (`network/http.lua`: `DNS_TTL` 185, funzione 193–213); se gira in un sottoprocesso si perde alla fine del lavoro (deduzione, da verificare) |
| Tascabile | Risultati di catalogo e ricerca | schermata aperta | si perdono alla chiusura | `ui/screens/catalog.lua`, intestazione |
| KOReader | `ImageCache` di `ImageWidget` | percorso e misure | 8 MiB, pensata per le icone | `frontend/ui/widget/imagewidget.lua` (41–50) |

## Limiti di memoria prima della decodifica (Tascabile)

| Cosa | Limite | Simbolo |
|---|---|---|
| Copertina | 2 MB, 10 000 px per lato, 16 milioni di pixel | `MAX_COVER` (25), `Covers.MAX_SIDE` (28), `Covers.MAX_PIXELS` (29), `Covers.check_size` (88) |
| Doppia pagina da dividere | 40 milioni di pixel, nel sottoprocesso del download | `Spread.MAX_PIXELS` (`downloads/spread.lua`, 20), controllo in `downloads/worker.lua` (363) |
| Directory centrale di uno ZIP | 8 MB | `M.MAX_CENTRAL_DIRECTORY` (`downloads/zip.lua`, 20) |
| Pagina HTML, immagine, capitolo, aggiornamento | 6 MB, 30 MB, 250 MB, 20 MB | ADR-007 in `docs/ARCHITETTURA.md` |

LibriMela, updater: ZIP fino a 25 MB, 2000 voci, 64 MB estratti (`Updater.MAX_ZIP`,
`MAX_ENTRIES`, `MAX_UNPACKED`, `librimela/updater.lua` 37–40).

## KOReader: simboli per memoria e sottoprocessi

| File | Simbolo | Riga | Nota |
|---|---|---|---|
| `base/ffi/blitbuffer.lua` | `BB.new` | 2584 | pixel con `C.calloc` (2604), `setAllocated(1)` |
| `base/ffi/blitbuffer.lua` | `BB_mt.__index:free` | 1472 | libera i dati e toglie il finalizzatore |
| `base/ffi/blitbuffer.lua` | `BB.gc` | 1494 | finalizzatore FFI (`ffi.gc`) |
| `base/ffi/blitbuffer.lua` | `BB_mt.__index:viewport` | 2375 | vista senza copia dei pixel |
| `base/ffi/blitbuffer.lua` | `BB_mt.__index:writeToFile` | 2543 | |
| `base/ffi/blitbuffer.lua` | `ColorRGB32_mt:__eq` | 600 | chiama `color:getColorRGB32()`: fallisce se `color` è `nil` (D62) |
| `frontend/ui/widget/imagewidget.lua` | `file_do_cache`, `image_disposable` | 59, 62 | predefiniti `true`, `true` |
| `frontend/ui/widget/imagewidget.lua` | `ImageWidget:free`, `:onCloseWidget` | 600, 614 | libera `_bb` solo se è suo |
| `frontend/ui/renderimage.lua` | `RenderImage:renderImageFile` | 28 | |
| `frontend/ui/renderimage.lua` | `RenderImage:scaleBlitBuffer` | 303 | stesse misure: restituisce `bb` senza liberarlo; altrimenti libera l'originale se `free_orig_bb ~= false` (325–327) |
| `frontend/ui/widget/container/widgetcontainer.lua` | `WidgetContainer:free` | 110 | libera solo i figli in `ipairs(self)` |
| `frontend/ui/widget/container/scrollablecontainer.lua` | `ScrollableContainer:onCloseWidget`, `:reset` | 395, 402 | liberano la tela `_bb`; nessun `free` proprio |
| `frontend/ui/uimanager.lua` | `UIManager:close`, `scheduleIn`, `unschedule` | — | vedi skill `koreader-development` |
| `base/ffi/util.lua` | `runInSubProcess`, `isSubProcessDone`, `terminateSubProcess` | 340, 452, 466 | |
| `base/ffi/util.lua` | `getNonBlockingReadSize`, `writeToFD`, `readAllFromFD` | 489, 511, 548 | |
| `frontend/ui/trapper.lua` | `Trapper:dismissableRunInSubprocess` | 500 | modello di `network/async.lua` |
| `plugins/coverbrowser.koplugin/bookinfomanager.lua` | `BookInfoManager:getBookInfo` | 325 | con `get_cover` crea un `Blitbuffer` nuovo (393–396): lo possiede chi chiama |

## Repository: simboli

### LibriMela (`src/koreader/plugins/librimela.koplugin/`)

| File | Simbolo | Riga | Cosa |
|---|---|---|---|
| `main.lua` | `lazy` e moduli pigri | 50–64 | proxy che fa `require` al primo accesso |
| `main.lua` | `require` all'avvio | 41–47 | `settings`, `content/registry`, `integration/ui`, `themes` |
| `main.lua` | `LibriMela.moduleNames`, `LibriMela:installUpdate` | 102, 396 | elenca i file del plugin e li carica tutti prima dell'aggiornamento (415); con un elenco incompleto non aggiorna |
| `main.lua` | `LibriMela:onReaderReady` | 492 | libera le copertine dei fornitori tenute in memoria (`Data.freeImages`) |
| `librimela/standalone/data.lua` | `Data.grayCover` | 207 | copia in grigio, libera quella a colori |
| `librimela/standalone/data.lua` | `Data.imageFile`, `Data.freeImages` | 397, 359 | copertine dei fornitori con i tetti di memoria (330–336) |
| `librimela/standalone/data.lua` | `Data.arrange`, `Data.titleKeys` | 668, 741 | chiavi calcolate una volta per libro |
| `librimela/standalone/data.lua` | `Data.LOG_MIN_ITEMS` | 1160 | 500 |
| `librimela/standalone/library.lua` | righe di tempo nel log | 99, 187 | «Libreria, scansione di…», «filtri e ordine…» |
| `librimela/standalone/widgets.lua` | `W.cover` | 120 | `ImageWidget` con `image_disposable = true` |
| `librimela/annotations.lua` | `Wash:paintTo` | 58–75 | buffer temporaneo creato a ogni disegno e liberato dopo `colorblitFrom` |
| `librimela/personalize.lua` | `Personalize:rebuild` | 305–310 | `onCloseWidget` dello scroller, poi `free` e `init` |
| `librimela/header.lua` | testo dell'intestazione | 71–92 | indice letto una volta per pagina, impaginazione e titolo; `TextWidget` rifatto solo se cambia, il vecchio liberato |
| `librimela/reader_tab.lua` | `RT.coverCache` | 414 | copertina della tendina, letta una volta per menu |
| `librimela/colorfix.lua` | intestazione | 1–25 | i quattro livelli della Correzione colori; regole di dettaglio in D90 e L-05 |

### Tascabile (`tascabile.koplugin/`)

| File | Simbolo | Riga | Cosa |
|---|---|---|---|
| `main.lua` | `context()` | 36 | `Context` creato al primo uso |
| `tascabile/network/async.lua` | `Async.run` | 52 | intervallo di controllo 0,1 s, raddoppiato ogni 10 controlli fino a 0,8 s (91, 112); `cancel` con `terminateSubProcess` e raccolta del processo (137) |
| `tascabile/network/async.lua` | `Async.payload` | 44 | serializza l'esito di `pcall(task)` |
| `tascabile/network/covers.lua` | `Covers:_pump`, `Covers:trim` | 105, 192 | una copertina alla volta; pulizia entro `Covers.MAX_MB` (188) |
| `tascabile/core/context.lua` | `Context:trim_covers` | 229 | sceglie le copertine da tenere e chiama `Covers:trim` |
| `tascabile/ui/app.lua` | `App:task`, `App:cancel_tasks` | 483, 503 | lavori legati alla schermata |
| `tascabile/ui/components.lua` | `gray_image`, `cached_cover`, `C.cover` | 219, 290, 325 | copertine della schermata in cache (`image_disposable = false`); fuori dalla cache `file_do_cache = false` (347) |
| `tascabile/ui/components.lua` | maschera della tinta | 415 | `mask:free()` |
| `tascabile/downloads/image_koreader.lua` | `B.load`, `B.write_rect`, `B.free` | 20, 31, 38 | decodifica, `viewport` senza copia, scrittura JPEG |
| `tascabile/downloads/spread.lua` | `Spread.split` | 47 | libera l'immagine in ogni ramo |
| `tascabile/downloads/zip.lua` | `crc32_ffi`, `M.crc32` | 24, 45 | tabella `uint32_t[256]`; senza FFI usa `hash.crc32` |
| `tascabile/util/fs.lua` | `M.replace` | 96 | `MoveFileExA` via FFI, solo su Windows |
| `tascabile/util/sha256.lua` | funzioni di `bit` in locali | 9 | SHA-256 in Lua puro; LibriMela usa `ffi/sha2` di KOReader |

## Uso dell'FFI

| Plugin | `require("ffi")` diretto | Moduli `ffi/…` di KOReader |
|---|---|---|
| LibriMela | solo strumenti di sviluppo: `tools/bench_library.lua`, `tools/colorsoft_sim/`, `tools/test_colorsoft_sim.lua` | `ffi/blitbuffer`, `ffi/util` (`backup.lua`, `content/registry.lua`), `ffi/sha2` e `ffi/archiver` (`updater.lua`) |
| Tascabile | `downloads/zip.lua`, `util/fs.lua` | `ffi/blitbuffer`, `ffi/util` (`network/async.lua`, `downloads/queue.lua`, `util/fs.lua`) |
