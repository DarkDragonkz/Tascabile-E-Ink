Verificato su LibriMela `2ade17c`, Tascabile `e70b214`, KOReader v2026.07.2

# Riferimenti: integrità dei dati

Percorsi abbreviati: in LibriMela i moduli stanno in `src/koreader/plugins/librimela.koplugin/`,
in Tascabile in `tascabile.koplugin/`. I comportamenti di KOReader sono verificati solo sulla
v2026.07.2; per le altre versioni supportate sono da verificare.

## Mappa dei file sul Kindle

Base: la cartella dati di KOReader (`DataStorage:getDataDir()`, `datastorage.lua:16`: senza
`KO_HOME` vale `"."`, la cartella di KOReader; `docs/07` di LibriMela la chiama `koreader/`. Il
percorso `/mnt/us/koreader` sul Kindle è da verificare). `settings/` è `DataStorage:getSettingsDir()` (`:60`).

| File | Di chi | Scritto da | Copie di sicurezza |
|---|---|---|---|
| `<libro>.sdr/metadata.<est>.lua` | KOReader | `DocSettings:flush` | `.old` |
| `docsettings/…` e `hashdocsettings/…` (se scelti in `document_metadata_folder`) | KOReader | `DocSettings:flush` | `.old` |
| `history/` | KOReader | — | — |
| `settings/statistics.sqlite3` | KOReader (plugin Statistics) | LibriMela lo apre in sola lettura | — |
| `settings.reader.lua`, `settings/gestures.lua`, `settings/profiles.lua` | KOReader | `LuaSettings:flush`; LibriMela cambia solo le chiavi di `Backup.KEYS` | `.old`; `settings/librimela_backup/<data>/` |
| `settings/librimela.lua` | LibriMela | `Settings.flush` → `LuaSettings` | `.old`, `.corrupt-<data>` |
| `settings/librimela_finished.lua` | LibriMela | `Settings.openSafe` (registro dei libri terminati) | `.old`, `.corrupt-<data>` |
| `settings/librimela_stats_aliases.lua` | LibriMela | `Settings.openSafe` (capitoli dei fornitori → serie) | `.old`, `.corrupt-<data>` |
| `settings/librimela_backup/<data>/` | LibriMela | `Backup.fileBackup` | — |
| `settings/tascabile/settings.lua` | Tascabile | `Store` | `.bak`, `.corrupt` |
| `settings/tascabile/library/library.lua` | Tascabile | `Store` (indice delle serie, `paths`, `works`) | `.bak`, `.corrupt`, `before-restore.lua` |
| `settings/tascabile/library/chapters/<hash>.lua` | Tascabile | `Store` (capitoli, letti, progressi, download di una serie) | `.bak`, `.corrupt` |
| `settings/tascabile/queue.lua` | Tascabile | `Store` (coda dei download) | `.bak`, `.corrupt` |
| `settings/tascabile/anilist_sync.lua` | Tascabile | `Store` (`core/tracker.lua`) | `.bak`, `.corrupt` |
| `settings/tascabile/anilist.lua` | Tascabile | `fs.write_atomic` (account AniList, `storage/anilist_account.lua`) | — |
| `settings/tascabile/covers/`, `cache/` | Tascabile | ricostruibili | — |
| `/mnt/us/Tascabile/` (impostazione `download_dir`) | Tascabile | capitoli CBZ, backup ed esportazioni | — |

## KOReader

| Comportamento | Dove |
|---|---|
| `LuaSettings:open`: se il file non si legge prova `<file>.old`, poi riparte vuoto, con un avviso nel registro | `frontend/luasettings.lua:21-48` |
| `LuaSettings:backup`: rinomina il file in `.old` solo se è più vecchio di 60 s | `frontend/luasettings.lua:252-267` |
| `LuaSettings:flush`: `backup`, poi `util.writeToFile(…, force_flush = true, …)`; il valore restituito da `writeToFile` non viene controllato | `frontend/luasettings.lua:270-275` |
| `util.writeToFile`: `io.open(filepath, "wb")` sul file stesso, `fsyncOpenedFile`, `fsyncDirectory` se la cartella è cambiata | `frontend/util.lua:1141-1160` |
| `ffiutil.copyFile`: restituisce l'errore di apertura, ignora quelli di scrittura | `base/ffi/util.lua:213-231` |
| Cartella del sidecar: `<libro senza estensione>.sdr`, oppure sotto `docsettings`/`hashdocsettings` | `frontend/docsettings.lua:118`, `DocSettings:getSidecarDir` |
| Nome del sidecar: `metadata.<estensione>.lua` | `frontend/docsettings.lua:143`, `DocSettings.getSidecarFilename` |
| `DocSettings:flush`: `.old`, scrittura, poi `purge` delle posizioni vecchie | `frontend/docsettings.lua:317-370` |

## LibriMela

| Cosa | File e simbolo |
|---|---|
| Chiavi di KOReader che LibriMela può cambiare, per gruppo | `librimela/backup.lua:29`, `Backup.KEYS` |
| Copia dei file al primo avvio; cartella incompleta tolta se una copia fallisce | `librimela/backup.lua:53`, `Backup.fileBackup` |
| Copia valida solo con la stessa dimensione | `librimela/backup.lua:96`, `Backup.copyChecked` |
| Istantanea dei valori originali (solo la prima volta) | `librimela/backup.lua:110`, `Backup.snapshotGlobal` |
| Ripristino di un gruppo, di tutto | `librimela/backup.lua:128`, `Backup.restoreGlobal`; `:146`, `Backup.restoreAll` |
| Migrazione una tantum dalla 2.x, solo se `librimela.lua` non esiste | `librimela/settings.lua:105`, `M.migrate`; `:171`, `M.openStore` |
| Copia di un file illeggibile prima di riscriverlo | `librimela/settings.lua:132`, `M.fs.keepCorrupt`; `:157`, `M.openSafe` |
| Segnare e scrivere | `librimela/settings.lua:207`, `M.save`; `:217`, `M.flush` |
| Bandiera di migrazione dei preset della barra | `main.lua:203`, `migrated_v3` |
| Istantanee versionate (`v = 2`) | `librimela/library.lua:92`, `:129`; `librimela/simpleui.lua:431-474` |
| Stato del libro con l'API di KOReader | `librimela/standalone/data.lua:593`, `Data.setBookStatus` |
| Categoria scelta a mano, salvata in `librimela.lua` | `librimela/standalone/data.lua:476`, `Data.setCategory` |
| Registro dei libri terminati, identità per impronta MD5 | `librimela/standalone/data.lua:1593`, `Data.FINISHED_FILE`; `:1599`, `Data.finishedKey` |
| `statistics.sqlite3` in sola lettura (`"ro"`) | `librimela/standalone/data.lua:1135-1149` |
| Chiave propria nel sidecar per il grassetto dei temi | `librimela/themes.lua:276`, `applyWeight` (`abx_weight_added`) |

## Tascabile

| Cosa | File e simbolo |
|---|---|
| Cartelle dei dati e dei download | `tascabile/core/context.lua:46`; `:22`, `default_download_dir` |
| Salvataggio di tutto il contesto | `tascabile/core/context.lua:200`, `Context:save` |
| Documento versionato | `tascabile/storage/store.lua:22`, `Store.open` |
| Lettura, `.corrupt`, `.bak` | `tascabile/storage/store.lua:47`, `Store:load` |
| Migrazioni e blocco dei downgrade (`read_only`) | `tascabile/storage/store.lua:70`, `Store:_migrate` |
| Segnare | `tascabile/storage/store.lua:86`, `Store:mark_dirty` |
| Salvare, `.bak` giornaliero, avviso separato | `tascabile/storage/store.lua:91`, `Store:save` |
| Ripristino di un singolo documento (`.before-restore`) | `tascabile/storage/store.lua:125`, `Store:restore_from` |
| Scrittura atomica | `tascabile/util/fs.lua:112`, `write_then_replace`; `:130`, `M.write_atomic`; `:134`, `M.copy` |
| Sostituzione (Windows: `MoveFileExA`) | `tascabile/util/fs.lua:96`, `M.replace` |
| Cancellazione solo dentro una radice | `tascabile/util/fs.lua:183`, `M.remove_tree`; `tascabile/util/text.lua:164`, `M.is_inside` |
| Serializzazione deterministica; lettura senza eseguire codice | `tascabile/util/serialize.lua:103`, `M.encode`; `:228`, `M.decode` |
| Schema della libreria (1) | `tascabile/storage/library.lua:31`, `MIGRATIONS`; `:41`, `Library.open` |
| Schema dei capitoli (2) | `tascabile/storage/library.lua:202`, `CHAPTER_MIGRATIONS`; `:213`, `Library.CHAPTER_SCHEMA` |
| Togliere dalla Libreria senza perdere dati | `tascabile/storage/library.lua:112`, `Library:remove` |
| Dimenticare un file senza cancellarlo | `tascabile/storage/library.lua:457`, `Library:forget_file` |
| Segnare letti fino a un capitolo | `tascabile/storage/library.lua:497`, `Library:set_read_upto` |
| Salvare indice e capitoli | `tascabile/storage/library.lua:803`, `Library:save` |
| Backup completo | `tascabile/storage/library.lua:816`, `Library:_snapshot`; `:854`, `Library:backup_to` |
| Ripristino completo | `tascabile/storage/library.lua:863`, `Library:restore_from` |
| Esportazione JSON | `tascabile/storage/library.lua:909`, `Library:export_json` |
| Convalida di un backup | `tascabile/storage/backup.lua:117`, `Backup.validate` |
| Installazione di più file con rollback | `tascabile/storage/backup.lua:161`, `Backup.install` |
| Impostazioni senza passo di schema (bandiera una tantum) | `tascabile/storage/settings.lua:55`, `Settings.open`; `:70`, `Settings._mela_once` |
| Sidecar dei capitoli: solo chiavi ancora `nil` | `tascabile/reader/bridge.lua:63`, `seed_doc_settings` |
| Cancellazione dei download | `tascabile/downloads/queue.lua:727`, `Queue:delete_downloads` |
| Azione «Elimina capitoli scaricati» con conferma | `tascabile/ui/simpleui_library.lua:255`, `M.item_actions` (`x_delete`) |

Punti di salvataggio di Tascabile:

| Evento | Dove |
|---|---|
| chiusura della finestra | `tascabile/ui/app.lua:626`, `App:onCloseWidget`; `:633`, `App:close` |
| apertura di un capitolo | `tascabile/reader/bridge.lua`, dopo `seed_doc_settings` |
| avanzamento del capitolo | `main.lua:481`, `Tascabile:save_progress`; chiamata da `:496` `onCloseDocument`, `:524` `onSuspend`, fine capitolo (`handle_chapter_end`) e capitolo vicino (`Tascabile:adjacent`) |
| azioni dichiarate per LibriMela | `tascabile/ui/simpleui_library.lua:327`, `M.run` (funzione locale `saved`) |
| coda dei download | `tascabile/downloads/queue.lua:418` |

## Test esistenti

Tascabile, `tests/test_storage.lua`:

| Riga | Test |
|---|---|
| 21 | store: scrittura atomica, rilettura e backup giornaliero |
| 36 | store: file corrotto → ripristino dal backup |
| 52 | store: migrazioni in ordine e blocco dei downgrade |
| 197 | library: backup, ripristino ed esportazione JSON |
| 250 | library: un riferimento a file orfano non blocca il backup |
| 293-302 | `with_override`, `replace_target`, `replace_field` |
| 304 | fs: apertura, scrittura corta, write, flush, close e rename proteggono il file precedente |
| 347 | store: errore di backup distinto dal salvataggio e ritentato |
| 375 | store: salvataggio fallito se il percorso della cartella è un file |
| 386 | library: backup parziali, tipi e riferimenti errati rifiutati prima di scrivere |
| 428 | library: ripristino annullato se fallisce la copia di sicurezza o la sostituzione finale |
| 486 | library: il ripristino di un backup precedente non riattiva progressi rimossi |
| 597 | library N-05: migrazione dalla 0.14 |
| 620 | library N-06: dimenticare un file non lo cancella e non tocca i progressi |

Altri guasti simulati in Tascabile: `tests/test_downloads.lua` righe 57 (`io.open`, close dello
ZIP), 228 e 504 (`os.rename`, worker), 388 (`fs.write_atomic`, coda); `tests/test_update.lua`
righe 138 (`io.open`) e 163 (`os.rename`); `tests/test_gateway.lua` righe 263 e 303
(`fs.write_atomic`).

I test di riga 228 e 504 di `test_downloads.lua` sostituiscono `os.rename`, ma il worker usa
`fs.replace` (`downloads/worker.lua`), che su Windows chiama `MoveFileExA`: su Windows il guasto
simulato non arriva al codice (lettura del codice). Che con `lupa` su Windows alcuni test di
`test_storage` e `test_downloads` falliscano lo dicono `docs/TEST.md` e `KNOWN_LIMITATIONS.md` di
Tascabile; per i livelli di prova vedi skill `koreader-emulator-testing`.

LibriMela, `tools/test_librimela.lua`: righe 384 («Settings»), 885 e 907 (ripristino), 1185-1211
(migrazione dalla 2.x, file illeggibile tenuto da parte), 2008-2031 (`copyChecked` e
`fileBackup` con copie fallite).

## Dove i documenti non coincidono con il codice

| Documento | Dice | Il codice |
|---|---|---|
| `docs/07-disinstallazione-e-ripristino.md` e commento di `librimela/backup.lua` | le cartelle `.sdr` non vengono mai modificate da LibriMela | `Data.setBookStatus` scrive `summary.status` (su richiesta, D76); `applyWeight` di `themes.lua` scrive `abx_weight_added` nel sidecar e cambia il peso del carattere quando il tema è in grassetto |
| `ARCHITECTURE.md`, «Persistenza» | LibriMela scrive nei sidecar solo su richiesta (stato, segnalibri, note) | non nomina `abx_weight_added` |
| `DECISIONS.md`, D67 | `library_category` nel sidecar | `Data.setCategory` la salva in `librimela.lua` |
| commento in testa a `librimela/backup.lua` | copia `settings.reader.lua` e `gestures.lua` | copia anche `profiles.lua` (come dicono `docs/07` e `ARCHITECTURE.md`) |
| `docs/ARCHITETTURA.md` di Tascabile, ADR-002 | scrittura atomica `.tmp` → `rename` | su Windows `MoveFileExA`. Dalla 0.34.0 c'è anche l'`fsync` del file (T-05); dalla 0.35.1 quello delle cartelle è raggruppato. Misura in WSL con 50 serie: senza novità da 204 `fsync` (circa 1 s) a 2 (20 ms) |

## Da verificare

- Se la sostituzione di un file esistente con `os.rename` è atomica sul FAT del Kindle.
  `KNOWN_LIMITATIONS.md` di Tascabile dice solo che lo scambio di **cartelle** non lo è.
- Quanto costa sul Kindle un «Aggiorna» su tutta la Libreria con gli `fsync` di Tascabile 0.35.1
  (misurato solo in WSL su ext4).
- Il comportamento di `LuaSettings` e `DocSettings` nelle versioni di KOReader più vecchie della
  v2026.07.2 elencate in `tools/koreader-versions.txt` di LibriMela.
