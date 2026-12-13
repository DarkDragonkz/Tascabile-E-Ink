# Riferimenti di release

Verificato su LibriMela `ed65ddf`, Tascabile `46dd66c`, KOReader v2026.07.2.

## Numero di versione

| | LibriMela | Tascabile |
|---|---|---|
| Dove si scrive | `src/koreader/plugins/librimela.koplugin/_meta.lua`, `version` (riga 8); `main.lua`, `local VERSION`; `tools/build.py`, `VERSION` | `tascabile.koplugin/tascabile/core/context.lua`, `Context.VERSION` (riga 20). `_meta.lua` non ha versione |
| Chi controlla che coincidano | `tools/build.py`, `check_versions` | `scripts/package.py`, `version()`, legge solo `context.lua`; prima del tag `scripts/check_release.sh` (sotto) |
| Chi controlla il tag in CI | `release.yml`, passo «Tag must match the plugin version»: legge `VERSION` di `build.py` | `ci.yml`, passo «Verifica che il tag corrisponda alla versione del plugin»: legge `Context.VERSION` |
| Chi controlla la versione nel pacchetto sul Kindle | `Updater.metaVersion` su `_meta.lua`, in `Updater.install` | `Context.VERSION` dentro lo ZIP, in `Updater.install` |
| Versione a questo commit | 4.10.33; la 4.10.34 è in corso (sezione del CHANGELOG non ancora nel commit) | 0.40.4; su `main` altre correzioni, senza release |
| Tag a questo commit | 64; ultimi `v4.10.31`–`v4.10.33`, del 13/12/2026 | 72; ultimi `v0.40.2`–`v0.40.4`, del 13/12/2026; `v0.37.4` è senza release |
| Prerelease | tag con «-», per esempio `v4.0.0-alpha.9` (D9, D26 in `DECISIONS.md`) | tag con «-», per esempio `v0.12.0-alpha.4` |

`scripts/check_release.sh X.Y.Z` (Tascabile) si ferma con «FERMO: …» se: l'albero di lavoro non
è pulito; l'ultimo commit non si chiama «Tascabile X.Y.Z» o non contiene `context.lua`,
`CHANGELOG.md`, `README.md`, `docs/TEST.md` e `docs/development/CHECKPOINT.md`;
`Context.VERSION`, la sezione `## [X.Y.Z]` o lo «Stato» del README non dicono X.Y.Z; il tag esiste
già in locale o sul remoto; il commit non è in cima al ramo sul remoto. Con «OK» si crea il tag a
mano: lo script non ne crea.

Regola di numerazione: Tascabile dichiara «versionamento semantico» in testa al `CHANGELOG.md`.
LibriMela non la scrive; nella storia le correzioni alzano l'ultima cifra (4.10.11, 4.10.12).
Quale cifra alzare in LibriMela è **da verificare** con l'utente.

## CHANGELOG

| | LibriMela | Tascabile |
|---|---|---|
| Sezione aperta | `## Non rilasciato`, solo mentre si lavora (a `ed65ddf` non c'è: la 4.10.34 è scritta come sezione sua, fuori dal commit) | `## [Non rilasciato]` (a `46dd66c` ha voci «Corretto» e «Interno») |
| Titolo di una versione | `## X.Y.Z — GG/MM/AAAA`, poi una riga di riassunto, poi le voci | `## [X.Y.Z] — AAAA-MM-GG`, poi `### Aggiunto`, `### Migliorato`… (Keep a Changelog 1.1.0) |
| Estrazione delle note | `tools/release_notes.py X.Y.Z`: prende la sezione il cui titolo inizia con la versione; senza sezione esce con errore | `awk` in `ci.yml`: sezione che inizia con `## [X.Y.Z]`; se è vuota usa **tutto** il CHANGELOG. `check_release.sh` controlla prima che la sezione ci sia |
| Sul Kindle | le prime righe delle note compaiono prima di aggiornare (`Updater.excerpt`) | estratto delle note (`Updater.excerpt`) |

## Pacchetti e asset

| | LibriMela (`tools/build.py`) | Tascabile (`scripts/package.py`) |
|---|---|---|
| Comando | `python -I tools/build.py` (`--minimal`: build di prova con poche funzioni accese) | `python3 scripts/package.py` |
| Asset della release | `LibriMela-vX.Y.Z.zip`, `LibriMela-vX.Y.Z.zip.sha256`, `librimela-update-vX.Y.Z.zip`, `librimela-update-vX.Y.Z.zip.sha256` | `tascabile-e-ink-vX.Y.Z.zip`, `tascabile-e-ink-vX.Y.Z.zip.sha256` |
| Asset letto dall'updater | `librimela-update-vX.Y.Z.zip` | `tascabile-e-ink-vX.Y.Z.zip` |
| Contenuto | pacchetto completo: `koreader/` (plugin, `styletweaks/AppleBooks`, `fonts/applebooks`), `opzionali/` (solo il libro di calibrazione, dalla 4.10.27), `docs/` senza `development` e `archivio`, `LEGGIMI-PRIMA.txt`, `README.md`, `LICENSE`, `THIRD_PARTY_NOTICES.md`, `MANIFEST-SHA256.txt`. Aggiornamento: solo plugin e `styletweaks/AppleBooks` | `tascabile.koplugin/` con `LICENSE` e `THIRD_PARTY_NOTICES.md` dentro |
| File inclusi | solo quelli tracciati da git (`tracked`); senza git (copia di `git archive`) tutti, con un avviso | tutto `tascabile.koplugin/` tranne i nomi in `EXCLUDE` (`.tmp`, `.part`, `.bak`, `.corrupt`, `~`, file nascosti) |
| `LICENSE` nel plugin | copiata in `koreader/plugins/librimela.koplugin/LICENSE` | `tascabile.koplugin/LICENSE` (controllata da un `assert`) |
| Riproducibilità | data fissa da `SOURCE_DATE_EPOCH` o dall'ultimo commit (`build_time`; senza git 1980-01-01), permessi fissi, compressione deflate; uguale alla CI solo con fine riga LF | data fissa `FIXED_DATE` (2026-01-01), ZIP *stored* perché l'updater legge con `downloads/zip.lua` senza inflate, CRLF → LF per `.lua`, `.svg`, `.md`, `.txt` |
| `.gitattributes` | `* text=auto eol=lf` | `* text=auto eol=lf` |

## Workflow

| | LibriMela | Tascabile |
|---|---|---|
| File | `.github/workflows/release.yml` (release) e `ci.yml` (ogni push) | `.github/workflows/ci.yml` («CI e release»), un file solo |
| Trigger della release | push di tag `v*.*.*` | push di tag `v*` (il file gira anche su `main`, sulle pull request e a mano) |
| Job che costruisce | `build`, `contents: read`: luacheck, sintassi, test 3.x e 4.x, test della simulazione Colorsoft, tag = `VERSION`, `build.py`, `release_notes.py`; artefatto `release` | `check`, `contents: read`: sintassi, luacheck, test, `package.py`, tag = `Context.VERSION`, note; artefatto `tascabile-e-ink` |
| Job che pubblica | `publish`, `needs: build`, `contents: write`: `sha256sum -c` dei due `.sha256`, `gh release create` con i quattro asset | `release`, `needs: check`, `contents: write`, nessun checkout: `sha256sum -c`, `gh release create` con i due asset |
| Prerelease | `case "$GITHUB_REF_NAME" in *-*) pre="--prerelease"` | idem |
| Action | fissate per commit (`checkout`, `setup-python`, `upload-artifact`, `download-artifact`) | fissate per commit (`checkout`, `upload-artifact`, `download-artifact`) |
| Job `koreader-hooks` | solo in `ci.yml`, non in `release.yml`: skill `koreader-development` | — |

## I due updater

| | LibriMela `librimela/updater.lua` | Tascabile `tascabile/core/updater.lua` |
|---|---|---|
| Repository e API | `Updater.REPO` («proprietario/LibriMela»), `Updater.API` = `releases/latest` | `Updater.REPO` («proprietario/Tascabile-E-Ink»), `Updater.API` = `releases/latest` |
| Host consentiti | `Updater.HOSTS`: `api.github.com`, `github.com`, `objects.githubusercontent.com`, `release-assets.githubusercontent.com` | stessi quattro |
| Limiti | `MAX_ZIP` 25 MiB, `MAX_ENTRIES` 2000, `MAX_UNPACKED` 64 MiB, `BLOCK_TIMEOUT` 15 s, `TOTAL_TIMEOUT` 120 s | `MAX_ZIP` 20 MiB |
| File essenziali | `Updater.REQUIRED`: `main.lua`, `_meta.lua`, `librimela/settings.lua`, `librimela/updater.lua` | `REQUIRED`: `main.lua`, `_meta.lua`, `tascabile/core/context.lua` |
| Lettura della release | `Updater.parseRelease`: rifiuta bozze e prerelease | `Updater.parse_release`: idem; l'URL dell'asset deve essere quello di `releases/download/<tag>/` |
| Installazione | `Updater.install`: estrazione in una cartella temporanea, scambio con ripristino; copia anche i file sotto `koreader/styletweaks/` (`EXTRA_PREFIXES`) | `Updater.install`: estrazione in `<plugin>.update`, scambio con ripristino |
| Cartella `.old` | resta fino all'aggiornamento successivo, come via di ritorno manuale (4.10.6) | rimossa; se c'è già, l'installazione si ferma. `Updater.cleanup` toglie `.old` e `.update` all'avvio |
| Riavvio | `UIManager:restartKOReader` (nell'emulatore: codice di uscita 85) | `restart()`: `UIManager:restartKOReader`, altrimenti `UIManager:quit` |
| Controllo automatico | `LibriMela:autoCheckUpdates` (`main.lua`), impostazione `auto_update_check`, sul thread dell'interfaccia (`NEXT_TASKS.md`, punto 7) | `Updater.auto_check`, impostazione `update_check`, in `tascabile/network/async` |
| Intervallo | `CHECK_INTERVAL` 24 h, solo con `NetworkMgr:isConnected()` | idem |
| Test | `tools/test_librimela.lua`, blocchi «Updater: pure helpers», «Updater: download, verify, install» e «Updater in the plugin», con GitHub e file system finti | `tests/test_update.lua` |
| Limiti accettati | `KNOWN_LIMITATIONS.md` S-02 (nessuna firma oltre lo SHA-256), S-16 | `KNOWN_LIMITATIONS.md`, «Ripristino dopo un aggiornamento interrotto»; `SECURITY.md` |

Gli agganci fra i due plugin per lo stato degli aggiornamenti (`librimelaUpdateStatus`,
`onTascabileCheckUpdates`): skill `koreader-plugin-integration`.

## Prove dell'aggiornamento già registrate

| Prova | Dove | Esito |
|---|---|---|
| Tascabile 0.36.2 con LibriMela 4.10.22 → 0.40.4 dal menu (E-3), copia del Kindle | `CHECKPOINT.md` di Tascabile, voce 0.40.4 | installazione e riavvio senza errori, dati e impostazioni uguali a prima |
| LibriMela 4.10.22 → 4.10.33 (E-3), istanza di prova e copia del Kindle, con Tascabile 0.37.5 | `CHECKPOINT.md` di LibriMela, sezione 4.10.33 | SHA-256 verificato, riavvio (codice 85), 0 ERROR, statistiche invariate sulla copia, integrità ok |
| Ultimi due ordini: Tascabile 0.36.3 + LibriMela 4.10.21 → 0.37.0 + 4.10.27, emulatore | `CHECKPOINT.md` di Tascabile, voce 0.37.0 | SHA-256 verificati, CBZ integro, nella libreria solo le modifiche attese |
| Tascabile 0.36.x e successive con LibriMela | `docs/08-matrice-compatibilita.md` di LibriMela, riga «Tascabile E-Ink» | supportato (T, K) |
| OTA sul Kindle | `KNOWN_LIMITATIONS.md` di Tascabile, K1; di LibriMela, K-04 (OTA di KOReader) | K1 provato dall'utente sul Colorsoft il 13/12/2026 (0.36.1); K-04: stato in `KNOWN_LIMITATIONS.md` |

## Licenze

| | LibriMela | Tascabile |
|---|---|---|
| Licenza | GPL-3.0-or-later | AGPL-3.0-or-later |
| `THIRD_PARTY_NOTICES.md` | font SIL OFL 1.1 (Literata, Charis SIL, Source Serif 4, Gelasio, EB Garamond, Libre Baskerville, Inter), icone, software usato ma non incluso, strumenti di sviluppo, skill `writing-for-agents` (MIT), marchi | codice derivato e studiato, fixture di test, icone e font, skill per gli assistenti (MIT, con il testo della licenza) |
| Nel pacchetto | radice del pacchetto completo; non nello ZIP di aggiornamento | dentro `tascabile.koplugin/` |
