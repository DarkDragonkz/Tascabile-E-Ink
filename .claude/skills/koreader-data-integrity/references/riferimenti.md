Verificato su LibriMela `ed65ddf` (4.10.33; 4.10.34 in corso), Tascabile `46dd66c` (0.40.4), KOReader v2026.07.2

# Riferimenti: integrità dei dati

Percorsi abbreviati: in LibriMela i moduli stanno in `src/koreader/plugins/librimela.koplugin/`,
in Tascabile in `tascabile.koplugin/`. I comportamenti di KOReader sono verificati solo sulla
v2026.07.2; per le altre versioni supportate sono da verificare. Le righe valgono per i commit
qui sopra; per i file grandi che cambiano spesso (`standalone/data.lua`, `storage/library.lua`,
`main.lua`, `ui/app.lua`, `downloads/queue.lua`) si cita solo il simbolo.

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
| `settings/tascabile/library/library.lua` | Tascabile | `Store` (indice delle serie, `paths`, `works`, raccolte) | `.bak`, `.corrupt`, `before-restore.lua` |
| `settings/tascabile/library/chapters/<hash>.lua` | Tascabile | `Store` (capitoli, letti, progressi, download di una serie) | `.bak`, `.corrupt` |
| `settings/tascabile/queue.lua` | Tascabile | `Store` (coda dei download) | `.bak`, `.corrupt` |
| `settings/tascabile/anilist_sync.lua` | Tascabile | `Store` (`core/tracker.lua`) | `.bak`, `.corrupt` |
| `settings/tascabile/anilist.lua` | Tascabile | `fs.write_atomic` (account AniList, `storage/anilist_account.lua`); si crea da `anilist.txt`, che poi si cancella | — |
| `settings/tascabile/online_names.lua` | Tascabile | `fs.write_atomic` senza `fsync` (file della cache online → serie e capitolo, `storage/online_names.lua`, 0.37.3) | — |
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
| Cosa il plugin tocca nei sidecar e nelle impostazioni (commento in testa, controllato da un test) | `librimela/backup.lua:1-27` |
| Chiavi di KOReader che LibriMela può cambiare, per gruppo | `librimela/backup.lua:41`, `Backup.KEYS` |
| Copia dei file al primo avvio; cartella incompleta tolta se una copia fallisce | `librimela/backup.lua:65`, `Backup.fileBackup` |
| Copia valida solo con la stessa dimensione | `librimela/backup.lua:108`, `Backup.copyChecked` |
| Istantanea dei valori originali (solo la prima volta) | `librimela/backup.lua:122`, `Backup.snapshotGlobal` |
| Ripristino di un gruppo, di tutto | `librimela/backup.lua:140`, `Backup.restoreGlobal`; `:158`, `Backup.restoreAll` |
| Copia di un file illeggibile prima di riscriverlo; spostamento se la copia non si scrive | `librimela/settings.lua:113`, `M.fs.keepCorrupt`; `:133`, `moveCorrupt`; `:168`, `M.openSafe`; `:214`, `M.openStore` |
| Segnare e scrivere | `librimela/settings.lua:248`, `M.save`; `:258`, `M.flush` |
| Nessuna importazione dalla 2.x (4.10.24, D89) | commento prima di `M.fs` in `librimela/settings.lua` |
| Istantanee versionate (`v = 2`, legge anche la forma vecchia) | `librimela/library.lua:85` (ripristino della griglia di Cover Browser) |
| Nomi dei temi della 2.x letti come prima | `librimela/themes.lua:68`, `Themes.LEGACY` |
| Stato del libro con l'API di KOReader | `librimela/standalone/data.lua`, `Data.setBookStatus` |
| Categoria scelta a mano, salvata in `librimela.lua` | `librimela/standalone/data.lua`, `Data.setCategory` |
| Registro dei libri terminati, identità per impronta MD5 | `librimela/standalone/data.lua`, `Data.FINISHED_FILE`, `Data.finishedKey` |
| `statistics.sqlite3` in sola lettura (`SQ3.open(db, "ro")`) | `librimela/standalone/data.lua`, commento «4.10.13: opened read only» |
| Chiave propria nel sidecar per il grassetto dei temi | `librimela/themes.lua`, funzione locale `applyWeight` (`abx_weight_added`) |
| Chiavi della Correzione colori nel sidecar | `librimela/colorfix.lua`, `CF.noteChoice` (`librimela_color_choice`); `CF.setBookMode` (`librimela_color_book`, «Questo libro», 4.10.34 in corso) |

## Tascabile

| Cosa | File e simbolo |
|---|---|
| Cartelle dei dati e dei download | `tascabile/core/context.lua:46`; `:22`, `default_download_dir` |
| Salvataggio di tutto il contesto | `tascabile/core/context.lua:240`, `Context:save` |
| Documento versionato | `tascabile/storage/store.lua:22`, `Store.open` |
| File guasto messo da parte (`.corrupt`, poi `.corrupt-<data>`) | `tascabile/storage/store.lua:49`, `Store:_set_aside` |
| Lettura, `.bak`, stato all'apertura | `tascabile/storage/store.lua:61`, `Store:load`; `:103`, `Store:problem` |
| Migrazioni e blocco dei downgrade (`read_only`) | `tascabile/storage/store.lua:107`, `Store:_migrate` |
| Segnare | `tascabile/storage/store.lua:123`, `Store:mark_dirty` |
| Salvare, `.bak` giornaliero, avviso separato | `tascabile/storage/store.lua:129`, `Store:save` |
| Ripristino di un singolo documento (`.before-restore`) | `tascabile/storage/store.lua:174`, `Store:restore_from` |
| Scrittura atomica | `tascabile/util/fs.lua:137`, `write_then_replace`; `:169`, `M.write_atomic`; `:193`, `M.copy` |
| Sostituzione (Windows: `MoveFileExA`) | `tascabile/util/fs.lua:96`, `M.replace` |
| Cancellazione solo dentro una radice | `tascabile/util/fs.lua:242`, `M.remove_tree`; `tascabile/util/text.lua:164`, `M.is_inside` |
| Serializzazione deterministica; lettura senza eseguire codice | `tascabile/util/serialize.lua:103`, `M.encode`; `:228`, `M.decode` |
| Schema della libreria (1) | `tascabile/storage/library.lua`, `MIGRATIONS`, `Library.open` |
| Schema dei capitoli (2) | `tascabile/storage/library.lua`, `CHAPTER_MIGRATIONS`, `Library.CHAPTER_SCHEMA` |
| Togliere dalla Libreria senza perdere dati | `tascabile/storage/library.lua`, `Library:remove` |
| Raccolte: eliminare toglie solo il nome, rinominare lo cambia anche nelle serie (0.40.1) | `tascabile/storage/library.lua`, `Library:delete_collection`, `Library:rename_collection` |
| Dimenticare un file senza cancellarlo | `tascabile/storage/library.lua`, `Library:forget_file` |
| Segnare letti fino a un capitolo | `tascabile/storage/library.lua`, `Library:set_read_upto` |
| Salvare indice e capitoli | `tascabile/storage/library.lua`, `Library:save` |
| Backup completo | `tascabile/storage/library.lua`, `Library:_snapshot`, `Library:backup_to` |
| Ripristino completo | `tascabile/storage/library.lua`, `Library:restore_from` |
| Esportazione JSON | `tascabile/storage/library.lua`, `Library:export_json` |
| Convalida di un backup | `tascabile/storage/backup.lua:117`, `Backup.validate` |
| Installazione di più file con rollback | `tascabile/storage/backup.lua:252`, `Backup.install` |
| Impostazioni senza passo di schema (bandiere una tantum) | `tascabile/storage/settings.lua:56`, `Settings.open`; `:82`, `Settings._mela_once` |
| Opzione 18+ tolta: chiavi vecchie rimosse all'avvio (0.36.2) | `tascabile/storage/settings.lua:71`, `Settings._no_adult` |
| Stile e tema salvati prima della 0.40.0: restano nel file, non si usano | `tascabile/storage/settings.lua`, commento in `Settings.DEFAULTS` |
| Fonte tolta (nome da mostrare) e fonte non caricata | `tascabile/sources/registry.lua:22`, `FORMER_NAMES`; `:68`, `Registry.unloaded`; `:76`, `Registry.gone`; `:87`, `Registry.retired` |
| Opere con una fonte tolta: sistemazione all'apertura, opera per opera, tutto o niente | `tascabile/storage/works.lua:231`, `Methods:_settle_gone`; `:266`, `Methods:settle_gone_works`; chiamata da `tascabile/core/context.lua:57`, solo se la libreria non è `read_only` |
| Account AniList, importazione da `anilist.txt` (letto, cancellato, poi salvato) | `tascabile/storage/anilist_account.lua:30`, `Account:_write`; `:111`, `Account:import_file` |
| Sidecar dei capitoli: solo chiavi ancora `nil` | `tascabile/reader/bridge.lua:63`, `seed_doc_settings` |
| Cancellazione dei download | `tascabile/downloads/queue.lua`, `Queue:delete_download`, `Queue:delete_downloads`; i file importati solo con `Queue:delete_imported` |
| Azione «Elimina capitoli scaricati» con conferma; «Togli dalla Libreria» senza | `tascabile/ui/librimela_library.lua`, `M.item_actions` (`x_delete`, `library_remove`) |

Punti di salvataggio di Tascabile:

| Evento | Dove |
|---|---|
| chiusura della finestra | `tascabile/ui/app.lua`, `App:onCloseWidget`, `App:close` |
| apertura di un capitolo | `tascabile/reader/bridge.lua`, dopo `seed_doc_settings` |
| avanzamento del capitolo | `main.lua`, `Tascabile:save_progress`; chiamata da `onCloseDocument`, `onSuspend`, fine capitolo (`handle_chapter_end`) e capitolo vicino (`Tascabile:adjacent`) |
| azioni dichiarate per LibriMela | `tascabile/ui/librimela_library.lua`, `M.run` (funzione locale `saved`) |
| coda dei download | `tascabile/downloads/queue.lua`, `Queue:save` |

## Test esistenti

Tascabile, `tests/test_storage.lua`:

| Riga | Test |
|---|---|
| 21 | store: scrittura atomica, rilettura e backup giornaliero |
| 36 | store: file corrotto → ripristino dal backup |
| 52 | store: migrazioni in ordine e blocco dei downgrade |
| 88 | contenuti per adulti: opzione tolta (0.36.2); chi l'aveva accesa torna a spento |
| 109 | settings: tema Mela una sola volta (0.12.0), le scelte esplicite restano |
| 302 | library: backup, ripristino ed esportazione JSON |
| 355 | library: un riferimento a file orfano non blocca il backup |
| 398-407 | `with_override`, `replace_target`, `replace_field` |
| 409 | fs: apertura, scrittura corta, write, flush, close e rename proteggono il file precedente |
| 452 | store: errore di backup distinto dal salvataggio e ritentato |
| 480 | store: salvataggio fallito se il percorso della cartella è un file |
| 491 | library: backup parziali, tipi e riferimenti errati rifiutati prima di scrivere |
| 533 | library: ripristino annullato se fallisce la copia di sicurezza o la sostituzione finale |
| 591 | library: il ripristino di un backup precedente non riattiva progressi rimossi |
| 702 | library N-05: migrazione dalla 0.14 |
| 725 | library N-06: dimenticare un file non lo cancella e non tocca i progressi |

Fonte tolta, in `tests/test_works.lua`: righe 376 (opere della 0.39.0–0.39.1 sistemate
all'apertura), 404 (fonte non caricata non è «tolta»), 514 (alla riapertura niente da salvare),
538 (libreria di una versione più recente non toccata). Raccolte: `tests/test_ui_smoke.lua`,
riga 1711 (rinomina ed elimina da Altro).

Altri guasti simulati in Tascabile: `tests/test_downloads.lua` righe 57 (`io.open`, close dello
ZIP), 243 e 539 (`os.rename`, worker), 423 (`fs.write_atomic`, coda); `tests/test_update.lua`
righe 138 (`io.open`) e 163 (`os.rename`); `tests/test_gateway.lua` righe 251 e 300
(`fs.write_atomic`).

I test di riga 243 e 539 di `test_downloads.lua` sostituiscono `os.rename`, ma il worker usa
`fs.replace` (`downloads/worker.lua`), che su Windows chiama `MoveFileExA`: su Windows il guasto
simulato non arriva al codice (lettura del codice). Che con `lupa` su Windows alcuni test di
`test_storage` e `test_downloads` falliscano lo dicono `docs/TEST.md` e `KNOWN_LIMITATIONS.md` di
Tascabile; per i livelli di prova vedi skill `koreader-emulator-testing`.

LibriMela, `tools/test_librimela.lua`, sezioni `print("== …")`: riga 397 «Settings», 2186 e 2334
(ripristino), 2780 (nessuna importazione dalla 2.x, file illeggibili tenuti da parte), 3766
(il commento di `backup.lua` dice cosa tocca il plugin). I controlli «backup copy: …» e
`B.fileBackup()` con copie fallite stanno verso riga 3580, dentro un'altra sezione.

## Dove i documenti non coincidono con il codice

| Documento | Dice | Il codice |
|---|---|---|
| `docs/07-disinstallazione-e-ripristino.md` e commento in testa a `librimela/backup.lua` | elenco di ciò che LibriMela scrive nelle cartelle `.sdr` (stato, `abx_weight_added`, `abx_layout_*`, valori tipografici) | mancano le chiavi della Correzione colori, `librimela_color_choice` e `librimela_color_book` (4.10.34, in corso) |
| `ARCHITECTURE.md` di LibriMela, «Persistenza» | LibriMela scrive nei sidecar solo su richiesta (stato, segnalibri e note) | scrive da sola anche `abx_weight_added` e le chiavi della Correzione colori |
| `docs/ARCHITETTURA.md` di Tascabile, ADR-002 | scrittura atomica `.tmp` → `rename` | su Windows `MoveFileExA`. Dalla 0.34.0 c'è anche l'`fsync` del file (T-05); dalla 0.35.1 quello delle cartelle è raggruppato. Misura in WSL con 50 serie: senza novità da 204 `fsync` (circa 1 s) a 2 (20 ms) |

## Da verificare

- Se la sostituzione di un file esistente con `os.rename` è atomica sul FAT del Kindle.
  `KNOWN_LIMITATIONS.md` di Tascabile dice solo che lo scambio di **cartelle** non lo è.
- Quanto costa sul Kindle un «Aggiorna» su tutta la Libreria con gli `fsync` di Tascabile 0.35.1
  (misurato solo in WSL su ext4).
- Il comportamento di `LuaSettings` e `DocSettings` nelle versioni di KOReader più vecchie della
  v2026.07.2 elencate in `tools/koreader-versions.txt` di LibriMela.
