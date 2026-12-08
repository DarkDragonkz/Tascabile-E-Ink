# Fase 0 — Ricerca tecnica

Ricognizione del 28/11/2026. Ogni affermazione indica come è stata verificata.

## 1. Ambiente di destinazione

| Voce | Esito | Come |
| --- | --- | --- |
| Ultima release KOReader | **v2026.07.1** (01/08/2026) | GitHub API `releases/latest` |
| Pacchetto per Kindle Colorsoft | `koreader-kindlehf-*` (firmware hard-float 5.16.3+) | asset della release; il Colorsoft (2024/2025) usa firmware hf |
| Supporto Colorsoft in KOReader | `KindleColorSoft`: `hasColorScreen`, `hasKaleidoWfm`, `canHWDither`, luce calda (`hasNaturalLight`), 300 dpi | `frontend/device/kindle/device.lua` |
| Risoluzione | 1264×1680 (usata per stimare il layout nei test simulati) | specifiche del dispositivo; `scaleBySize` ≈ ×2,1 |
| Interprete | LuaJIT 2.1 con FFI | `koreader-base` |
| Rete | LuaSocket + LuaSec; **verifica TLS attiva per default** (patch `default_verify`, `check_hostname`, bundle CA) | `koreader-base/thirdparty/luasec/*.patch` |
| Archivi | `ffi/archiver` (libarchive) disponibile | `koreader-base/ffi/archiver.lua` |
| Sottoprocessi | `ffi/util.runInSubProcess`, `Trapper:dismissableRunInSubprocess` | `koreader-base/ffi/util.lua`, `frontend/ui/trapper.lua` |
| Versione effettiva sul tuo Kindle | **non verificata** (nessun accesso al dispositivo) | da controllare in *Menu → ? → Versione* |

## 2. Fonti (accesso dal client HTTP del Kindle)

Prove con `curl` e User-Agent Linux ARM, cioè lo stesso tipo di client di
LuaSocket: niente JavaScript, niente cookie di verifica.

| Fonte | Pagine HTML | Immagini | Note |
| --- | --- | --- | --- |
| **MangaWorld** | 200 su `www.mangaworld.me` (`.mx` → 301) | 200 `cdn.mangaworld.me` | Il payload JSON `$MC` usato in Tascabile per Paperback **non esiste più**: sito HTML server-side, nuovi parser. `robots.txt`: vieta solo `/api` e `/admin`. |
| **WeebCentral** | 200 su `weebcentral.com` (htmx) | 200 `*.planeptune.us`, copertine `temp.compsci88.com` | `/series/<ULID>` funziona senza slug → ID stabile. `robots.txt`: `Crawl-delay: 10` (vedi ADR-006). |
| **Read Comics Online** | **403 `cf-mitigated: challenge`** su tutte le pagine | 200 `cdn.readcomicsonline.ru` | Verifica Cloudflare non eseguibile da KOReader. Non viene aggirata: la fonte resta visibile con l'avviso e restituisce un errore esplicito. Parser completo e testato sulle pagine catturate il 27/10/2026. |

## 3. Progetti di riferimento

| Progetto | Disponibilità | Licenza | Cosa è utile | Cosa NON si riusa e perché |
| --- | --- | --- | --- | --- |
| **DarkDragonkz/Tascabile** | attivo | MIT + GPL-3.0+ (MangaWorld) | URL, ID stabili, regole sui capitoli (annual RCO, sottocapitoli, titoli `&amp;amp;`), fixture RCO, lezioni su Cloudflare e reader | Codice TypeScript per Paperback: altro runtime; il motore MangaWorld si basava su `$MC`, ora assente |
| **koreader/koreader** | attivo | AGPL-3.0 | API plugin, widget, UIManager, DocSettings, ReaderUI, Trapper, PathChooser, QRMessage | — (si usano a runtime, nulla viene copiato) |
| **koreader/koreader-base** | attivo | AGPL-3.0 | Blitbuffer (colori RGB/grigi), LuaSec patch TLS, `ffi/util` | — |
| **Darkgoatie/TachiKindle** | attivo | Apache-2.0 | Conferma che un plugin Lua puro funziona su Kindle; uso di `htmlparser` di KOReader; cache pagine su disco | Estensioni JSON a selettori generici: più fragili di parser dedicati; nessun lettore nativo |
| **tachibana-shin/rakuyomi** | **404 (rimosso)** | — | — | — |
| **yuuki-kagura/rakuyomi** | attivo (manutentore ufficiale) | AGPL-3.0 | Idea di UI dentro KOReader e lettura tramite CBZ temporanei | Backend **Rust** con server locale e sorgenti Aidoku (WASM): contrario al requisito "solo Lua, niente componenti compilati senza necessità" |
| **kravenos/krakuyomi** | fork di rakuyomi | AGPL-3.0 | — | stesso motivo |
| **mihonapp/mihon** | attivo | Apache-2.0 | Modello dati (categorie, stati, aggiornamenti, coda download) | App Android Kotlin |
| **tachiyomiorg/tachiyomi** | **404 (archiviato/rimosso)** | — | — | — |
| **Aidoku/Aidoku** | attivo | GPL-3.0 | Concetti di libreria/cronologia | App iOS Swift |
| **joshuacant/ProjectTitle** | attivo | AGPL-3.0 | Griglia di copertine paginata, cache miniature (`bookinfomanager`) | Sostituisce il FileManager: troppo invasivo per un plugin autonomo |
| **AndyHazz/bookshelf.koplugin** | attivo | AGPL-3.0 | Home screen in un plugin, scaffali e progresso | Libreria di soli file locali |
| **Euphoriyy/appearance.koplugin** | attivo | GPL-3.0 | Temi e colori dell'interfaccia KOReader | Cambia l'aspetto globale di KOReader: Tascabile tematizza solo sé stesso |

## 4. Matrice dei requisiti

| Requisito | Soluzione adottata | Fonte della decisione |
| --- | --- | --- |
| Interfaccia propria in KOReader | Finestra a schermo intero con widget nativi | ADR-001 |
| Lettura | Motore nativo di KOReader su CBZ | ADR-003 |
| Rete senza bloccare la UI | Sottoprocessi (`runInSubProcess`) annullabili | ADR-004 |
| Persistenza | File Lua di dati atomici + backup + migrazioni (no SQLite) | ADR-002 |
| Parsing HTML | Funzioni a segmenti scritte per le fonti (no DOM completo) | ADR-005 |
| Sicurezza rete | https obbligatorio, host consentiti per fonte, limiti di dimensione, TLS verificato | `network/http.lua`, `docs/ARCHITETTURA.md` |
| CBZ | ZIP "stored" scritto in Lua + verifica CRC completa | `downloads/zip.lua` |

## 5. Limitazioni note emerse dalla ricerca

1. **Read Comics Online** non è utilizzabile dal Kindle finché il sito mantiene la
   verifica Cloudflare per i client non browser.
2. La **lettura progressiva pagina per pagina** dentro il lettore nativo non è
   possibile: KOReader apre documenti completi. Si scarica il capitolo (in cache) e
   poi lo si apre — scelta documentata in ADR-003.
3. La **navigazione sequenziale per vignette** non esiste in KOReader; c'è però lo
   **zoom su una vignetta** con pressione lunga (*Panel zoom (manga/comic)*), valido
   anche per i CBZ (correzione del 29/11/2026, vedi `docs/archivio/PROGETTI-SIMILI.md`).
4. Le **misure di prestazioni e autonomia** non sono state eseguite: richiedono il
   dispositivo.
