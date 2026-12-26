# Riferimenti delle prove

Verificato su LibriMela `ed65ddf` (4.10.33; 4.10.34 in corso), Tascabile `46dd66c` (0.40.4),
KOReader v2026.07.2.

## File dei test

| Plugin | File | Cosa fa |
|---|---|---|
| LibriMela | `tools/run_tests.py` | esegue un file di test di `tools/` su LuaJIT 2.1 tramite `lupa`. Argomenti: cartella di `lupa`, cartella del plugin, file di test (predefinito `test_librimela.lua`) |
| LibriMela | `tools/test_librimela.lua` | test 3.x (integrazione). Contiene anche il controllo dell'elenco dei metodi agganciati: vedi skill `koreader-development` |
| LibriMela | `tools/test_standalone.lua` | test 4.x. Stampa «N passati, M falliti», poi `error()` se M > 0 |
| LibriMela | `tools/luacheck_syntax.py` | compila ogni `.lua` con LuaJIT 2.1 e rifiuta le assegnazioni a globali (opcode `GSET` letto con `jit.util`) |
| LibriMela, Tascabile | `.luacheckrc` | regole di luacheck: vedi skill `koreader-development` |
| LibriMela | `tools/test_colorsoft_sim.lua` | test della simulazione del Colorsoft (`tools/colorsoft_sim/`: waveform, modello del pannello, `boot.lua` per `COLORSOFT_SIM=1`); solo sviluppo, mai nello ZIP |
| LibriMela | `tools/bench_library.lua` | misure della Libreria sul PC: vedi skill `luajit-performance` |
| Tascabile | `tests/run.lua` | esegue i `tests/test_*.lua`. `arg[1]` radice, `arg[2]` cartella temporanea; `TASCABILE_TEST` sceglie un file. Stampa «N test superati, M falliti» |
| Tascabile | `tests/lib/t.lua` | `T.test`, `T.eq`, `T.ok`, `T.near`, `T.same` |
| Tascabile | `tests/stubs/koreader.lua` | stub di KOReader: `S.SCREEN_W, S.SCREEN_H = 1272, 1696` (riga 12); `S.COLOR` (riga 65) risponde a `Screen:isColorEnabled`; `false` simula il bianco e nero |
| Tascabile | `tests/test_ui_smoke.lua` | schermate con lo stub; `assert_fits` (riga 75) controlla che entrino in altezza |
| Tascabile | `tests/test_update.lua` | updater: SHA-256, lettura della release, download con `.sha256` |
| Tascabile | `scripts/lua.py` | esegue uno script Lua con `lupa` su Windows; fornisce un `lfs` minimo; cartella temporanea `<tempdir>/tascabile-tests` |
| Tascabile | `scripts/check_syntax.lua` | `loadfile` su ogni `.lua` (escluso `.git`) |
| Tascabile | `tests/bench.lua` | misure del modello, non è un test |

Che cosa provano i file di test di Tascabile, file per file: `docs/TEST.md`, «Tre categorie».

## Numeri attesi

| Plugin | Suite | Valore registrato | Fonte |
|---|---|---|---|
| LibriMela | 3.x | 545/545 | `CHECKPOINT.md`, «Test» (registrato alla 4.10.28) |
| LibriMela | 4.x | 1248/1248 | idem |
| LibriMela | simulazione Colorsoft | 44/44 | idem |
| LibriMela | sintassi e globali | 49 file, 0 errori | idem |
| LibriMela | luacheck `src`, `tools` | 0 avvisi | idem |
| Tascabile | test in CI | 440 (`T.test` nei file: 440; `main` dopo la 0.40.4) | `docs/TEST.md`, «Stato attuale» |
| Tascabile | luacheck | 0 avvisi | `docs/TEST.md` |

La tabella «Test» di LibriMela è ferma alla 4.10.28: un numero più alto dopo la 4.10.29 non è un
errore, va registrato.

## Controlli della CI

| Repository | Workflow e job | Quando | Passi |
|---|---|---|---|
| LibriMela | `ci.yml`, job `test` | push su ogni ramo, pull request | `luacheck src tools`; `luacheck_syntax.py`; test 3.x; test 4.x; test della simulazione Colorsoft; `build.py`; carica `dist/*.zip` come artefatto `LibriMela` |
| LibriMela | `ci.yml`, job `koreader-hooks` | idem | vedi skill `koreader-development` |
| LibriMela | `release.yml`, job `build` | tag `v*.*.*` | rifà luacheck, sintassi e i test (anche la simulazione Colorsoft) prima del pacchetto: vedi skill `koreader-release-engineering` |
| Tascabile | `ci.yml` («CI e release»), job `check` | push su `main`, tag `v*`, pull request, a mano | `check_syntax.lua`; `luacheck --no-color …`; `luajit tests/run.lua . "$RUNNER_TEMP/tascabile-tests"`; `python3 -I scripts/package.py`; per un tag, tag uguale a `v` + versione; carica `dist/` come artefatto `tascabile-e-ink`. Il job `release` solo dopo: skill `koreader-release-engineering` |

LibriMela installa `lupa==2.8` con Python 3.12; Tascabile installa `luajit`, `lua-filesystem` e
`lua-check` da apt su `ubuntu-24.04`.

## Emulatori

| | `tools/emulatore.sh` (LibriMela) | `scripts/emu-iso.sh` (Tascabile) | `scripts/emulatore.sh` (Tascabile) |
|---|---|---|---|
| Display | :78; :79 con `SEP=1` | :87 (`DISP` per cambiarlo) | :77 |
| Dispositivi | Colorsoft 1272×1696, 300 dpi (`W`, `H`, `DPI`); Paperwhite 5 con `W=1236 H=1648` | `colorsoft` 1272×1696 a colori; `paperwhite` 1236×1648 in bianco e nero (`scripts/devices.sh`) | `colorsoft` 1272×1696; `paperwhite` 1072×1448; `paperwhite5` 1236×1648 |
| KOReader usato | `$KOREADER` (con `SEP=1`: specchio in `$KODEV/lm-inst`) | copia propria in `$KODEV/emu-iso/koreader`, presa da `SRC_EMU` | `$KOREADER`, plugin in `~/koplugins` collegati |
| Profilo | `$KODEV/ko_home_librimela`; libri in `$KODEV/books_librimela` | `$KODEV/ko_home_iso_<PROFILO>`, libri in `<profilo>/books` | `$KODEV/ko_home_tascabile_<DEVICE>` |
| Uscita (log, screenshot) | `$KODEV/out/librimela` | `$KODEV/out/tascabile-iso` | `$KODEV/out/tascabile` |
| `home_dir` scritto nel profilo nuovo | sì | sì | no |
| `stop` | solo il KOReader con il proprio `KO_HOME` (dalla 4.10.30) e lo Xvfb del proprio display; con `SEP=1` solo il PID salvato. Fino a 30 s di uscita normale, poi conta le righe di `statistics.sqlite3` in sola lettura | solo i PID salvati | solo i reader con `DISPLAY=:77` |
| Legge `~/koreader-dev/env.sh` | sì | no | sì |
| Simulazione Colorsoft | `COLORSOFT_SIM=1` (`tools/colorsoft_sim/boot.lua` in `LUA_INIT`) | no | no |

Le misure del Colorsoft non concordano fra gli script: la matrice unica dei dispositivi è nella
skill `eink-ui-engineering`.

`CLAUDE.md` e `NEXT_TASKS.md` (punto 3) di LibriMela dicono ancora che `stop` senza `SEP=1` usa
`pkill -f` su ogni `luajit…reader`, e D42 dice «fino a 15 s»: vale lo script (vedi tabella).

Il profilo nuovo riceve `settings.reader.lua` con `quickstart_shown_version`, `language`,
`color_rendering`, `plugins_disabled` e, dove indicato sopra, `home_dir`. Solo se il file manca.

### Variabili di `scripts/emu-iso.sh`

| Variabile | Effetto |
|---|---|
| `PLUGINS_OFF="librimela"` | disattiva plugin nel profilo nuovo (`kindlemtp` è sempre disattivato): serve per Esplora e Altro senza LibriMela |
| `NIGHT=1` | profilo nuovo in modalità notte |
| `LANG_UI=en` | interfaccia in inglese |
| `NOSYNC=1` | non copia il plugin del repository: serve a provare un aggiornamento da una release |
| `OFFLINE=1` | KOReader senza Internet (`scripts/nonet.c` in `LD_PRELOAD`) |
| `KINDLEFS=1` | Un file aperto e poi sostituito o cancellato non si legge più, come sul Kindle (`scripts/kindlefs.c`): da usare per ciò che tocca il CBZ aperto |
| `FAKEGW=1` | avvia `scripts/fake_gateway.py` su `https://gateway.prova.test:8443` (`scripts/provagw.c`) |
| `FAKEGW_SLOW=N` | con `FAKEGW=1`, limita a N byte/s le letture da Internet (es. GitHub) |
| `KODEV`, `SRC_EMU`, `ISO`, `LM_REPO`, `OUT`, `DISP` | percorsi e display; predefiniti alle righe 33–39. Con `KODEV`, `ISO`, `OUT` e `DISP` propri una prova non tocca `~/koreader-dev/emu-iso` né i `ko_home_iso_*` esistenti. `LM_REPO` serve a `librimela REF`, che esegue `git archive` dentro WSL: solo su un clone Linux |

### Variabili di `tools/emulatore.sh`

| Variabile | Effetto |
|---|---|
| `SEP=1` | istanza separata in `$KODEV/lm-inst`, display :79, cartella di plugin propria |
| `KINDLE=1` | usa la copia del Kindle importata prima con `kindle DIR` (percorsi `/mnt/us/…` riscritti; la sorgente si legge soltanto) |
| `COLORSOFT_SIM=1` | simulazione del pannello Colorsoft dal vivo; `COLORSOFT_SIM_FLASH_MS=150` mostra anche il lampo dei refresh full |
| `W`, `H`, `DPI` | dimensioni dello schermo (riga 72) |
| `NOSYNC=1` | non copia il plugin |
| `KO_HOME_LM`, `BOOKS`, `OUT`, `SHOTS`, `DISP`, `INST` | percorsi e display |

`env.sh` (ricreato il 09/12/2026) esporta `KODEV=~/koreader-dev`, `KOREADER=~/koreader` e
`PLUGINS_DIR=~/koplugins`. `$KODEV/link-plugins.sh`, chiamato da `sync`, collega ogni
`~/koplugins/*.koplugin` in `$KOREADER/plugins` e sostituisce solo link, mai cartelle vere.
Nessuno dei due file è nei repository, e non si modificano.

### Gateway di prova (`scripts/fake_gateway.py`)

| Elemento | Valore |
|---|---|
| Rotte | `/healthz`, `/v1/status`, `/v1/sources/{id}/fetch`, `/v1/sources/{id}/image`; GraphQL di `graphql.anilist.co`, che arriva qui tramite `provagw.c` |
| Contenuti | sei serie generate per Read Comics Online (`SERIES`), immagini di ImageMagick |
| Cartella | `$KODEV/fakegw`: certificati, `token`, `requests.log`, `anilist.json` (lista AniList di prova), `anilist_token` (token per `anilist.txt`) |
| Controlli | `delay` (secondi per immagine), `images_false`, `down503`, `broken` (URL che rispondono 404) |
| Fonte vera | `readcomicsonline.ru` riceve 403 con `cf-mitigated: challenge`; nessuna richiesta esce |

Le rotte per l'accesso ad AniList con codice QR non ci sono più (Tascabile 0.38.0): per
collegarsi resta `anilist.txt`.

## Stato di `~/koreader-dev` in WSL

| Elemento | Stato documentato | Fonte |
|---|---|---|
| Disco di WSL (`Ubuntu-24.04`) | su un HDD dal 13/12/2026, contenuto invariato; tempi confrontabili solo con misure successive. Dopo lo spostamento `SEP=1 tools/emulatore.sh start` avvia KOReader con i due plugin in 12 s | nota di sessione `wsl/regola-git-fuori-da-wsl.md` |
| `~/koreader-dev` | ricreato il 09/12/2026, in uso | `NEXT_TASKS.md` di LibriMela, punto 3 |
| `~/koreader` (sorgente e build dell'emulatore) | presente, non ricompilato; non si modifica | idem |
| `env.sh`, `link-plugins.sh`, `~/koplugins` | presenti dal 09/12/2026; il contenuto di `~/koplugins` va controllato | idem |
| `ko_home_librimela`, `books_librimela`, `librimela_fonts`, `out/librimela` | creati dal primo `start` di `tools/emulatore.sh` | idem |
| `$KODEV/emu-iso/koreader`, profili `ko_home_iso_*` | presenti (di Tascabile, `emu-iso.sh`); **non si toccano** | `CHECKPOINT.md` di Tascabile |
| `lm-inst`, copia del Kindle, libri di prova, Tascabile in `~/koplugins` | si creano quando servono | `NEXT_TASKS.md` di LibriMela |
| Copie per le prove (`~/rev…`, copie del profilo del Kindle) | create per una prova e cancellate dopo; la copia di riferimento del Kindle non si modifica | `CHECKPOINT.md` dei due repository |
| `gcc`, `python3`, ImageMagick, `xdotool`, `Xvfb`, `luajit`, `luacheck` in WSL | usati dagli script; presenza **da verificare** | intestazioni degli script |

## Dove si registrano gli esiti

| Cosa | LibriMela | Tascabile |
|---|---|---|
| Prove sul Kindle | `docs/development/CHECKPOINT.md`, «Prove sul Kindle» | `docs/development/CHECKPOINT.md`, «Prove sul Kindle» |
| Numeri dei test | `CHECKPOINT.md`, «Test» | `docs/TEST.md`, «Stato attuale» |
| Livello di ogni caso (T, E, H, K) | `docs/08-matrice-compatibilita.md` | `CHECKPOINT.md` (voci delle versioni) |
| Cosa guardare sul Kindle | `KNOWN_LIMITATIONS.md` §4 (K-01…K-14) | `KNOWN_LIMITATIONS.md`, «Da guardare nelle prove sul Kindle» (K1…K15) |
| Problemi emersi | `NEXT_TASKS.md`, punto 2 | `NEXT_TASKS.md` |
| Screenshot dell'emulatore | `docs/development/ui-audit/` | `docs/archivio/ui-audit/` (storia) |
| Diari delle prove passate (storia) | `docs/archivio/TEST_RESULTS.md`, `FINAL_TEST_REPORT.md` | `docs/archivio/TEST-esiti.md` |
